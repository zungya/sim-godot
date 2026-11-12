"""Fast validator equivalence and required coverage of the generated transport cases."""

from collections import Counter
import json
import re
import tomllib
import pytest
from conftest import ROOT
from protocol_contract import Coverage, fast_validator_for, schema, schema_path, validator_for
from test_protocol_schema import jsonc


def documented_values():
    for path in [
        ROOT / 'docs/sim_protocol.md',
        *[ROOT / f'docs/instruction/formatinput-interface.{lang}.md' for lang in ('zh', 'en')],
    ]:
        text = path.read_text()
        for block in re.finditer(r'```(jsonc?)\n(.*?)```', text, re.S):
            marker = re.search(
                r'<!-- protocol-schema: ([A-Za-z]+) -->\s*(?:<!-- protocol-example -->\s*)?$', text[: block.start()]
            )
            assert marker is not None, path
            definition = None if marker[1] == 'message' else marker[1]
            body = jsonc(block[2]) if block[1] == 'jsonc' else block[2]
            while body.strip():
                value, end = json.JSONDecoder().raw_decode(body.lstrip())
                yield definition, value
                body = body.lstrip()[end:]
        for literal in re.findall(r'(?<!`)`([^`\n]+)`(?!`)', text):
            if not literal.startswith('{'):
                continue
            value = json.loads(literal)
            if (
                isinstance(value, dict)
                and value.get('type')
                in schema()['$defs']['clientType']['enum'] + schema()['$defs']['serverType']['enum']
            ):
                yield None, value


def test_fast_validator_agrees_on_every_documented_value_and_negative_example():
    checked = Counter()
    for definition, value in documented_values():
        assert (
            fast_validator_for(schema_path(), definition).is_valid(value)
            == validator_for(schema_path(), definition).is_valid(value)
            is True
        )
        checked['documented_values'] += 1
    examples = json.loads((ROOT / 'docs/sim_protocol.invalid.json').read_text())
    for example in examples:
        definition, value = example['definition'], example['message']
        assert (
            fast_validator_for(schema_path(), definition).is_valid(value)
            == validator_for(schema_path(), definition).is_valid(value)
            is False
        ), example['name']
        checked['negative_examples'] += 1
    assert checked['documented_values'] >= 65 and checked['negative_examples'] == len(examples)
    output = ROOT / '.godot/protocol-schema/equivalence.json'
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(checked, indent=2) + '\n')


def test_both_schema_validators_are_test_dependencies():
    project = tomllib.loads((ROOT / 'pysim/pyproject.toml').read_text())
    for name in ('jsonschema', 'jsonschema-rs'):
        assert any(item.split('>=')[0] == name for item in project['dependency-groups']['dev'])
        assert not any(item.startswith(name) for item in project['project']['dependencies'])


@pytest.fixture
def coverage():
    result = Coverage()
    cases = [{'seed': 11, 'scenario': 'random'}, {'seed': 14, 'scenario': 'random'}, {'seed': 22, 'scenario': 'fixed'}]
    result.expect_cases(cases, {'seed': 30, 'scenario': 'key_door'}, panel_random_count=1)
    for route, ids in result.expected.items():
        result.cases[route].update(ids)
    for name, definition in schema()['$defs'].items():
        if 'enum' in definition:
            result.enums[name].update(definition['enum'])
    return result


def test_full_run_accepts_a_complete_manifest_without_fixed_case_counts(coverage, tmp_path):
    output = tmp_path / 'coverage.json'
    coverage.assert_complete(required=True, output=output)
    report = json.loads(output.read_text())
    assert report['complete'] and report['cases'] == report['expected_cases']


@pytest.mark.parametrize(
    'route,seed', [('internal', 11), ('internal', 22), ('internal', 30), ('panel-godot', 22), ('panel-python', 11)]
)
def test_full_run_rejects_each_missing_generated_case(coverage, tmp_path, route, seed):
    coverage.cases[route].remove(seed)
    output = tmp_path / 'coverage.json'
    with pytest.raises(AssertionError, match='Protocol schema coverage incomplete'):
        coverage.assert_complete(required=True, output=output)
    report = json.loads(output.read_text())
    assert not report['complete'] and report['missing_cases'][route] == [seed]


def test_full_run_rejects_wrong_cases_even_when_counts_match(coverage, tmp_path):
    coverage.cases['internal'].remove(22)
    coverage.cases['internal'].add(99)
    with pytest.raises(AssertionError, match='Protocol schema coverage incomplete'):
        coverage.assert_complete(required=True, output=tmp_path / 'coverage.json')


def test_full_run_requires_a_generated_manifest(tmp_path):
    with pytest.raises(AssertionError, match='manifest_loaded=False'):
        Coverage().assert_complete(required=True, output=tmp_path / 'coverage.json')


def test_full_run_never_skips_enum_comparison(coverage, tmp_path):
    coverage.enums['worldEventKind'].remove('area_exit')
    with pytest.raises(AssertionError, match='worldEventKind'):
        coverage.assert_complete(required=True, output=tmp_path / 'coverage.json')


def test_complete_coverage_keeps_enum_comparison_outside_verify(coverage, tmp_path):
    coverage.enums['worldEventKind'].remove('area_exit')
    with pytest.raises(AssertionError, match='worldEventKind'):
        coverage.assert_complete(required=False, output=tmp_path / 'coverage.json')


def test_local_run_reports_incomplete_coverage(coverage, tmp_path):
    coverage.cases['internal'].clear()
    coverage.enums['worldEventKind'].clear()
    output = tmp_path / 'coverage.json'
    coverage.assert_complete(required=False, output=output)
    assert not json.loads(output.read_text())['complete']
