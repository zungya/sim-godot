"""Standalone v5 schema, documented examples, negative witnesses and enum drift."""

import ast
from copy import deepcopy
import inspect
import json
import re
from pathlib import Path
import pytest
from jsonschema import Draft202012Validator, ValidationError
from pysim import EXPORT_VERSION, PROTOCOL_VERSION, UNITS_PER_TICK, Scene, load_scene
from pysim import protocol
from pysim.rules import FpsRule
from pysim.scene import ACTIONS, SCHEMA
from pysim.logic import IMPLEMENTED_TYPES
from conftest import ROOT
from protocol_contract import Trace, schema, validate


def test_schema_is_2020_12_and_all_current_objects_are_closed():
    document = schema()
    assert document['$schema'] == 'https://json-schema.org/draft/2020-12/schema'
    Draft202012Validator.check_schema(document)

    def visit(value, path=()):
        if isinstance(value, dict):
            if value.get('type') == 'object':
                if path == ('$defs', 'scene'):
                    assert value['additionalProperties'] is True
                elif path == ('$defs', 'actionChoices'):
                    assert value['additionalProperties'] == {
                        '$ref': '#/$defs/actionName'
                    }
                else:
                    assert value['additionalProperties'] is False, path
            for key, item in value.items():
                visit(item, (*path, key))
        elif isinstance(value, list):
            for index, item in enumerate(value):
                visit(item, (*path, index))

    visit(document)
    hello = document['$defs']['hello']['properties']
    assert hello['version']['const'] == PROTOCOL_VERSION
    assert hello['units_per_tick']['const'] == UNITS_PER_TICK
    assert (
        document['$defs']['scene']['properties']['version']['const'] == EXPORT_VERSION
    )
    assert set(document['$defs']['scene']['properties']) == {'format', 'version'}


def test_registered_enums_match_the_schema():
    definitions = schema()['$defs']

    def options(kind, name):
        return next(
            p['options']
            for p in SCHEMA['types'][kind]['properties']
            if p['name'] == name
        )

    for definition, kind, name in [
        ('observationLevel', 'character', 'observation_level'),
        ('faction', 'character', 'faction'),
        ('facing', 'character', 'facing'),
    ]:
        assert set(definitions[definition]['enum']) == set(options(kind, name))
    assert set(definitions['terrainKind']['enum']) == set(
        options('terrain', 'kind')
    ) - {''}
    assert set(definitions['logicCause']['enum']) == IMPLEMENTED_TYPES['when']
    tree = ast.parse(inspect.getsource(protocol.client_message_error))
    client_types = next(
        node.comparators[0]
        for node in ast.walk(tree)
        if isinstance(node, ast.Compare)
        and isinstance(node.ops[0], ast.NotIn)
        and isinstance(node.left, ast.Name)
        and node.left.id == 'kind'
    )
    assert set(definitions['clientType']['enum']) == set(ast.literal_eval(client_types))
    source = ast.parse(Path(protocol.__file__).read_text())
    errors = {
        node.args[0].value
        for node in ast.walk(source)
        if isinstance(node, ast.Call)
        and isinstance(node.func, ast.Name)
        and node.func.id == 'error'
        and isinstance(node.args[0], ast.Constant)
    }
    from pysim.gateway.hub import EXTERNAL_BUSY

    errors.add(json.loads(EXTERNAL_BUSY)['code'])
    assert set(definitions['errorCode']['enum']) == errors
    gd = (ROOT / 'editor/core/sim/simulation_protocol.gd').read_text()
    assert set(definitions['endedReason']['enum']) == set(
        re.findall(r'_end\("([a-z_]+)"\)', gd)
    )
    automatic = ast.parse(inspect.getsource(FpsRule))
    rule_actions = {
        value.value
        for node in ast.walk(automatic)
        if isinstance(node, ast.Dict)
        for key, value in zip(node.keys, node.values)
        if isinstance(key, ast.Constant)
        and key.value == 'name'
        and isinstance(value, ast.Constant)
    }
    assert set(definitions['actionName']['enum']) == set(ACTIONS) | rule_actions
    for direction in ('client', 'server'):
        assert definitions[direction + 'Message']['oneOf'] == [
            {'$ref': '#/$defs/' + name}
            for name in definitions[direction + 'Type']['enum']
        ]


def jsonc(text):
    return re.sub(
        r'"(?:\\.|[^"\\])*"|//[^\n]*',
        lambda match: '' if match[0].startswith('//') else match[0],
        text,
    )


def test_all_documented_json_blocks_and_inline_messages():
    count = 0
    for path in [
        ROOT / 'docs/sim_protocol.md',
        *[
            ROOT / f'docs/instruction/formatinput-interface.{lang}.md'
            for lang in ('zh', 'en')
        ],
    ]:
        text = path.read_text()
        blocks = list(re.finditer(r'```(jsonc?)\n(.*?)```', text, re.S))
        for block in blocks:
            prefix = text[: block.start()]
            marker = re.search(
                r'<!-- protocol-schema: ([A-Za-z]+) -->\s*(?:<!-- protocol-example -->\s*)?$',
                prefix,
            )
            assert marker is not None, (path, text.count('\n', 0, block.start()) + 1)
            body = jsonc(block[2]) if block[1] == 'jsonc' else block[2]
            decoder = json.JSONDecoder()
            while body.strip():
                value, end = decoder.raw_decode(body.lstrip())
                definition = marker[1]
                if definition == 'message':
                    Draft202012Validator(schema()).validate(value)
                else:
                    validate(value, definition)
                if definition == 'scene':
                    Scene(value)
                if isinstance(value, dict) and value.get('type') == 'hello':
                    Scene(value['scene'])
                body = body.lstrip()[end:]
                count += 1
        # Inline protocol messages are complete examples too; export-rule fragments remain outside v5.
        for literal in re.findall(r'(?<!`)`([^`\n]+)`(?!`)', text):
            if not literal.startswith('{'):
                continue
            value = json.loads(literal)
            if (
                isinstance(value, dict)
                and value.get('type')
                in schema()['$defs']['clientType']['enum']
                + schema()['$defs']['serverType']['enum']
            ):
                Draft202012Validator(schema()).validate(value)
                count += 1
    assert count >= 65


def test_negative_examples():
    examples = json.loads((ROOT / 'docs/sim_protocol.invalid.json').read_text())
    assert len({example['name'] for example in examples}) == len(examples) >= 15
    for example in examples:
        with pytest.raises(ValidationError):
            validate(example['message'], example['definition'])


def test_copy_mutations_are_detected_by_real_messages():
    from pysim import Session

    request = Session(load_scene(ROOT / 'pysim/examples/key_door.simscene.json')).start(
        True
    )[0]
    for change in ('field', 'enum'):
        mutant = deepcopy(schema())
        if change == 'field':
            del mutant['$defs']['self']['properties']['position']
        else:
            mutant['$defs']['actionName']['enum'].remove('wait')
        Draft202012Validator.check_schema(mutant)
        assert not Draft202012Validator(mutant).is_valid(request), change


def test_real_editor_ended_messages(generated):
    scene = load_scene(ROOT / 'pysim/examples/fps.simscene.json').export()
    trace = Trace(scene, 'editor')
    messages = json.loads((generated[0] / 'editor_messages.json').read_text())
    assert [m['episode'] for m in messages] == [0, 1]
    for message in messages:
        assert message['reason'] == 'editor'
        from pysim.protocol import encode

        trace.server(encode(message))


def test_jsonschema_is_test_only_and_core_runs_without_it():
    import subprocess
    import sys
    import tomllib

    project = tomllib.loads((ROOT / 'pysim/pyproject.toml').read_text())
    assert not any(
        item.startswith('jsonschema') for item in project['project']['dependencies']
    )
    assert any(
        item.startswith('jsonschema') for item in project['dependency-groups']['dev']
    )
    script = """
import importlib.abc, sys
sys.path.insert(0, sys.argv[1])
class NoJsonschema(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path=None, target=None):
        if fullname == 'jsonschema': raise ModuleNotFoundError('test-only dependency is unavailable')
sys.meta_path.insert(0, NoJsonschema())
from pysim import Session, load_scene
session = Session(load_scene(sys.argv[2]))
assert session.start(True)[0]['type'] == 'request'
assert session.actions({'character':'wait'})[0]['type'] == 'request'
assert 'jsonschema' not in sys.modules
"""
    result = subprocess.run(
        [
            sys.executable,
            '-I',
            '-c',
            script,
            str(ROOT / 'pysim/src'),
            str(ROOT / 'pysim/examples/key_door.simscene.json'),
        ],
        capture_output=True,
        text=True,
        timeout=15,
    )
    assert result.returncode == 0, result.stdout + result.stderr
