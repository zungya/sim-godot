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
from test_scene import example

HAN = re.compile(r'[\u4e00-\u9fff]')


def test_schema_and_busy_messages_are_fixed_english():
    assert not HAN.search(json.dumps(SCHEMA, ensure_ascii=False))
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
    assert not HAN.search(message)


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
    assert not HAN.search(result.stdout + result.stderr)


def test_user_data_and_echoes_are_not_translated(tmp_path):
    raw = example()
    raw['name'] = '地图😀'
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
    assert not HAN.search(error.value.message)
    file = tmp_path / 'scene.simscene.json'
    file.write_text(dumps(raw))
    result = subprocess.run([sys.executable, '-m', 'pysim', 'check', str(file)], capture_output=True, text=True, timeout=15)
    assert result.returncode == 1 and 'nodes[0].properties.quota' in result.stderr
    assert not HAN.search(result.stderr)
