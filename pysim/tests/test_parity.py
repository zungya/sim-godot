"""Byte parity through tools/run_sim.gd, never a second reference implementation."""
from pathlib import Path
import json
import os
import random
import select
import shutil
import socket
import struct
import subprocess
import time
import pytest
from conftest import ROOT, PARITY_COUNT
from pysim import EXPORT_VERSION, PROTOCOL_VERSION, UNITS_PER_TICK, Session, load_scene
from pysim.json_text import dumps, loads
from pysim.protocol import encode


class Peer:
    def __init__(self, godot, case):
        self.case, self.records = case, []
        self.session = Session(load_scene(case['export']))
        self.sock = self.stream = self.process = None
        self.stderr_path = Path(case['project']) / 'runner.stderr'
        self.stderr = self.stderr_path.open('w')
        with socket.socket() as port:
            port.bind(('127.0.0.1', 0))
            number = port.getsockname()[1]
        self.process = subprocess.Popen([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tools/run_sim.gd', '--', case['project'], case['uid'], '--port', str(number)], stdout=subprocess.PIPE, stderr=self.stderr)
        try:
            assert select.select([self.process.stdout], [], [], 15)[0], 'runner did not become ready'
            ready = self.process.stdout.readline()
            assert json.loads(ready)['type'] == 'ready', ready
            self.sock = socket.create_connection(('127.0.0.1', number), timeout=10)
            self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self.stream = self.sock.makefile('rb')
            self.compare(self.session.hello_line())
        except BaseException:
            self.close()
            raise

    def compare(self, expected):
        actual = self.stream.readline()
        self.records.append({'server_godot': actual.decode('utf-8', errors='replace'), 'server_pysim': expected})
        if actual != expected.encode('utf-8'):
            folder = ROOT / '.godot/pysim-parity/failures' / f"case-{self.case['seed']}"
            folder.mkdir(parents=True, exist_ok=True)
            (folder / 'records.json').write_text(json.dumps(self.records, ensure_ascii=False, indent=2))
            shutil.copytree(self.case['project'], folder / 'project', dirs_exist_ok=True)
            actual_text = actual.decode('utf-8', errors='replace')
            first = next((i for i, (a, b) in enumerate(zip(actual, expected.encode())) if a != b), min(len(actual), len(expected.encode())))
            (folder / 'first-difference.txt').write_text(f'byte {first}\nGodot: {actual_text}\npysim: {expected}')
            pytest.fail(f"case {self.case['seed']} {self.case['scenario']} differs at byte {first}; records: {folder}\nGodot: {actual_text[:500]}\npysim: {expected[:500]}")
        return json.loads(actual)

    def send(self, message):
        return self.batch([encode(message)])

    def batch(self, lines):
        expected = []
        raw = b''
        for line in lines:
            data = line if isinstance(line, bytes) else line.encode('utf-8')
            raw += data
            self.records.append({'client': data.decode('utf-8', errors='backslashreplace')})
            expected.extend(self.session.receive_line(data))
        expected.extend(encode(row) for row in self.session.advance())
        self.sock.sendall(raw)
        result = [self.compare(line) for line in expected]
        if self.session.closed:
            assert self.stream.readline() == b''
            assert self.process.wait(timeout=10) == 0
        return result

    def close(self):
        if self.stream is not None:
            self.stream.close()
        if self.sock is not None:
            self.sock.close()
        if self.process is not None:
            try:
                self.process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=3)
            if self.process.stdout:
                self.process.stdout.close()
        self.stderr.close()


def _choices(request, rng, forced=None):
    result = {}
    for agent in request['agents']:
        enabled = [row['name'] for row in agent['observation']['actions'] if row['enabled']]
        preferred = [name for name in enabled if name in ('pick', 'destroy', 'jump')]
        result[agent['character']] = rng.choice(preferred if preferred and rng.random() < 0.65 else enabled)
    if forced:
        result.update({id: action for id, action in forced.items() if id in result})
    return result


@pytest.mark.parametrize('index', range(PARITY_COUNT + 9))
def test_cli_parity(godot, generated, index):
    folder, cases = generated
    case = cases[index]
    peer = Peer(godot, case)
    rng = random.Random(case['seed'])
    try:
        # Include malformed syntax, raw UTF-8 and all stage-1 reachable error codes.
        invalid = ['{bad\n', '{"type":"end","\\u0074ype":"reset"}\n', '[]\n', '{"type":1}\n', '{"type":"unknown\\u0001中文"}\n', '{"type":"start"}\n', '{"type":"observe","characters":["character","character"]}\n', b'{"type":"end"}\xff\n',
                   b'{"type":"end"}\0garbage\n', '\ufeff{"type":"end"}\n', '{"type":"a\0b"}\n', b'{"type":"end"}\0\xff\n']
        for line in invalid:
            assert peer.batch([line])[0]['type'] == 'error'
        assert peer.send({'type': 'end'})[0]['code'] == 'not_started'
        request = peer.send({'type': 'start', 'world_state': index % 2 == 0})[0]
        initial = request
        assert peer.send({'type': 'start', 'world_state': False})[0]['code'] == 'invalid_message'
        assert peer.send({'type': 'actions', 'actions': {}})[0]['code'] == 'missing_actions'
        choices = {agent['character']: 'wait' for agent in request['agents']}
        assert peer.send({'type': 'actions', 'actions': {**choices, '不存在😀': 'wait'}})[0]['code'] == 'unknown_character'
        first = request['agents'][0]['character']
        assert peer.send({'type': 'actions', 'actions': {**choices, first: 'attack'}})[0]['reason'] == 'not_listed'
        for agent in request['agents']:
            disabled = next((row['name'] for row in agent['observation']['actions'] if not row['enabled']), None)
            if disabled:
                assert peer.send({'type': 'actions', 'actions': {**choices, agent['character']: disabled}})[0]['reason'] == 'unavailable'
                break
        assert peer.send({'type': 'observe', 'characters': ['不存在\x07']})[0]['code'] == 'unknown_character'
        all_actors = peer.session.kernel.actors.copy()
        assert peer.send({'type': 'observe', 'characters': all_actors})[0]['type'] == 'observation'
        assert peer.send({'type': 'observe', 'characters': []})[0]['agents'] == []
        guided = {
            'priority': {'character': 'right', 'character_2': 'left'},
            'pick_race': {'character': 'pick', 'character_2': 'pick'},
            'target_missing': {'character': 'destroy', 'character_2': 'destroy'},
            'jump_blocked': {'character': 'jump', 'character_2': 'wait'},
            'out_of_grid': {'character': 'up'},
            'frames_timer': {'character': 'wait', 'character_2': 'wait'},
            'unpickable': {'character': 'pick', 'character_2': 'wait'},
        }.get(case['scenario'])
        destroyed = []
        for step in range(20):
            forced = guided if step == 0 or case['scenario'] == 'frames_timer' else None
            if case['scenario'] == 'destroy_priority':
                forced = {a['character']: 'destroy' if a['character'] == 'character' and any(row['name'] == 'destroy' and row['enabled'] for row in a['observation']['actions']) else 'wait' for a in request['agents']}
            request = peer.send({'type': 'actions', 'actions': _choices(request, rng, forced)})[0]
            destroyed.extend(row['target'] for row in request['world']['events'] if row['kind'] == 'action' and row['action'] == 'destroy' and row['success'])
            if step == 0 and case['scenario'] != 'random':
                events = request['world']['events']
                expected_reason = {'priority': 'blocked', 'pick_race': 'target_missing', 'target_missing': 'target_missing', 'jump_blocked': 'destination_blocked', 'out_of_grid': 'out_of_grid'}.get(case['scenario'])
                if expected_reason:
                    assert any(row.get('reason') == expected_reason for row in events), (case['scenario'], events)
                if case['scenario'] == 'unpickable':
                    assert any(row['kind'] == 'action' and row['action'] == 'pick' and row['target'] == 'object_2' for row in events)
                    own = next(a for a in request['agents'] if a['character'] == 'character')['observation']
                    assert next(row for row in own['actions'] if row['name'] == 'pick')['enabled'] is False
            if step % 5 == 0:
                peer.send({'type': 'observe', 'characters': all_actors})
        if case['scenario'] == 'destroy_priority':
            assert destroyed == ['camera', 'object_2', 'terrain_2']
        # One TCP write is one CLI receive turn: valid intention, two not_waiting errors, end.
        batch = [encode({'type': 'actions', 'actions': _choices(request, rng)}), encode({'type': 'observe', 'characters': []}), encode({'type': 'actions', 'actions': {}}), encode({'type': 'end'})]
        result = peer.batch(batch)
        assert [row['type'] for row in result] == ['error', 'error', 'ended']
        assert result[0]['code'] == result[1]['code'] == 'not_waiting'
        assert peer.send({'type': 'actions', 'actions': {}})[0]['code'] == 'episode_ended'
        reset = peer.send({'type': 'reset'})[0]
        assert {**reset, 'episode': 1} == initial
        for _ in range(5):
            reset = peer.send({'type': 'actions', 'actions': _choices(reset, rng)})[0]
        peer.send({'type': 'close'})
        summary = ROOT / '.godot/pysim-parity/results' / folder.name
        summary.mkdir(parents=True, exist_ok=True)
        messages = [json.loads(row['server_godot']) for row in peer.records if 'server_godot' in row]
        events = [event for message in messages if 'world' in message for event in message['world']['events']]
        actors = [node['properties'] for node in peer.session.hello()['scene']['nodes'] if node['type'] == 'character']
        metrics = {'seed': case['seed'], 'scenario': case['scenario'], 'messages': len(messages), 'episodes': peer.session.episode, 'matched': True,
                   'errors': sorted({row['code'] for row in messages if row['type'] == 'error'}),
                   'event_kinds': sorted({row['kind'] for row in events}),
                   'actions': sorted({row['action'] for row in events if row['kind'] == 'action'}),
                   'action_failures': sorted({row['reason'] for row in events if row['kind'] == 'action' and not row['success']}),
                   'levels': sorted({actor['observation_level'] for actor in actors}), 'quotas': sorted({actor['quota'] for actor in actors}),
                   'controllers': sorted({actor['controller'] for actor in actors}),
                   'fractional_time': any(row.get('time', 0) % 60 != 0 for row in messages)}
        (summary / f"case-{case['seed']}.json").write_text(json.dumps(metrics))
        assert 'SCRIPT ERROR' not in peer.stderr_path.read_text() and 'ERROR:' not in peer.stderr_path.read_text()
    finally:
        peer.close()


def test_close_before_start(godot, generated):
    peer = Peer(godot, generated[1][0])
    try:
        assert peer.send({'type': 'close'}) == []
        assert peer.session.receive_line('{bad') == []
    finally:
        peer.close()


def test_schema_versions_and_float_bytes(generated):
    from pysim.scene import SCHEMA
    folder, _ = generated
    bundled = Path(__import__('pysim.scene', fromlist=['x']).__file__).with_name('schema.json')
    assert bundled.read_bytes() == (folder / 'schema.json').read_bytes()
    assert SCHEMA['export_version'] == EXPORT_VERSION
    assert json.loads((folder / 'versions.json').read_text()) == {'export': EXPORT_VERSION, 'protocol': PROTOCOL_VERSION, 'units': UNITS_PER_TICK}
    for sample in json.loads((folder / 'floats.json').read_text()):
        assert dumps(struct.unpack('<d', bytes.fromhex(sample['bits']))[0]) == sample['text']
    controls = (folder / 'controls.json').read_text().removesuffix('\n')
    assert dumps(loads(controls)) == controls


def test_godot_existing_nul_decode(godot, generated):
    peer = Peer(godot, generated[1][0])
    try:
        reply = peer.batch(['{"type":"a\\u0000b"}\n'])[0]
        assert reply == {'type': 'error', 'code': 'unknown_type', 'message': '未知消息类型：a\ufffdb'}
        peer.send({'type': 'close'})
    finally:
        peer.close()


@pytest.mark.parametrize('line', [
    b'{"type":"start","world_state":false}\0\n',
    b'{"type":"end"}\0garbage\n',
    b'\xef\xbb\xbf{"type":"end"}\n',
    b'{"type":"close"}\0{"type":"start"}\n',
    b'{"type":"a\0b"}\n',
    b'{"type":"end","x":"\0"}\n',
    b'{"type":"a\rb"}\n',
    b'{"type":\r"end"}\n',
    b'{"type":"end"}\xef\xbb\xbf\n',
    b'\xef\xbb\xbf\xef\xbb\xbf{"type":"end"}\n',
    b'{"type":"end"}\0\xff\n',
    b'\xff\0{"type":"end"}\n',
    b'{"a\\u0000":1,"a\\ufffd":2}\n',
    b'\xef\xbb\xbf{"type":"start","world_state":false}\0ignored\n',
    b'\0{"type":"close"}\n',
    b'{"type":"end"}\0\xef\xbb\xbf\n',
    b'{"type":"unterminated\n',
    b'{"type":"unterminated\r\n',
])
def test_transport_line_decoding(godot, generated, line):
    peer = Peer(godot, generated[1][0])
    try:
        reply = peer.batch([line])
        text_session = Session(load_scene(peer.case['export']))
        # A str containing surrogateescaped invalid bytes must fail before NUL truncation too.
        assert text_session.exchange_line(line.decode('utf-8', errors='surrogateescape')) == [encode(row) for row in reply]
        if not peer.session.closed:
            peer.send({'type': 'close'})
    finally:
        peer.close()


def test_actual_editor_and_cli_exports(godot, generated):
    folder = generated[0] / 'editor-interop'
    folder.mkdir()
    result = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tests/pysim_parity/editor_export.gd', '--', str(folder)], capture_output=True, text=True, timeout=30)
    assert result.returncode == 0, result.stdout + result.stderr
    assert 'SCRIPT ERROR' not in result.stderr and 'ERROR:' not in result.stderr, result.stderr
    editor = load_scene(folder / 'editor.simscene.json')
    cli = load_scene(folder / 'cli.simscene.json')
    assert editor.export() == cli.export() and editor.export()['name'] == 'Python互操作'
    assert Session(editor).start()[0]['agents'][0]['character'] == 'character'
    for command in ('check', 'run'):
        args = ['--steps', '3', '--seed', '0'] if command == 'run' else []
        result = subprocess.run([__import__('sys').executable, '-m', 'pysim', command, str(folder / 'editor.simscene.json'), *args], capture_output=True, text=True, timeout=10)
        assert result.returncode == 0, result.stderr
