"""Through the panel in external mode: one external script drives Godot's run_sim.gd or `pysim connect`.

Every byte the external program receives equals the in-process Session, which test_parity proves equal to
both simulation processes over the internal link; so both paths and both processes agree byte for byte.
"""
from base64 import b64decode
import json
from pathlib import Path
import random
import select
import socket
import subprocess
import sys
import pytest
from conftest import ROOT, LOGIC_FIXED, PHASE_TWO_FIXED, PANEL_RANDOM_CASES, faction_coverage, signal_coverage, summarize_faction
from pysim import Session, load_scene
from pysim.gateway.hub import EXTERNAL_BUSY
from pysim.protocol import encode
from protocol_contract import Trace, panel_cases
from test_gateway import hosts
from test_logic import assert_trace
from test_parity import phase_two_choices, check_phase_two_fixed, wander_coverage, wander_seed

RANDOM_CASES = PANEL_RANDOM_CASES
FIXED_CASES = 9 + len(LOGIC_FIXED) + len(PHASE_TWO_FIXED)


class Attached:
    """A simulation process attached to the panel's simulation port."""
    def __init__(self, godot, case, kind, port, label='through-panel'):
        self.stderr_path = Path(case['project']) / f'{label}-{kind}.stderr'
        self.stderr = self.stderr_path.open('w')
        command = [godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tools/run_sim.gd', '--', case['project'], case['uid'], '--connect', str(port)] if kind == 'godot' \
            else [sys.executable, '-m', 'pysim', 'connect', case['export'], '--port', str(port)]
        self.process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=self.stderr)

    def ready(self):
        assert select.select([self.process.stdout], [], [], 20)[0], 'simulation did not report ready'
        return json.loads(self.process.stdout.readline())

    def close(self):
        try: self.process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.process.kill(); self.process.wait(timeout=3)
        self.process.stdout.close(); self.stderr.close()


class Through:
    """The external program; expectations come from an in-process Session fed the same lines."""
    def __init__(self, host, case, kind):
        self.session = Session(load_scene(case['export']))
        self.contract = Trace(self.session.hello()['scene'], 'panel-' + kind, case['seed'])
        self.sock = socket.create_connection(('127.0.0.1', host.gateway.port), timeout=10)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.stream = self.sock.makefile('rb')
        self.records = [json.loads(self.session.hello_line())]
        self.messages = 1
        self.inputs = []
        assert self.stream.readline() == self.session.hello_line().encode()
        self.contract.server(self.session.hello_line())

    def batch(self, lines, fragment=False):
        expected, raw = [], b''
        for line in lines:
            data = line if isinstance(line, bytes) else line.encode()
            raw += data
            was_closed = self.session.closed
            replies = self.session.receive_line(data)
            self.contract.client(data, replies, was_closed)
            expected.extend(replies)
            first = json.loads(replies[0]) if replies else {}
            self.inputs.append((data, first['code'] if first.get('type') == 'error' else None))
        expected.extend(encode(row) for row in self.session.advance())
        if fragment:
            split = raw.index('😀'.encode()) + 2
            self.sock.sendall(raw[:split])
            assert not select.select([self.sock], [], [], 0.03)[0]
            self.sock.sendall(raw[split:])
        else: self.sock.sendall(raw)
        result = []
        for line in expected:
            assert self.stream.readline() == line.encode()
            self.contract.server(line)
            self.messages += 1
            result.append(json.loads(line))
        self.records.extend(result)
        if self.session.closed: assert self.stream.read() == b''
        return result

    def send(self, value):
        return self.batch([encode(value)])

    def check_preflight(self, host):
        host.gateway.journal.flush()
        rows = [row for row in host.records() if row.get('origin') == 'external']
        assert len(rows) == len(self.inputs)
        notes = []
        for row, (raw, actual_error) in zip(rows, self.inputs):
            assert row['status'] == 'forwarded' and b64decode(row['raw_b64']) == raw
            note = row.get('preflight')
            if actual_error == 'not_waiting':
                assert note is None
            if note:
                # batch() also compared the real kernel's reply byte for byte.
                assert note['code'] == actual_error, (raw, note, actual_error)
            notes.append(note['code'] if note else None)
        return notes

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
        stats = summary[kind]
        stats['wander_sessions'] = sum(row['wander_actors'] > 0 for row in cases)
        stats['wander_moves'] = sum(row['wander_moves'] for row in cases)
        stats['seeded_controls'] = sorted({item for row in cases for item in row['seeded_controls']})
        stats['seed_errors'] = sum(row['seed_errors'] for row in cases)
        stats.update(summarize_faction(cases, panel_cases(generated[1], RANDOM_CASES) if stats['complete'] else None))
        if stats['complete']:
            assert stats['wander_sessions'] == sum(bool(wander_seed(case)) for case in panel_cases(generated[1], RANDOM_CASES))
            assert stats['wander_moves'] > 0 and stats['seeded_controls'] == ['reset', 'start']
            assert stats['seed_errors'] == 2 * stats['wander_sessions']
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
def test_both_simulation_processes_through_the_panel(godot, generated, hosts, gateway_results, kind, index):
    cases = [case for case in panel_cases(generated[1], RANDOM_CASES) if case['phase'] != 4]
    case, through = cases[index], None
    seeded = wander_seed(case)
    host = hosts('external')
    simulation = Attached(godot, case, kind, host.gateway.sim_port)
    try:
        assert simulation.ready() == {'type': 'ready', 'host': '127.0.0.1', 'port': host.gateway.sim_port, 'scene': case['uid']}
        through = Through(host, case, kind)
        # The panel serves one external program and one simulation, whichever process it is.
        with socket.create_connection(('127.0.0.1', host.gateway.port), timeout=5) as second, second.makefile('rb') as stream:
            assert stream.readline() == EXTERNAL_BUSY and stream.read() == b''
            through.contract.server(EXTERNAL_BUSY)
        if index == 0:
            extra = Attached(godot, case, kind, host.gateway.sim_port, 'second-simulation')
            assert extra.process.wait(timeout=20) != 0 and extra.process.stdout.read() == b''
            extra.close()
            assert '面板已有仿真接入' in extra.stderr_path.read_text()
            assert through.batch(['{"type":"未知😀"}\r\n'], fragment=True)[0]['code'] == 'unknown_type'
        assert len(through.batch([b'\xff\n', b'{bad\r\n', b'{"type":"end"}\n'])) == 3
        if index == 0:
            assert through.batch([b'[]\n'])[0]['code'] == 'invalid_message'
            assert through.send({'type': 'actions', 'actions': {}})[0]['code'] == 'not_started'
            assert through.send({'type': 'observe', 'characters': []})[0]['code'] == 'not_started'
            assert through.batch([b'{"type":"observe","characters":[]}\x00\xff\n'])[0]['code'] == 'malformed_json'
            start = b'\xef\xbb\xbf{"type":"start","world_state":true}\n'
            unknown = b'{"type":"actions","actions":{"unknown":"wait"}}\n'
            initial, in_flight = through.batch([start, unknown])
            assert in_flight['code'] == 'unknown_character'
            assert through.batch([b'{"type":"observe","characters":[]}\x00unused\n'])[0]['type'] == 'observation'
            assert through.batch([unknown])[0]['code'] == 'unknown_character'
            assert through.send({'type': 'actions', 'actions': {}})[0]['code'] == 'missing_actions'
            choices = {agent['character']: 'absent' for agent in initial['agents']}
            assert through.send({'type': 'actions', 'actions': choices})[0]['code'] == 'invalid_action'
        else:
            if seeded:
                assert through.send({'type': 'start', 'world_state': True, 'seed': 'invalid'})[0]['field'] == 'seed'
            initial = through.send({'type': 'start', 'world_state': True, **seeded})[0]
        rng = random.Random(case['seed'])
        for episode in range(2):
            request, trace = initial, [initial]
            limit = len(case['trace']) if case['phase'] == 3 else (50 if episode == 0 else 20)
            for step in range(limit):
                if request['type'] == 'ended': break
                if case['phase'] == 2 and step % 5 == 0:
                    alive = [id for id in through.session.kernel.actors if through.session.kernel.exists(id)]
                    assert through.send({'type': 'observe', 'characters': alive})[0]['type'] == 'observation'
                    dead = [id for id in through.session.kernel.actors if not through.session.kernel.exists(id)]
                    if dead: assert through.send({'type': 'observe', 'characters': dead[:1]})[0]['code'] == 'eliminated'
                choices = choices_for(case, request, rng, step)
                if step == 2:
                    batch = [encode({'type': 'actions', 'actions': choices}), encode({'type': 'observe', 'characters': []})]
                    if index == 0:
                        batch.insert(1, encode({'type': 'actions', 'actions': {}}))
                    reply = through.batch(batch)
                    assert [row['code'] for row in reply[:-1]] == ['not_waiting'] * (len(batch) - 1)
                    request = reply[-1]
                else: request = through.send({'type': 'actions', 'actions': choices})[0]
                trace.append(request)
            if case['phase'] == 3: assert_trace(case['scenario'], trace)
            if request['type'] != 'ended': through.send({'type': 'end'})
            assert through.send({'type': 'observe', 'characters': []})[0]['code'] == 'episode_ended'
            if episode == 0:
                if index == 0:
                    initial, in_flight = through.batch([encode({'type': 'reset'}), unknown])
                    assert in_flight['code'] == 'unknown_character'
                    reset_actions = len(through.inputs) - 1
                else:
                    if seeded:
                        assert through.send({'type': 'reset', 'seed': 2147483648})[0]['field'] == 'seed'
                    initial = through.send({'type': 'reset', **seeded})[0]
                assert initial['episode'] == 2 and initial['time'] == 0
        if index == 0:
            through.batch([b'{"type":"close"}\n', b'{ignored after close\n'])
        else:
            through.send({'type': 'close'})
        assert simulation.process.wait(timeout=10) == 0
        host.wait(lambda status: status['sim'] is None and status['external'] is None)
        notes = through.check_preflight(host)
        if index == 0:
            assert notes[:15] == [
                'unknown_type', 'malformed_json', 'malformed_json', None, 'invalid_message',
                'not_started', 'not_started', 'malformed_json', None, None, None,
                'unknown_character', 'missing_actions', 'invalid_action', None,
            ]
            assert notes[reset_actions] is None
            assert notes[-2:] == [None, None]
            assert notes.count('episode_ended') == 1  # First ended link was still ambiguous.
        if seeded:
            records = [row for row in host.records() if row.get('origin') == 'external']
            shown = {row['view']['type'] for row in records
                     if row['status'] == 'forwarded' and f"seed={seeded['seed']}" in row['view']['summary']}
            assert shown == {'start', 'reset'}
        messages = through.records
        events = [event for message in messages for event in message.get('world', {}).get('events', [])]
        if case['phase'] == 2: check_phase_two_fixed(case['scenario'], messages, events)
        metrics = {'source': kind, 'seed': case['seed'], 'scenario': case['scenario'], 'matched': True, 'messages': through.messages, 'episodes': 2, **signal_coverage(messages)}
        metrics.update(wander_coverage(messages[0]['scene'], messages, [raw for raw, _ in through.inputs]))
        metrics.update(faction_coverage(messages[0]['scene'], messages))
        (gateway_results / f'{kind}-{case["seed"]}.json').write_text(json.dumps(metrics))
        assert 'ERROR:' not in simulation.stderr_path.read_text() and 'Traceback' not in simulation.stderr_path.read_text()
    finally:
        if through: through.close()
        simulation.close()


@pytest.mark.parametrize('kind', ['godot', 'python'])
def test_example_client_runs_through_the_panel(godot, generated, hosts, kind):
    """The repository client only changes its port: two episodes, reset and close through the panel."""
    case = next(case for case in generated[1] if case['scenario'] == 'random')
    host = hosts('external')
    simulation = Attached(godot, case, kind, host.gateway.sim_port, 'example')
    try:
        simulation.ready()
        result = subprocess.run([sys.executable, str(ROOT / 'tools/sim_client_example.py'), '--port', str(host.gateway.port), '--steps', '5', '--seed', '0'], capture_output=True, text=True, timeout=60)
        assert result.returncode == 0, result.stdout + result.stderr
        assert 'connected:' in result.stdout and 'episode 1:' in result.stdout and 'episode 2:' in result.stdout and 'closed' in result.stdout
        assert simulation.process.wait(timeout=10) == 0
    finally:
        simulation.close()
