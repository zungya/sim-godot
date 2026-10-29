"""Both TCP sources compared with independent direct Godot CLI connections."""
import json
from pathlib import Path
import random
import select
import socket
import subprocess
import pytest
from conftest import ROOT, LOGIC_FIXED, PHASE_TWO_FIXED, signal_coverage
from pysim.gateway import Source
from pysim.protocol import encode
from test_gateway import free_port, hosts
from test_logic import assert_trace
from test_parity import Peer, phase_two_choices, check_phase_two_fixed

RANDOM_CASES = 20
FIXED_CASES = 9 + len(LOGIC_FIXED) + len(PHASE_TWO_FIXED)


class Runner:
    def __init__(self, godot, case, label='gateway-backend'):
        self.port = free_port()
        self.stderr_path = Path(case['project']) / f'{label}.stderr'
        self.stderr = self.stderr_path.open('w')
        self.process = subprocess.Popen([godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tools/run_sim.gd', '--', case['project'], case['uid'], '--port', str(self.port)], stdout=subprocess.PIPE, stderr=self.stderr)
        try:
            assert select.select([self.process.stdout], [], [], 15)[0]
            assert json.loads(self.process.stdout.readline())['type'] == 'ready'
        except BaseException:
            self.close(); raise

    def close(self):
        try: self.process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.process.kill(); self.process.wait(timeout=3)
        self.process.stdout.close(); self.stderr.close()


class Through:
    def __init__(self, host, direct):
        self.direct = direct
        self.sock = socket.create_connection(('127.0.0.1', host.gateway.port), timeout=10)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.stream = self.sock.makefile('rb')
        self.messages = 1
        assert self.stream.readline() == direct.records[0]['server_godot'].encode()

    def batch(self, lines, fragment=False):
        start = len(self.direct.records)
        result = self.direct.batch(lines)
        raw = b''.join(line if isinstance(line, bytes) else line.encode() for line in lines)
        if fragment:
            split = raw.index('😀'.encode()) + 2
            self.sock.sendall(raw[:split])
            assert not select.select([self.sock], [], [], 0.03)[0]
            self.sock.sendall(raw[split:])
        else: self.sock.sendall(raw)
        for row in self.direct.records[start:]:
            if 'server_godot' not in row: continue
            assert self.stream.readline() == row['server_godot'].encode()
            self.messages += 1
        if self.direct.session.closed: assert self.stream.read() == b''
        return result

    def send(self, value):
        return self.batch([encode(value)])

    def close(self):
        self.stream.close(); self.sock.close()


@pytest.fixture(scope='session')
def gateway_results(generated):
    folder = ROOT / '.godot/pysim-gateway-parity' / generated[0].name
    folder.mkdir(parents=True, exist_ok=True)
    yield folder
    rows = [json.loads(path.read_text()) for path in folder.glob('*.json')]
    summary = {}
    for kind in ('godot', 'python'):
        cases = [row for row in rows if row['source'] == kind]
        summary[kind] = {'random_sessions': sum(row['scenario'] == 'random' for row in cases), 'fixed_sessions': sum(row['scenario'] != 'random' for row in cases), 'server_messages': sum(row['messages'] for row in cases), 'episodes': sum(row['episodes'] for row in cases), 'matched': all(row['matched'] for row in cases), 'complete': len(cases) == RANDOM_CASES + FIXED_CASES,
                         'scenarios': sorted({row['scenario'] for row in cases}), 'signal_features': sorted({feature for row in cases for feature in row['signal_features']}), 'signal_field_counts': sorted({size for row in cases for size in row['signal_field_counts']})}
        if summary[kind]['complete']:
            assert summary[kind]['random_sessions'] == 20 and summary[kind]['fixed_sessions'] == 35
            assert len(summary[kind]['signal_features']) == 10
            assert {0, 2, 3} <= set(summary[kind]['signal_field_counts'])
    (ROOT / '.godot/pysim-gateway-parity/summary.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')


def choices_for(case, request, rng, step):
    if case['phase'] == 3:
        return {agent['character']: case['trace'][step].get(agent['character'], 'wait') for agent in request['agents']}
    if case['phase'] == 2: return phase_two_choices(request, rng, case['scenario'])
    guided = {'priority': {'character': 'right', 'character_2': 'left'}, 'pick_race': {'character': 'pick', 'character_2': 'pick'}, 'target_missing': {'character': 'destroy', 'character_2': 'destroy'}, 'jump_blocked': {'character': 'jump', 'character_2': 'wait'}, 'out_of_grid': {'character': 'up'}, 'frames_timer': {'character': 'wait', 'character_2': 'wait'}, 'unpickable': {'character': 'pick', 'character_2': 'wait'}}
    result = {}
    for agent in request['agents']:
        enabled = [row['name'] for row in agent['observation']['actions'] if row['enabled']]
        id = agent['character']
        result[id] = rng.choice(enabled)
        if step == 0 or case['scenario'] == 'frames_timer': result[id] = guided.get(case['scenario'], {}).get(id, result[id])
        if case['scenario'] == 'destroy_priority': result[id] = 'destroy' if id == 'character' and 'destroy' in enabled else 'wait'
    return result


@pytest.mark.parametrize('kind', ['godot', 'python'])
@pytest.mark.parametrize('index', range(RANDOM_CASES + FIXED_CASES))
def test_both_gateway_sources_match_direct_cli(godot, generated, hosts, gateway_results, kind, index):
    cases = [case for case in generated[1] if case['scenario'] == 'random'][:RANDOM_CASES] + [case for case in generated[1] if case['scenario'] != 'random']
    case, backend, through = cases[index], None, None
    direct = Peer(godot, case)
    try:
        if kind == 'godot': backend = Runner(godot, case)
        host = hosts(Source(port=backend.port) if backend else Source(kind='python', scene=case['export']))
        through = Through(host, direct)
        # The busy response is supplied by the chosen backend, byte for byte.
        with socket.create_connection(direct.sock.getpeername(), timeout=5) as direct_busy, socket.create_connection(('127.0.0.1', host.gateway.port), timeout=5) as via_busy:
            with direct_busy.makefile('rb') as first, via_busy.makefile('rb') as second:
                assert first.readline() == second.readline() == b'{"type":"error","code":"busy","message":"\xe5\xb7\xb2\xe6\x9c\x89\xe5\xae\xa2\xe6\x88\xb7\xe7\xab\xaf\xe8\xbf\x9e\xe6\x8e\xa5\xe3\x80\x82"}\n'
                assert first.read() == second.read() == b''
        if index == 0:
            assert through.batch(['{"type":"未知😀"}\r\n'], fragment=True)[0]['code'] == 'unknown_type'
        assert len(through.batch([b'\xff\n', b'{bad\r\n', b'{"type":"end"}\n'])) == 3
        initial = through.send({'type': 'start', 'world_state': True})[0]
        rng = random.Random(case['seed'])
        for episode in range(2):
            request, trace = initial, [initial]
            limit = len(case['trace']) if case['phase'] == 3 else (50 if episode == 0 else 20)
            for step in range(limit):
                if request['type'] == 'ended': break
                if case['phase'] == 2 and step % 5 == 0:
                    alive = [id for id in direct.session.kernel.actors if direct.session.kernel.exists(id)]
                    assert through.send({'type': 'observe', 'characters': alive})[0]['type'] == 'observation'
                    dead = [id for id in direct.session.kernel.actors if not direct.session.kernel.exists(id)]
                    if dead: assert through.send({'type': 'observe', 'characters': dead[:1]})[0]['code'] == 'eliminated'
                choices = choices_for(case, request, rng, step)
                if step == 2:
                    reply = through.batch([encode({'type': 'actions', 'actions': choices}), encode({'type': 'observe', 'characters': []})])
                    assert reply[0]['code'] == 'not_waiting'
                    request = reply[1]
                else: request = through.send({'type': 'actions', 'actions': choices})[0]
                trace.append(request)
            if case['phase'] == 3: assert_trace(case['scenario'], trace)
            if request['type'] != 'ended': through.send({'type': 'end'})
            assert through.send({'type': 'observe', 'characters': []})[0]['code'] == 'episode_ended'
            if episode == 0:
                initial = through.send({'type': 'reset'})[0]
                assert initial['episode'] == 2 and initial['time'] == 0
        through.send({'type': 'close'})
        host.idle()
        messages = [json.loads(row['server_godot']) for row in direct.records if 'server_godot' in row]
        events = [event for message in messages for event in message.get('world', {}).get('events', [])]
        if case['phase'] == 2: check_phase_two_fixed(case['scenario'], messages, events)
        metrics = {'source': kind, 'seed': case['seed'], 'scenario': case['scenario'], 'matched': True, 'messages': through.messages, 'episodes': 2, **signal_coverage(messages)}
        (gateway_results / f'{kind}-{case["seed"]}.json').write_text(json.dumps(metrics))
        if backend:
            assert backend.process.wait(timeout=10) == 0
            assert 'ERROR:' not in backend.stderr_path.read_text()
    finally:
        if through: through.close()
        direct.close()
        if backend: backend.close()


@pytest.mark.parametrize('kind', ['close', 'end', 'observe'])
def test_godot_half_close_matches_direct_reply(godot, generated, hosts, kind):
    case = generated[1][0]
    direct, backend = Runner(godot, case, 'half-close-direct'), None
    try:
        backend = Runner(godot, case, 'half-close-godot')
        host = hosts(Source(port=backend.port))
        with socket.create_connection(('127.0.0.1', direct.port), timeout=10) as sock, host.client() as (via, incoming):
            with sock.makefile('rb') as stream:
                assert stream.readline() == incoming.readline()
                start = encode({'type': 'start', 'world_state': True}).encode()
                sock.sendall(start); via.sendall(start)
                assert stream.readline() == incoming.readline()
                message = {'type': kind, **({'characters': []} if kind == 'observe' else {})}
                raw = encode(message).encode()
                sock.sendall(raw); sock.shutdown(socket.SHUT_WR)
                via.sendall(raw); via.shutdown(socket.SHUT_WR)
                expected, actual = stream.read(), incoming.read()
                assert expected == actual and expected
                assert json.loads(actual)['type'] == ('observation' if kind == 'observe' else 'ended')
        assert direct.process.wait(timeout=10) == backend.process.wait(timeout=10) == 0
        assert 'ERROR:' not in direct.stderr_path.read_text() + backend.stderr_path.read_text()
        host.idle()
        assert not any(row['kind'] == 'io_error' for row in host.gateway.journal.snapshot()['records'])
    finally:
        direct.close()
        if backend: backend.close()


def test_godot_full_close_after_close_exits_without_connection_io(godot, generated, hosts):
    backend = Runner(godot, generated[1][0], 'full-close-godot')
    try:
        host = hosts(Source(port=backend.port))
        with host.client() as (sock, stream):
            assert json.loads(stream.readline())['type'] == 'hello'
            sock.sendall(encode({'type': 'start', 'world_state': False}).encode())
            assert json.loads(stream.readline())['type'] == 'request'
            sock.sendall(encode({'type': 'close'}).encode())
        assert backend.process.wait(timeout=10) == 0
        host.idle()
        records = host.gateway.journal.snapshot()['records']
        assert not any(row['kind'] == 'io_error' for row in records)
        assert records[-1]['kind'] == 'disconnected' and records[-1]['view']['level'] == 'info'
        assert 'ERROR:' not in backend.stderr_path.read_text()
    finally: backend.close()
