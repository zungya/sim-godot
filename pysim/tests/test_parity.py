"""Internal-link byte parity: Godot's run_sim.gd and `pysim connect` against the in-process Session."""
from collections import deque
from copy import deepcopy
from pathlib import Path
import json
import os
import random
import select
import shutil
import socket
import struct
import subprocess
import sys
import time
import pytest
from conftest import faction_coverage, signal_coverage, ROOT, PARITY_COUNT, PHASE_TWO_FIXED
from pysim import EXPORT_VERSION, PROTOCOL_VERSION, UNITS_PER_TICK, Session, load_scene
from pysim.json_text import dumps, loads
from pysim.protocol import encode
from protocol_contract import Trace


ACCEPTED = b'{"type":"link","status":"accepted"}\n'


class Peer:
    """The test plays the panel: Godot's run_sim.gd and `pysim connect` both attach over the internal link,
    and every line from both processes must equal the in-process Session byte for byte."""
    def __init__(self, godot, case):
        self.case, self.records = case, []
        self.session = Session(load_scene(case['export']))
        self.contract = Trace(self.session.hello()['scene'], 'internal', case['seed'])
        self.listeners, self.links, self.processes, self.errors = {}, {}, {}, {}
        self.stderr_path = Path(case['project']) / 'runner.stderr'
        try:
            for name in ('godot', 'python'):
                listener = socket.socket()
                listener.bind(('127.0.0.1', 0))
                listener.listen()
                listener.settimeout(20)
                self.listeners[name] = listener
                port = str(listener.getsockname()[1])
                path = self.stderr_path if name == 'godot' else Path(case['project']) / 'pysim-connect.stderr'
                self.errors[name] = (path, path.open('w'))
                command = [godot, '--headless', '--no-header', '--path', str(ROOT), '-s', 'res://tools/run_sim.gd', '--', case['project'], case['uid'], '--connect', port] if name == 'godot' \
                    else [sys.executable, '-m', 'pysim', 'connect', case['export'], '--port', port]
                self.processes[name] = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=self.errors[name][1])
            for name, listener in self.listeners.items():
                sock, _ = listener.accept()
                sock.settimeout(10)
                sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                self.links[name] = (sock, sock.makefile('rb'))
                # The simulation speaks first; it handles nothing before the link result.
                assert self.links[name][1].readline() == self.session.hello_line().encode(), name
                sock.sendall(ACCEPTED)
                process = self.processes[name]
                assert select.select([process.stdout], [], [], 15)[0], f'{name} did not report ready'
                ready = json.loads(process.stdout.readline())
                assert ready == {'type': 'ready', 'host': '127.0.0.1', 'port': int(listener.getsockname()[1]), 'scene': case['uid']}, (name, ready)
            self.contract.server(self.session.hello_line())
            self.records.append({'server_godot': self.session.hello_line(), 'server_pysim': self.session.hello_line()})
        except BaseException:
            self.close()
            raise

    def compare(self, expected):
        lines = {name: stream.readline() for name, (_, stream) in self.links.items()}
        actual = lines['godot']
        self.records.append({'server_godot': actual.decode('utf-8', errors='replace'), 'server_pysim': expected})
        for name, line in lines.items():
            if line == expected.encode('utf-8'): continue
            folder = ROOT / '.godot/pysim-parity/failures' / f"case-{self.case['seed']}"
            folder.mkdir(parents=True, exist_ok=True)
            (folder / 'records.json').write_text(json.dumps(self.records, ensure_ascii=False, indent=2))
            shutil.copytree(self.case['project'], folder / 'project', dirs_exist_ok=True)
            text = line.decode('utf-8', errors='replace')
            first = next((i for i, (a, b) in enumerate(zip(line, expected.encode())) if a != b), min(len(line), len(expected.encode())))
            (folder / 'first-difference.txt').write_text(f'{name} byte {first}\n{name}: {text}\nsession: {expected}')
            pytest.fail(f"case {self.case['seed']} {self.case['scenario']} {name} differs at byte {first}; records: {folder}\n{name}: {text[:500]}\nsession: {expected[:500]}")
        self.contract.server(expected)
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
            was_closed = self.session.closed
            replies = self.session.receive_line(data)
            self.contract.client(data, replies, was_closed)
            expected.extend(replies)
        expected.extend(encode(row) for row in self.session.advance())
        # One write per simulation keeps each one's receive-then-advance turn identical.
        for sock, _ in self.links.values(): sock.sendall(raw)
        result = [self.compare(line) for line in expected]
        if self.session.closed:
            for name, (_, stream) in self.links.items():
                assert stream.readline() == b'', name
                assert self.processes[name].wait(timeout=10) == 0, name
        return result

    def close(self):
        for sock, stream in self.links.values():
            stream.close(); sock.close()
        for listener in self.listeners.values(): listener.close()
        for process in self.processes.values():
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=3)
            if process.stdout: process.stdout.close()
        for _, handle in self.errors.values(): handle.close()

    def stderr_text(self):
        return ''.join(path.read_text() for path, _ in self.errors.values())


def _choices(request, rng, forced=None):
    result = {}
    for agent in request['agents']:
        enabled = [row['name'] for row in agent['observation']['actions'] if row['enabled']]
        preferred = [name for name in enabled if name in ('pick', 'destroy', 'jump')]
        result[agent['character']] = rng.choice(preferred if preferred and rng.random() < 0.65 else enabled)
    if forced:
        result.update({id: action for id, action in forced.items() if id in result})
    return result


@pytest.mark.parametrize('scenario', PHASE_TWO_FIXED)
def test_phase_two_fixed(godot, generated, scenario, logic_coverage):
    case = next(c for c in generated[1] if c['scenario'] == scenario)
    _phase_two_parity(godot, generated[0], case, logic_coverage)


@pytest.mark.parametrize('index', range(PARITY_COUNT + 9))
def test_cli_parity(godot, generated, index, logic_coverage):
    folder, cases = generated
    case = cases[index]
    if case['phase'] == 2:
        _phase_two_parity(godot, folder, case, logic_coverage)
        return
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
        metrics['logic_causes'] = sorted({row['cause'] for row in events if row['kind'] == 'rule'})
        metrics.update(logic_coverage())
        metrics.update(signal_coverage(messages))
        (summary / f"case-{case['seed']}.json").write_text(json.dumps(metrics))
        assert 'SCRIPT ERROR' not in peer.stderr_text() and 'ERROR:' not in peer.stderr_text() and 'Traceback' not in peer.stderr_text()
    finally:
        peer.close()


def phase_two_choices(request, rng, scenario):
    time = request['time']
    fixed = {
        'mutual_fps': {'character': 'attack', 'character_2': 'attack'},
        'capture_many': {'character': 'right'},
        'runner_into_catcher': {'character': 'right'},
        'jump_capture': {'character': 'jump'},
        'capture_priority': {'character': 'right', 'character_2': 'up'},
        'capture_blocked': {'character': 'right'},
        'equal_target': {'character': 'attack'},
        'first_fatal': {'character': 'attack', 'character_2': 'attack', 'character_3': 'attack'},
        'attack_missing': {'character': 'attack', 'character_3': 'attack'},
    }
    choices = {}
    for agent in request['agents']:
        id, own = agent['character'], agent['observation']['self']
        enabled = [a['name'] for a in agent['observation']['actions'] if a['enabled']]
        action = 'wait'
        if scenario == 'random':
            preferred = [name for name in enabled if name in ('pick', 'destroy', 'jump', 'attack')]
            action = rng.choice(preferred if preferred and rng.random() < 0.6 else enabled)
        elif time == 0 and scenario in fixed:
            action = fixed[scenario].get(id, 'wait')
        elif scenario == 'runner_into_catchers':
            action = 'right' if id == 'character' and time == 0 else 'wait'
        elif scenario == 'fps_detection_order':
            action = 'pick' if time == 0 else 'attack'
        elif scenario in ('drop_pick', 'drop_destroy'):
            action = {0: {'character': 'pick'}, 60: {'character_2': 'left'}, 120: {'character_2': 'pick'} if scenario == 'drop_pick' else {'character_3': 'destroy'}}.get(time, {}).get(id, 'wait')
        elif scenario == 'locked_hidden':
            action = 'attack' if id == 'character' and time == 0 else 'left' if id == 'character_2' and time < 24 else 'wait'
        elif scenario == 'behavior_memory' and id == 'character':
            action = 'down' if own['position'][1] < 7 else 'right' if own['position'][0] < 7 else 'wait'
        assert action in enabled, (scenario, time, id, action, enabled)
        choices[id] = action
    return choices


def wander_seed(case):
    if case['phase'] == 2 and case['scenario'] == 'random' and case['seed'] % 4 == 1:
        return {'seed': 2147483647 if case['seed'] % 8 == 5 else case['seed']}
    return {}


def wander_coverage(scene, messages, inputs):
    from pysim.protocol import client_message_error, decode_client_line

    actors = {node['id'] for node in scene['nodes'] if node['type'] == 'character'
              and node['properties'].get('wander_area')}
    seeded = set()
    if actors:
        for raw in inputs:
            value, issue = decode_client_line(raw)
            if not issue and not client_message_error(value) and 'seed' in value:
                seeded.add(value['type'])
    return {
        'wander_actors': len(actors),
        'wander_moves': sum(event['kind'] == 'action' and event['actor'] in actors
                            and event['action'] in ('up', 'down', 'left', 'right') and event['success']
                            for row in messages for event in row.get('world', {}).get('events', [])),
        'seeded_controls': sorted(seeded),
        'seed_errors': sum(row.get('field') == 'seed' for row in messages),
    }


def _phase_two_parity(godot, folder, case, logic_coverage):
    peer = Peer(godot, case)
    rng = random.Random(case['seed'])
    try:
        for line in ('{bad\n', '{"type":"unknown"}\n', '{"type":"start"}\n'):
            assert peer.batch([line])[0]['type'] == 'error'
        assert peer.send({'type': 'end'})[0]['code'] == 'not_started'
        seeded = wander_seed(case)
        if seeded:
            assert peer.send({'type': 'start', 'world_state': True, 'seed': False})[0]['field'] == 'seed'
        initial = peer.send({'type': 'start', 'world_state': case['seed'] % 2 == 0, **seeded})[0]
        request = initial
        assert peer.send({'type': 'actions', 'actions': {}})[0]['code'] == 'missing_actions'
        assert peer.send({'type': 'actions', 'actions': {'unknown': 'wait'}})[0]['code'] == 'unknown_character'
        invalid = {a['character']: 'wait' for a in request['agents']}
        invalid[request['agents'][0]['character']] = 'unknown_action'
        assert peer.send({'type': 'actions', 'actions': invalid})[0]['code'] == 'invalid_action'
        for episode in range(2):
            for step in range(50 if episode == 0 else 20):
                alive = [id for id in peer.session.kernel.actors if peer.session.kernel.exists(id)]
                if step % 5 == 0:
                    assert peer.send({'type': 'observe', 'characters': alive})[0]['type'] == 'observation'
                    dead = [id for id in peer.session.kernel.actors if not peer.session.kernel.exists(id)]
                    if dead:
                        assert peer.send({'type': 'observe', 'characters': dead[:1]})[0]['code'] == 'eliminated'
                choices = phase_two_choices(request, rng, case['scenario'])
                if step == 5:
                    reply = peer.batch([encode({'type': 'actions', 'actions': choices}), encode({'type': 'observe', 'characters': []})])
                    assert reply[0]['code'] == 'not_waiting'
                    request = reply[1]
                else:
                    request = peer.send({'type': 'actions', 'actions': choices})[0]
                if request['type'] == 'ended':
                    assert request['reason'] == 'eliminated' and any(row['kind'] == 'eliminated' for row in request['world']['events'])
                    break
                assert request['agents']
            if request['type'] != 'ended':
                assert peer.send({'type': 'end'})[0]['reason'] == 'client'
            assert peer.send({'type': 'observe', 'characters': []})[0]['code'] == 'episode_ended'
            if episode == 0:
                if seeded:
                    assert peer.send({'type': 'reset', 'seed': -1})[0]['field'] == 'seed'
                request = peer.send({'type': 'reset', **seeded})[0]
                assert {**request, 'episode': 1} == initial
        peer.send({'type': 'close'})
        messages = [json.loads(row['server_godot']) for row in peer.records if 'server_godot' in row]
        events = [event for message in messages if 'world' in message for event in message['world']['events']]
        check_phase_two_fixed(case['scenario'], messages, events)
        scene = peer.session.hello()['scene']
        actors = [n['properties'] for n in scene['nodes'] if n['type'] == 'character']
        trees = {n['id']: n['properties']['root'] for n in scene['nodes'] if n['type'] == 'behaviorTree'}
        templates = json.loads((folder / 'templates.json').read_text())
        automatic = {n['id'] for n in scene['nodes'] if n['type'] == 'character' and n['properties']['controller'] == 'behaviorTree'}
        used_trees = [trees[p['behavior']] for p in actors if p['controller'] == 'behaviorTree']
        metrics = {'seed': case['seed'], 'scenario': case['scenario'], 'messages': len(messages), 'episodes': peer.session.episode, 'matched': True,
                   'errors': sorted({m['code'] for m in messages if m['type'] == 'error'}),
                   'event_kinds': sorted({e['kind'] for e in events}), 'actions': sorted({e['action'] for e in events if e['kind'] == 'action'}),
                   'action_failures': sorted({e['reason'] for e in events if e['kind'] == 'action' and not e['success']}),
                   'levels': sorted({p['observation_level'] for p in actors}), 'quotas': sorted({p['quota'] for p in actors}),
                   'controllers': sorted({p['controller'] for p in actors}), 'fractional_time': any(m.get('time', 0) % 60 for m in messages),
                   'rule': scene['rule']['type'], 'behavior_actors': sum(p['controller'] == 'behaviorTree' for p in actors),
                   'behavior_levels': sorted({p['observation_level'] for p in actors if p['controller'] == 'behaviorTree'}),
                   'route_modes': sorted({p['route_mode'] for p in actors if p['controller'] == 'behaviorTree'}),
                   'templates': sorted(label for label, root in templates.items() if root in used_trees),
                   'tree_kinds': sorted({kind for root in used_trees for kind in _tree_kinds(root)}),
                   'behavior_attacks': sum(e['kind'] == 'action' and e['actor'] in automatic and e['action'] == 'attack' for e in events),
                   'geometry': {kind: sum(n['type'] == kind for n in scene['nodes']) for kind in ('character', 'camera', 'object', 'terrain', 'jump')},
                   'actor_positions': [p['position'] for p in actors]}
        result = ROOT / '.godot/pysim-parity/results' / folder.name
        result.mkdir(parents=True, exist_ok=True)
        metrics['logic_causes'] = sorted({e['cause'] for e in events if e['kind'] == 'rule'})
        metrics.update(wander_coverage(scene, messages, [row['client'] for row in peer.records if 'client' in row]))
        metrics.update(faction_coverage(scene, messages))
        metrics.update(logic_coverage())
        metrics.update(signal_coverage(messages))
        (result / f"case-{case['seed']}.json").write_text(json.dumps(metrics))
        assert 'SCRIPT ERROR' not in peer.stderr_text() and 'ERROR:' not in peer.stderr_text() and 'Traceback' not in peer.stderr_text()
    finally:
        peer.close()


def _tree_kinds(root):
    yield root['type']
    for child in root.get('children', []):
        yield from _tree_kinds(child)


def check_phase_two_fixed(scenario, messages, events):
    first = [e for e in events if e['time'] <= 60]
    eliminated = [e for e in first if e['kind'] == 'eliminated']
    if scenario == 'runner_into_catchers':
        catchers = [n['properties'] for n in messages[0]['scene']['nodes'] if n['type'] == 'character' and n['properties']['faction'] == 'red']
        assert catchers[0]['position'] == catchers[1]['position'] == [2, 1]
        assert not any(p['independent_occupy'] for p in catchers)
        assert catchers[0]['action_priority'] > catchers[1]['action_priority']
        terminal = [m for m in messages if m['type'] == 'ended']
        assert len(terminal) == 2
        for message in terminal:
            caught = [e for e in message['world']['events'] if e['kind'] == 'eliminated']
            assert [(e['actor'], e['by'], e['cause']) for e in caught] == [('character', 'character_2', 'capture')]
    elif scenario == 'fps_detection_order':
        terminal = [m for m in messages if m['type'] == 'ended']
        assert len(terminal) == 2
        for message in terminal:
            assert message['time'] == 120
            final = message['world']['events']
            assert [e['kind'] for e in final] == ['action', 'action', 'eliminated', 'drop', 'eliminated', 'drop', 'exit', 'rule', 'signal']
            assert [e['actor'] for e in final if e['kind'] == 'eliminated'] == ['character', 'character_2']
            assert [(e['actor'], e['source']) for e in final if e['kind'] == 'drop'] == [('character', 'object'), ('character_2', 'object_2')]
            assert all(e['actor'] == 'character' for e in final[6:])
            assert final[6]['source'] == 'detection' and final[-1]['fields'][0]['value'] == '统一退出😀'
    elif scenario == 'mutual_fps':
        assert [m['time'] for m in messages if m['type'] == 'ended'] == [60, 60]
        assert [e['actor'] for e in eliminated[:2]] == ['character', 'character_2']
    elif scenario == 'capture_many':
        assert [e['actor'] for e in eliminated[:2]] == ['character_2', 'character_3']
        assert not any(e['kind'] == 'action' and e['actor'] in ('character_2', 'character_3') for e in first)
    elif scenario == 'runner_into_catcher':
        ended = next(m for m in messages if m['type'] == 'ended')
        assert ended['time'] == 60 and ended['reason'] == 'eliminated'
        assert [e['kind'] for e in ended['world']['events']] == ['action', 'eliminated', 'action']
    elif scenario in ('drop_pick', 'drop_destroy'):
        assert any(e['kind'] == 'drop' and e['source'] == 'object' for e in events)
        assert sum(e['kind'] == 'signal' and e['fields'][0]['value'] == '重拾触发😀' for e in events) >= 4
        assert any(e['kind'] == 'exit' and e['actor'] == 'character' for e in events)
    elif scenario == 'auto_fraction':
        assert [m['time'] for m in messages if m['type'] == 'ended'] == [12, 12]
        assert not any(e['kind'] == 'action' and e['actor'] == 'character' for e in events)
    elif scenario == 'locked_hidden':
        views = [a['observation'] for m in messages if m['type'] == 'observation' for a in m['agents'] if a['character'] == 'character' and 24 <= a['observation']['time'] < 120]
        assert any(not any(e['id'] == 'character_2' for e in v['seen']['characters']) and any(e['id'] == 'character_2' for e in v['global']['characters']) for v in views)
        assert any(e['kind'] == 'action' and e['action'] == 'attack' and e['actor'] == 'character' and e['time'] == 120 and e['success'] for e in events)
    elif scenario == 'attack_missing':
        assert any(e['kind'] == 'action' and e['action'] == 'attack' and e.get('reason') == 'target_missing' and e['time'] == 120 for e in events)
    elif scenario == 'jump_capture':
        assert any(e['kind'] == 'eliminated' and e['actor'] == 'character_2' and e['time'] == 20 for e in events)
        assert any(e.get('reason') == 'destination_blocked' for e in events)
    elif scenario == 'equal_target':
        assert all(e['target'] == 'character_2' for e in events if e['kind'] == 'action' and e['action'] == 'attack')
    elif scenario == 'first_fatal':
        assert all(e['by'] == 'character_3' for e in eliminated if e['actor'] == 'character')
    elif scenario == 'capture_priority':
        assert not eliminated
        assert [e['actor'] for e in first if e['kind'] == 'action'][:2] == ['character_2', 'character']
    elif scenario == 'capture_blocked':
        assert eliminated and any(e.get('reason') == 'blocked' for e in first)
    elif scenario == 'behavior_patrol':
        assert {'up', 'down', 'left', 'right', 'wait'} <= {e['action'] for e in events if e['kind'] == 'action' and e['actor'] == 'character_2'}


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


def test_rl_example_matches_godot_export(generated):
    committed = ROOT / 'pysim/examples/fps.simscene.json'
    assert committed.read_bytes() == (generated[0] / 'rl-example.simscene.json').read_bytes()
    scene = load_scene(committed)
    exported = scene.export()
    assert exported['rule']['type'] == 'fps'
    assert any(n['type'] == 'character' and n['properties']['controller'] == 'behaviorTree' for n in exported['nodes'])
    assert Session(scene).start()[0]['agents'][0]['character'] == 'character'


KEY_DOOR_EXAMPLE = ROOT / 'pysim/examples/key_door.simscene.json'
KEY_DOOR_ACTIONS = ['right', *['up'] * 5, 'pick', *['down'] * 3, *['right'] * 8, *['up'] * 3]


@pytest.fixture(scope='module')
def key_door_project(godot, generated):
    folder = generated[0] / 'key-door-cli'
    result = subprocess.run([godot, '--headless', '--no-header', '--path', str(ROOT),
                             '-s', 'res://tests/pysim_parity/key_door_example.gd', '--', str(folder)],
                            capture_output=True, text=True, timeout=30)
    assert result.returncode == 0, result.stdout + result.stderr
    assert 'SCRIPT ERROR' not in result.stderr and 'ERROR:' not in result.stderr, result.stderr
    manifest = json.loads(result.stdout)
    assert manifest == {'project': str(folder), 'uid': 'ca800000-0000-4000-8000-000000000002',
                        'export': str(folder / 'key_door.simscene.json')}
    return {**manifest, 'seed': 30000, 'scenario': 'key_door'}


def test_key_door_example_matches_godot_export(generated, key_door_project):
    committed = KEY_DOOR_EXAMPLE.read_bytes()
    assert committed == (generated[0] / 'key-door-example/scene.simscene.json').read_bytes()
    assert committed == Path(key_door_project['export']).read_bytes()
    scene = load_scene(KEY_DOOR_EXAMPLE)
    exported = scene.export()
    assert (exported['uid'], exported['name'], exported['grid'], exported['rule']) == (
        'ca800000-0000-4000-8000-000000000002', '钥匙开门',
        {'columns': 12, 'rows': 8, 'cell_m': 1.0}, {'type': 'none'})
    nodes = {node['id']: node for node in exported['nodes']}
    assert {id: node['type'] for id, node in nodes.items()} == {
        'terrain': 'terrain', 'terrain_2': 'terrain', 'terrain_3': 'terrain', 'character': 'character',
        'object': 'object', 'area': 'area', 'signalFormatOut': 'signalFormatOut', 'rule_1': 'rule', 'rule_2': 'rule'}
    for id, name, kind, cells, layer in [
        ('terrain', '地面', 'ground_preset', [[x, y] for y in range(8) for x in range(12)], 1),
        ('terrain_2', '隔墙', 'wall_preset', [[6, y] for y in range(8) if y != 4], 2),
        ('terrain_3', '门', 'entrance_preset', [[6, 4]], 2),
    ]:
        properties = nodes[id]['properties']
        assert (properties['name'], properties['kind'], properties['cells'], properties['collision_layer']) == (name, kind, cells, layer)
        assert properties['independent_occupy'] and not properties['can_be_destroyed']
    actor = nodes['character']['properties']
    expected = {'name': '队员', 'position': [1, 6], 'faction': 'red', 'facing': 'up', 'collision_layer': 2,
                'independent_occupy': True, 'controller': 'formatInput', 'quota': 1, 'observation_level': 'map',
                'vision_range': 5, 'vision_angle': 90, 'awareness_range': 1,
                'actions': [{'name': name, 'quota': 1} for name in ('up', 'down', 'left', 'right', 'wait', 'pick')]}
    assert {key: actor[key] for key in expected} == expected
    key = nodes['object']['properties']
    assert (key['name'], key['position'], key['can_be_picked'], key['can_be_destroyed']) == ('钥匙', [2, 1], True, False)
    assert nodes['area']['properties'] == {'name': '目标点', 'cells': [[10, 1]], 'collision_mask': 0}
    assert nodes['signalFormatOut']['properties'] == {'name': '到达目标', 'fields': [{'key': '目标', 'value': '目标点'}]}
    assert nodes['rule_1']['properties'] == {
        'name': '拾取钥匙开门', 'max_runs': 1, 'when': [{'type': 'picked_up', 'object': 'object'}],
        'conditions': [], 'actions': [{'type': 'open', 'terrain': 'terrain_3'}]}
    assert nodes['rule_2']['properties'] == {
        'name': '到达目标点', 'max_runs': 0, 'when': [{'type': 'area_enter', 'area': 'area'}], 'conditions': [],
        'actions': [{'type': 'signal', 'target': 'signalFormatOut',
                     'payload': {'fields': [{'key': '目标', 'value': '目标点'}]}}]}


def test_key_door_closed_door_blocks_movement():
    session = Session(load_scene(KEY_DOOR_EXAMPLE))
    request = session.start(world_state=True)[0]
    for action in ['right'] * 4 + ['up'] * 2:
        request = session.actions({'character': action})[0]
        assert request['agents'][0]['observation']['self']['last_action']['success']
    assert request['agents'][0]['observation']['self']['position'] == [5, 4]
    request = session.actions({'character': 'right'})[0]
    own = request['agents'][0]['observation']['self']
    assert own['position'] == [5, 4] and own['carried'] == []
    assert own['last_action'] == {'action': 'right', 'success': False, 'reason': 'blocked', 'by': 'terrain_3'}
    assert request['world']['state']['terrain']['open'] == []


def test_key_door_optimal_actions_match_both_simulation_processes(godot, key_door_project):
    peer = Peer(godot, key_door_project)
    try:
        request = peer.send({'type': 'start', 'world_state': True})[0]
        assert request['time'] == 0 and request['world']['events'] == []
        for step, action in enumerate(KEY_DOOR_ACTIONS, 1):
            request = peer.send({'type': 'actions', 'actions': {'character': action}})[0]
            assert request['type'] == 'request' and request['time'] == step * 60
            assert request['agents'][0]['observation']['self']['last_action']['success']
            events = request['world']['events']
            if action == 'pick':
                assert events == [
                    {'time': 420, 'kind': 'action', 'actor': 'character', 'action': 'pick', 'success': True, 'target': 'object'},
                    {'time': 420, 'kind': 'rule', 'actor': 'character', 'source': 'rule_1', 'cause': 'picked_up'},
                    {'time': 420, 'kind': 'open', 'actor': 'character', 'source': 'terrain_3', 'rule': 'rule_1'}]
                assert request['agents'][0]['observation']['self']['carried'] == ['object']
                assert request['world']['state']['terrain']['open'] == [{'terrain': 'terrain_3', 'cell': [6, 4]}]
            signals = [event for event in events if event['kind'] == 'signal']
            assert signals == ([{'time': 1260, 'kind': 'signal', 'actor': 'character', 'source': 'signalFormatOut',
                                 'rule': 'rule_2', 'name': '到达目标', 'fields': [{'key': '目标', 'value': '目标点'}]}]
                               if step == 21 else [])
        assert request['agents'][0]['observation']['self']['position'] == [10, 1]
        # The goal is a signal. The external caller ends the episode after seeing it.
        assert peer.send({'type': 'end'}) == [{'type': 'ended', 'episode': 1, 'time': 1260, 'reason': 'client'}]
        peer.send({'type': 'close'})
        assert 'ERROR:' not in peer.stderr_text() and 'Traceback' not in peer.stderr_text()
    finally:
        peer.close()


@pytest.mark.parametrize('other_signal', [False, True])
def test_key_door_has_no_shorter_solution(monkeypatch, other_signal):
    if other_signal:
        original = Session.actions

        def actions(session, choices):
            replies = original(session, choices)
            replies[0]['world']['events'].append({'kind': 'signal', 'source': 'other-channel'})
            return replies

        monkeypatch.setattr(Session, 'actions', actions)

    def state(request):
        own = request['agents'][0]['observation']['self']
        opened = request['world']['state']['terrain']['open']
        return (tuple(own['position']), own['facing'], tuple(own['carried']),
                tuple((row['terrain'], tuple(row['cell'])) for row in opened))

    session = Session(load_scene(KEY_DOOR_EXAMPLE))
    initial = session.start(world_state=True)[0]
    frontier = deque([(session, initial, 0)])
    visited = {state(initial)}
    # With one actor, unit action costs and these two untimed rules, position,
    # facing, inventory and open doors determine all future action outcomes.
    while frontier:
        previous, request, depth = frontier.popleft()
        for action in request['agents'][0]['observation']['actions']:
            if not action['enabled']:
                continue
            candidate = deepcopy(previous)
            following = candidate.actions({'character': action['name']})[0]
            if any(event['kind'] == 'signal' and event['source'] == 'signalFormatOut'
                   for event in following['world']['events']):
                assert depth + 1 == 21
                return
            key = state(following)
            if key not in visited:
                visited.add(key)
                frontier.append((candidate, following, depth + 1))
    pytest.fail('钥匙开门场景无法到达目标')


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
