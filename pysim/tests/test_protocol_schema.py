"""Standalone v5 schema, documented examples, negative witnesses and enum drift."""

from copy import deepcopy
import json
import pytest
from jsonschema import Draft202012Validator, ValidationError
from pysim import EXPORT_VERSION, PROTOCOL_VERSION, UNITS_PER_TICK, Scene, load_scene
from pysim import protocol
from pysim.rules import FpsRule
from pysim.scene import ACTIONS, SCHEMA
from pysim.logic import IMPLEMENTED_TYPES
from conftest import ROOT
from protocol_contract import Trace, documented_values, schema, validate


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


def test_registered_enums_match_the_schema(generated):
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
    registry = json.loads((generated[0] / 'protocol-registry.json').read_text())
    assert set(definitions['clientType']['enum']) == set(protocol.CLIENT_TYPES)
    assert (set(definitions['errorCode']['enum'])
            == set(protocol.ERROR_CODES) == set(registry['error_codes']))
    assert 'editor' not in protocol.ENDED_REASONS
    assert (set(definitions['endedReason']['enum'])
            == set(registry['ended_reasons']) == set(protocol.ENDED_REASONS) | {'editor'})
    assert set(definitions['actionName']['enum']) == set(ACTIONS) | {FpsRule.ACTION}
    for direction in ('client', 'server'):
        assert definitions[direction + 'Message']['oneOf'] == [
            {'$ref': '#/$defs/' + name}
            for name in definitions[direction + 'Type']['enum']
        ]


def test_all_documented_json_blocks_and_inline_messages():
    count = 0
    for definition, value in documented_values():
        validate(value, definition)
        if definition == 'scene':
            Scene(value)
        if isinstance(value, dict) and value.get('type') == 'hello':
            Scene(value['scene'])
        count += 1
    assert count >= 65


def test_protocol_constructors_reject_unregistered_values(monkeypatch):
    from pysim import Session

    with pytest.raises(AssertionError, match='unregistered'):
        protocol.error('unregistered', 'test')
    session = Session(load_scene(ROOT / 'pysim/examples/key_door.simscene.json'))
    session.start()
    monkeypatch.setattr(protocol, 'ENDED_REASONS', ('eliminated',))
    with pytest.raises(AssertionError, match='client'):
        session.end()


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
