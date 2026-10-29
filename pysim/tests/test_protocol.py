from copy import deepcopy
import json
import re
import subprocess
import sys
import pytest
from conftest import ROOT
from test_scene import example, node
from pysim import Scene, Session
from pysim.json_text import dumps, loads
from pysim.protocol import encode


def session():
    raw = example()
    raw['grid'].update(columns=8, rows=8)
    raw['nodes'][0]['properties']['actions'] = [{'name': name, 'quota': 1} for name in ('up', 'down', 'left', 'right', 'wait', 'pick')]
    raw['nodes'][0]['properties']['actions'] += [{'name': 'destroy'}, {'name': 'jump'}]
    raw['nodes'] += [node('character', 'second', name='second', position=[3, 0], action_priority=2, controller='formatInput', quota=2), node('character', 'direct', name='direct', position=[7, 7], action_priority=3, controller='directInput')]
    return Session(Scene(raw))


def test_dictionary_lines_convenience_and_failed_batch_atomicity():
    s = session()
    request = s.start(True)[0]
    assert request['type'] == 'request' and len(request['agents']) == 2
    baseline = s.observe(['character', 'second', 'direct'])
    waiting = s.kernel.waiting.copy()
    assert s.actions({'character': 'wait', 'second': 'attack'})[0]['code'] == 'invalid_action'
    assert s.observe(['character', 'second', 'direct']) == baseline
    assert s.kernel.waiting == waiting and s.kernel.time == 0
    peer = session()
    assert s.hello_line() == peer.hello_line()
    peer.exchange_line('{"type":"start","world_state":true}\n')
    actual = s.actions({'character': 'right', 'second': 'wait'})
    expected = [loads(line) for line in peer.exchange_line('{"type":"actions","actions":{"character":"right","second":"wait"}}\n')]
    assert actual == expected
    assert actual[0]['time'] == 30 and [a['character'] for a in actual[0]['agents']] == ['second']
    assert s.actions({'character': 'wait', 'second': 'wait'})[0]['code'] == 'missing_actions'
    end = s.end()[0]
    assert end == {'type': 'ended', 'episode': 1, 'time': 30, 'reason': 'client'}
    assert s.start()[0]['code'] == 'episode_ended'
    reset = s.reset()[0]
    assert {**reset, 'episode': 1} == request
    assert s.close()[0]['reason'] == 'client'
    assert s.receive({'type': 'reset'}) == [] and s.receive_line('{bad\n') == []


def test_raw_batched_host_boundary():
    s = session()
    s.start()
    assert s.receive_line('{"type":"actions","actions":{"character":"wait","second":"wait"}}\n') == []
    assert loads(s.receive_line('{"type":"observe","characters":[]}\n')[0])['code'] == 'not_waiting'
    assert s.end()[0]['time'] == 0  # End before the CLI host's advance phase.
    assert s.advance() == []


def test_observe_is_snapshot_does_not_consume_cursors():
    s = session()
    original = s.hello()
    original['scene']['nodes'][0]['properties']['name'] = 'mutated'
    assert s.hello()['scene']['nodes'][0]['properties']['name'] == 'character'
    request = s.start()[0]
    for _ in range(4):
        request = s.actions({a['character']: 'wait' for a in request['agents']})[0]
    first = s.observe(['direct'])
    again = s.observe(['direct'])
    assert first == again and first[0]['agents'][0]['observation']['events']
    first[0]['agents'][0]['observation']['events'].clear()
    assert s.observe(['direct']) == again
    s.end()
    assert s.close() == []


def test_complete_documented_exchange_byte_for_byte():
    block = (ROOT / 'docs/sim_protocol.md').read_text().split('<!-- protocol-example -->')[1].split('```json\n')[1].split('```')[0]
    lines = block.splitlines(keepends=True)
    hello = loads(lines[0])
    s = Session(Scene(hello['scene']))
    actual = [s.hello_line()]
    clients = ('start', 'actions', 'observe', 'end', 'reset', 'close')
    for line in lines[1:]:
        if loads(line)['type'] in clients:
            actual.append(line)
            actual.extend(s.exchange_line(line))
    assert actual == lines


def test_cli_check_run_and_precise_error_path(tmp_path):
    raw = example()
    file = tmp_path / 'scene.simscene.json'
    file.write_text(dumps(raw))
    command = [sys.executable, '-m', 'pysim']
    result = subprocess.run([*command, 'check', str(file)], capture_output=True, text=True)
    assert result.returncode == 0 and 'sim-scene 8' in result.stdout and '1 nodes' in result.stdout
    result = subprocess.run([*command, 'run', str(file), '--steps', '4', '--seed', '19'], capture_output=True, text=True)
    assert result.returncode == 0 and '4 decisions, tick 4, reason=client' in result.stdout
    raw['nodes'][0]['properties']['quota'] = 1.0
    file.write_text(dumps(raw))
    result = subprocess.run([*command, 'check', str(file)], capture_output=True, text=True)
    assert result.returncode != 0 and 'nodes[0].properties.quota' in result.stderr
    result = subprocess.run([*command, 'run', str(file), '--steps', '0'], capture_output=True, text=True)
    assert result.returncode != 0 and 'positive' in result.stderr


def test_optimized_python_preserves_submissions_and_wire_bytes(tmp_path):
    file = tmp_path / 'optimized.simscene.json'
    file.write_text(dumps(session().hello()['scene']))
    script = '''
import sys
from pysim import Session, load_scene
from pysim.protocol import encode
s = Session(load_scene(sys.argv[1]))
print(s.hello_line(), end='')
request = s.start(True)[0]
print(encode(request), end='')
for _ in range(8):
    replies = s.actions({a['character']: 'wait' for a in request['agents']})
    for row in replies: print(encode(row), end='')
    request = replies[0]
for row in s.observe(['direct']) + s.end() + s.reset() + s.close():
    print(encode(row), end='')
'''
    ordinary = subprocess.run([sys.executable, '-c', script, str(file)], capture_output=True, timeout=15)
    optimized = subprocess.run([sys.executable, '-O', '-c', script, str(file)], capture_output=True, timeout=15)
    assert ordinary.returncode == optimized.returncode == 0, (ordinary.stderr, optimized.stderr)
    assert ordinary.stdout == optimized.stdout
    replies = [json.loads(line) for line in ordinary.stdout.splitlines()]
    assert max(row['time'] for row in replies if row['type'] == 'request') > 60
    assert any(event['kind'] == 'action' and event['actor'] == 'direct' for row in replies if 'world' in row for event in row['world']['events'])
