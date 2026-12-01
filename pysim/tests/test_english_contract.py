"""Fixed-English boundaries, with Unicode user data kept verbatim."""
from copy import deepcopy
import json
import re
import subprocess
import sys

import pytest

from pysim import EXPORT_VERSION, PROTOCOL_VERSION, Scene, SceneError, Session
from pysim.gateway.hub import EXTERNAL_BUSY, LINK_BUSY
from pysim.json_text import JsonError, dumps, loads
from pysim.scene import SCHEMA
from conftest import ROOT
from test_rules import scene as rule_scene
from test_scene import example, node

NON_ENGLISH = re.compile(r'[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]')


def test_schema_and_busy_messages_are_fixed_english():
    assert not NON_ENGLISH.search(json.dumps(SCHEMA, ensure_ascii=False))
    assert (EXPORT_VERSION, PROTOCOL_VERSION) == (8, 5)
    assert json.loads(LINK_BUSY)['message'] == 'A simulation is already attached to the panel.'
    assert json.loads(EXTERNAL_BUSY)['message'] == 'A client is already connected.'


JSON_ERROR_CASES = [
    ('{bad', 'Object keys must use double quotes'),
    ('true false', 'Unexpected content after the JSON value'),
    ('{"a":1,"a":2}', 'Duplicate object key: a'),
    ('{"a" 1}', 'Expected a colon after the object key'),
    ('[1 2]', 'Expected a comma or closing bracket'),
    ('{"a":1 "b":2}', 'Expected a comma or closing brace'),
    ('"\\u123"', 'Invalid Unicode escape'),
    ('"\\u12', 'Incomplete Unicode escape'),
    ('"\\uD800"', 'A Unicode high surrogate must be followed by a low surrogate'),
    ('"\\uDC00"', 'A Unicode low surrogate requires a preceding high surrogate'),
    ('"\\uD800\\u0041"', 'Invalid Unicode low surrogate'),
    ('"\\q"', 'Invalid string escape'),
    ('"unfinished', 'Missing closing double quote in string'),
    ('1.', 'Expected a digit after the decimal point'),
    ('1e+', 'Expected a digit in the exponent'),
    ('-', 'Invalid JSON number'),
    ('NaN', 'Expected a JSON value'),
    ('["\x01"]', 'Strings must not contain unescaped control characters'),
    ('9223372036854775808', 'Integer is outside the signed 64-bit range'),
    ('[' * 65, 'JSON nesting must not exceed 64 levels'),
]


@pytest.mark.parametrize('source,message', JSON_ERROR_CASES)
def test_json_error_templates(source, message):
    with pytest.raises(JsonError) as issue:
        loads(source)
    assert issue.value.message == message
    assert not NON_ENGLISH.search(message)


@pytest.mark.parametrize('module,args', [
    ('pysim', ['--help']), ('pysim', ['check', '--help']),
    ('pysim', ['run', '--help']), ('pysim', ['connect', '--help']),
    ('pysim.gateway', ['--help']), ('pysim.gateway', ['--sim-port', '0']),
    ('pysim.gateway', ['--config', '']),
])
def test_cli_fixed_text_is_english(module, args):
    result = subprocess.run([sys.executable, '-m', module, *args], capture_output=True, text=True, timeout=15)
    assert result.returncode == (0 if '--help' in args else 2)
    assert result.stdout or result.stderr
    assert not NON_ENGLISH.search(result.stdout + result.stderr)


def test_missing_torch_import_error_is_fixed_english():
    script = '''
import importlib.abc
import sys
sys.path.insert(0, sys.argv[1])
class NoTorch(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path=None, target=None):
        if fullname == 'torch':
            raise ModuleNotFoundError("No module named 'torch'", name='torch')
sys.meta_path.insert(0, NoTorch())
try:
    import pysim.rl
except ImportError as error:
    print(str(error))
else:
    raise AssertionError('Expected optional dependency hint')
'''
    result = subprocess.run([sys.executable, '-I', '-c', script, str(ROOT / 'pysim/src')],
                            capture_output=True, text=True, timeout=15)
    assert result.returncode == 0 and result.stderr == ''
    assert result.stdout == ('pysim.rl requires the optional PyTorch dependency; '
                             'run uv sync --project pysim --extra torch, or install pysim[torch].\n')
    assert not NON_ENGLISH.search(result.stdout)


def test_check_syntax_error_uses_ascii_line_parentheses(tmp_path):
    file = tmp_path / 'invalid.json'
    file.write_text('{\n "name": 1')
    result = subprocess.run([sys.executable, '-m', 'pysim', 'check', str(file)],
                            capture_output=True, text=True, timeout=15)
    assert result.returncode == 1 and result.stdout == ''
    assert 'JSON_SYNTAX' in result.stderr
    assert result.stderr.endswith('Expected a comma or closing brace (line 2)\n')
    assert not NON_ENGLISH.search(result.stderr)


def test_library_descriptions_match_godot_shared_fixture():
    actual = {}
    for catcher, label in [('red', 'capture'), ('blue', 'runner_capture')]:
        data = rule_scene({'type': 'capture', 'catcher': catcher})
        for actor, name in zip(data['nodes'], ['Alpha', 'Bravo']):
            actor['properties']['name'] = name
        session = Session(Scene(data))
        session.start()
        session.actions({'c0': 'right', 'c1': 'wait'})
        actual[label] = session.kernel.elimination('c1' if catcher == 'red' else 'c0')['message']
    data = rule_scene({'type': 'fps', 'health': 1, 'attack_quota': 1, 'attack_damage': 1})
    for actor, name in zip(data['nodes'], ['Alpha', 'Bravo']):
        actor['properties']['name'] = name
    data['nodes'][1]['properties']['actions'].append({'name': 'pick', 'quota': 1})
    data['nodes'].append(node('object', 'key', name='Key', position=[1, 0]))
    session = Session(Scene(data))
    session.start()
    assert session.actions({'c0': 'wait', 'c1': 'pick'})[0]['type'] == 'request'
    session.actions({'c0': 'attack', 'c1': 'wait'})
    actual['health'] = session.kernel.elimination('c1')['message']
    actual['drop'], = [event['message'] for event in session.kernel.world_events if event['kind'] == 'drop']
    expected = json.loads((ROOT / 'tests/fixtures/i18n_messages.json').read_text())
    assert actual == expected
    assert not NON_ENGLISH.search(json.dumps(actual, ensure_ascii=False))


def test_user_data_and_echoes_are_not_translated(tmp_path):
    raw = example()
    raw['name'] = '地图「样例」（Ａ）😀'
    raw['nodes'][0]['properties']['name'] = '角色中文😀'
    before = deepcopy(raw)
    scene = Scene(raw)
    session = Session(scene)
    assert raw == before == scene.export()
    assert session.hello()['scene'] == before
    issue = session.receive({'type': '用户数据😀'})[0]
    assert issue['message'] == 'Unknown message type: 用户数据😀'
    raw['nodes'][0]['properties']['quota'] = True
    with pytest.raises(SceneError) as error:
        Scene(raw)
    assert not NON_ENGLISH.search(error.value.message)
    file = tmp_path / 'scene.simscene.json'
    file.write_text(dumps(raw))
    result = subprocess.run([sys.executable, '-m', 'pysim', 'check', str(file)], capture_output=True, text=True, timeout=15)
    assert result.returncode == 1 and 'nodes[0].properties.quota' in result.stderr
    assert not NON_ENGLISH.search(result.stderr)
