"""Panel hub: routing rules, controls, manual input, record v2, pysim launcher and CLI; the kernel decides."""
import asyncio
from base64 import b64decode
from contextlib import contextmanager
import json
from pathlib import Path
import select
import signal
import socket
import subprocess
import sys
import threading
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen
import pytest
from pysim import Session, load_scene
from pysim.gateway import Gateway, Hub, HubError
from pysim.gateway.hub import ABSORBED, EXTERNAL_BUSY, FORWARDED, LINK_ACCEPTED, LINK_BUSY, UNFORWARDED, valid_start
from pysim.gateway.recording import Journal, json_line, parse_message, replay, error_summary
from pysim.protocol import encode, error
from conftest import ROOT
from test_scene import example


def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


def readable(sock, timeout=0.15):
    return bool(select.select([sock], [], [], timeout)[0])


class Host:
    def __init__(self, mode='manual', record=None, memory_limit=2000, *, config=None, language=None):
        self.loop = asyncio.new_event_loop()
        self.thread = threading.Thread(target=self.loop.run_forever, daemon=True)
        self.thread.start()
        self.gateway = Gateway(mode, record, memory_limit, config=config, language=language)
        try:
            self.call(self.gateway.start(0, 0, 0))
            self.initial_port = self.gateway.port
        except BaseException:
            self.loop.call_soon_threadsafe(self.loop.stop)
            self.thread.join()
            self.loop.close()
            raise

    def call(self, coroutine):
        return asyncio.run_coroutine_threadsafe(coroutine, self.loop).result(timeout=15)

    def close(self):
        if self.loop.is_closed(): return
        self.call(self.gateway.close())
        self.loop.call_soon_threadsafe(self.loop.stop)
        self.thread.join()
        self.loop.close()

    @contextmanager
    def external(self):
        with socket.create_connection(('127.0.0.1', self.gateway.port), timeout=5) as sock:
            sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            with sock.makefile('rb') as stream: yield sock, stream

    def wait(self, condition, message='panel state did not change'):
        deadline = time.monotonic() + 10
        while not condition(self.gateway.status()):
            assert time.monotonic() < deadline, message
            time.sleep(0.01)
        self.gateway.journal.flush()

    def records(self):
        self.gateway.journal.flush()
        return self.gateway.journal.snapshot()['records']

    def http(self, path='/api/state', value=None, content_type='application/json', headers=None):
        raw = value if isinstance(value, bytes) else (json.dumps(value) if content_type == 'application/json' else value).encode() if value is not None else None
        request = Request(f'http://127.0.0.1:{self.gateway.panel_port}{path}', raw, {'Content-Type': content_type, **(headers or {})})
        try:
            with urlopen(request, timeout=10) as response: return response.status, json.loads(response.read()) if path != '/' else response.read()
        except HTTPError as issue:
            return issue.code, json.loads(issue.read())


class RawSim:
    """A hand-driven simulation link: the test chooses every kernel line."""
    def __init__(self, host, hello=None):
        self.sock = socket.create_connection(('127.0.0.1', host.gateway.sim_port), timeout=5)
        self.stream = self.sock.makefile('rb')
        self.hello = encode(hello or {'type': 'hello', 'protocol': 'sim-protocol', 'version': 5, 'units_per_tick': 60, 'scene': {'name': '场景', 'nodes': [{'id': 'character', 'type': 'character', 'properties': {'name': '角色'}}]}, 'controlled': ['character']}).encode()
        self.sock.sendall(self.hello)
        self.link = self.stream.readline()

    def send(self, message):
        self.sock.sendall(encode(message).encode())

    def close(self):
        self.stream.close()
        self.sock.close()


class SimProcess:
    """A real `python -m pysim connect` simulation process attached to the panel."""
    def __init__(self, host, path):
        self.process = subprocess.Popen([sys.executable, '-m', 'pysim', 'connect', str(path), '--port', str(host.gateway.sim_port)], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        assert select.select([self.process.stdout], [], [], 15)[0], 'pysim connect did not report ready'
        self.ready = json.loads(self.process.stdout.readline())

    def wait(self):
        code = self.process.wait(timeout=10)
        self.process.stdout.close(); self.process.stderr.close()
        return code


REQUEST = {'type': 'request', 'episode': 1, 'time': 0, 'world': {'events': []}, 'agents': [{'character': 'character', 'elapsed': 0, 'observation': {'actions': [
    {'name': 'wait', 'cost': 1, 'enabled': True}, {'name': 'pick', 'cost': 1, 'enabled': False, 'reason': 'target_missing'}]}}]}


@pytest.fixture
def exported(tmp_path):
    path = tmp_path / 'scene.simscene.json'
    path.write_text(json.dumps(example()))
    return path


@pytest.fixture
def hosts():
    opened = []
    def create(*args, **kwargs):
        host = Host(*args, **kwargs)
        opened.append(host)
        return host
    yield create
    for host in reversed(opened): host.close()


# Hub rules without sockets

def test_hub_routing_follows_mode_at_arrival_and_absorbs_repeated_start():
    hub = Hub()
    assert hub.connect_external('e1') == (True, b'')
    assert hub.attach('s1', b'hello\n', {'type': 'hello', 'scene': {'name': '场景', 'nodes': []}}) == b'hello\n'
    assert hub.external_line({'type': 'start', 'world_state': True}) == UNFORWARDED and not hub.started
    assert hub.kernel({'type': 'error', 'code': 'x'}) == UNFORWARDED
    hub.set_mode('external')
    assert hub.external_line({'type': 'start'}) == FORWARDED and not hub.started
    assert hub.external_line({'type': 'start', 'world_state': False}) == FORWARDED and hub.started and hub.world_state is False
    assert hub.external_line({'type': 'start', 'world_state': True}) == ABSORBED and hub.world_state is False
    assert hub.kernel(REQUEST) == FORWARDED and hub.pending == REQUEST
    assert hub.external_line({'type': 'actions', 'actions': {'character': 'wait'}}) == FORWARDED and hub.answered
    hub.disconnect_external('e1')
    assert hub.kernel({'type': 'ended', 'episode': 1, 'time': 60, 'reason': 'client'}) == UNFORWARDED and hub.ended
    assert hub.connect_external('e2') == (True, b'hello\n') and hub.connect_external('e3') == (False, b'')
    assert hub.detach() is True and hub.sim is None and not hub.started


def test_hub_controls_follow_session_state():
    hub = Hub()
    assert hub.controls() == {'start': False, 'end': False, 'reset': False, 'close': False}
    hub.attach('s', b'h\n', None)
    assert hub.controls() == {'start': True, 'end': False, 'reset': False, 'close': True}
    assert hub.control('start', False) == b'{"type":"start","world_state":false}\n'
    assert hub.controls() == {'start': False, 'end': True, 'reset': True, 'close': True}
    hub.kernel({'type': 'ended', 'episode': 1, 'time': 0, 'reason': 'client'})
    assert hub.controls() == {'start': False, 'end': False, 'reset': True, 'close': True}
    with pytest.raises(HubError) as issue: hub.control('end')
    assert issue.value.code == 'CONTROL_UNAVAILABLE'
    with pytest.raises(HubError): hub.control('pause')
    assert valid_start({'type': 'start', 'world_state': True}) and not valid_start({'type': 'start', 'world_state': 1}) and not valid_start({'type': 'start', 'world_state': True, 'x': 1})


def test_hub_manual_form_lists_reasons_and_checks_the_answer_against_the_request():
    hub = Hub()
    hub.attach('s', b'h\n', {'type': 'hello', 'scene': {'name': '场景', 'nodes': [{'id': 'character', 'properties': {'name': '角色'}}]}})
    hub.control('start')
    hub.kernel(REQUEST)
    form = hub.form()
    assert form['available'] and form['agents'] == [{'character': 'character', 'name': '角色', 'actions': [
        {'name': 'wait', 'cost': 1, 'enabled': True, 'reason': ''}, {'name': 'pick', 'cost': 1, 'enabled': False, 'reason': 'target_missing'}]}]
    assert hub.status()['waiting'] == ['角色']
    for actions, code in [({}, 'MISSING_ACTIONS'), ({'character': 'pick'}, 'ACTION_UNAVAILABLE'), ({'character': 'jump'}, 'ACTION_UNAVAILABLE'), ({'character': 1}, 'ACTION_UNAVAILABLE'), ([], 'INPUT_INVALID')]:
        with pytest.raises(HubError) as issue: hub.submit(actions)
        assert issue.value.code == code
    assert hub.submit({'character': 'wait'}) == b'{"type":"actions","actions":{"character":"wait"}}\n' and not hub.form()['available']
    with pytest.raises(HubError) as issue: hub.submit({'character': 'wait'})
    assert issue.value.code == 'NOT_WAITING'
    hub.kernel(error('not_waiting', 'The editor is paused; resume and resend actions.'))
    assert hub.form()['available'] and 'editor is paused' in hub.form()['rejection']
    hub.set_mode('external')
    with pytest.raises(HubError) as issue: hub.submit({'character': 'wait'})
    assert issue.value.code == 'MODE_EXTERNAL'
    hub.set_mode('manual')
    assert hub.form()['available']


def test_hub_session_detail_keeps_the_actual_world_state_while_a_request_waits():
    hub = Hub('external')
    hub.attach('s', b'h\n', {'type': 'hello', 'scene': {'name': '场景', 'nodes': [{'id': 'character', 'properties': {'name': '角色'}}]}})
    hub.connect_external('e')
    assert hub.status()['session_detail'] == '—'
    assert hub.external_line({'type': 'start', 'world_state': True}) == FORWARDED and hub.status()['session_detail'] == 'world_state=true'
    hub.kernel(REQUEST)
    assert hub.external_line({'type': 'start', 'world_state': False}) == ABSORBED
    status = hub.status()
    assert status['world_state'] is True and status['waiting'] == ['角色'] and status['session_detail'] == 'world_state=true · Waiting for replies: "角色"'
    hub.external_line({'type': 'actions', 'actions': {'character': 'wait'}})
    assert hub.status()['session_detail'] == 'world_state=true · Waiting for replies: "角色" · Answered; waiting for the kernel'
    hub.kernel({'type': 'ended', 'episode': 1, 'time': 60, 'reason': 'client'})
    assert hub.status()['session_detail'] == 'world_state=true'
    hub.control('reset')
    hub.kernel({**REQUEST, 'episode': 2})
    assert hub.status()['session_detail'] == 'world_state=true · Waiting for replies: "角色"'
    hub.detach()
    assert hub.status()['session_detail'] == '—'


def test_hub_transfer_marks_follow_the_current_link_and_kernel_progress():
    hub = Hub()
    assert 'mode' in hub.transfer_status()['reason']
    hub.set_mode('external')
    assert hub.external_decision({'type': 'unknown'}) == (UNFORWARDED, None)
    assert 'simulation' in hub.transfer_status()['reason']
    hub.attach('s1', b'h\n', {'scene': {'nodes': [{'id': 'character', 'type': 'character', 'properties': {}}]}})
    assert 'connected' in hub.transfer_status()['reason']
    hub.connect_external('e1')
    hub.control('start')
    hub.kernel(REQUEST, 2)
    assert hub.transfer('s1', 2, 'request', False) == 'pending'
    assert hub.transfer('s1', 1, 'hello', False) == ''
    for kind in ('error', 'observation', 'ended'):
        assert hub.transfer('s1', 3, kind, False) == ''
    status, note = hub.external_decision({'type': 'actions', 'actions': {'character': 'pick'}})
    assert status == FORWARDED and note['code'] == 'invalid_action'
    hub.external_line({'type': 'observe', 'characters': ['character']})
    with pytest.raises(HubError) as issue:
        hub.transfer('s1', 2, 'request', False)
    assert issue.value.code == 'CONFIRM_REQUIRED' and 'actions carries no request identifier' in issue.value.message
    assert hub.transfer('s1', 2, 'request', True) == 'expired'
    hub.kernel(error('invalid_action', 'Action is currently unavailable.'))
    assert hub.transfer('s1', 2, 'request', False) == 'pending'
    hub.kernel({'type': 'observation', 'agents': []})
    hub.external_line({'type': 'actions', 'actions': {'character': 'wait'}})
    hub.kernel({**REQUEST, 'time': 60}, 3)
    assert hub.transfer('s1', 2, 'request', True) == 'expired'
    assert hub.transfer('s1', 3, 'request', False) == 'pending'
    hub.control('reset')
    hub.kernel({**REQUEST, 'time': 120}, 4)
    assert hub.transfer_status()['request_line'] is None
    hub.kernel({**REQUEST, 'episode': 2}, 5)
    assert hub.transfer('s1', 5, 'request', False) == 'pending'
    hub.detach()
    hub.attach('s2', b'h\n', None)
    for session, line, view in [('s1', 5, 'live'), ('s2', 6, 'replay'), ('s2', None, 'live')]:
        with pytest.raises(HubError) as issue:
            hub.transfer(session, line, 'request', True, view)
        assert issue.value.code == 'TRANSFER_UNAVAILABLE'


# Network routing

def test_one_simulation_link_at_a_time(hosts):
    host = hosts()
    first = RawSim(host)
    assert first.link == LINK_ACCEPTED
    second = RawSim(host)
    assert second.link == LINK_BUSY and second.stream.read() == b''
    host.wait(lambda status: status['sim'] is not None)
    rejected = [row for row in host.records() if row['kind'] == 'sim_rejected']
    assert len(rejected) == 1 and rejected[0]['view']['level'] == 'warning'
    first.close(); second.close()
    host.wait(lambda status: status['sim'] is None)


def test_external_hello_comes_from_the_simulation_and_only_one_external_is_served(hosts):
    host = hosts()
    with host.external() as (sock, stream):
        assert not readable(sock)
        sim = RawSim(host)
        assert stream.readline() == sim.hello
        with host.external() as (_, other):
            assert other.readline() == EXTERNAL_BUSY and other.read() == b''
        sim.close()
        assert stream.read() == b''
    host.wait(lambda status: status['external'] is None and status['sim'] is None)
    kinds = [row['kind'] for row in host.records()]
    assert kinds.count('external_rejected') == 1 and 'external_connected' in kinds
    with host.external() as (sock, stream):
        sim = RawSim(host)
        assert stream.readline() == sim.hello
        assert any(row['kind'] == 'line' and row['origin'] == 'kernel' and row['status'] == FORWARDED for row in host.records())
        sim.close()


def test_manual_mode_only_records_external_lines(hosts):
    host = hosts()
    sim = RawSim(host)
    with host.external() as (sock, stream):
        stream.readline()
        sock.sendall(b'{"type":"start","world_state":true}\n{bad\n')
        assert not readable(sim.sock)
        host.wait(lambda status: True)
        lines = [row for row in host.records() if row['kind'] == 'line' and row['origin'] == 'external']
        assert [row['status'] for row in lines] == [UNFORWARDED, UNFORWARDED] and lines[1]['view']['type'] == 'unparseable'
        assert all('preflight' not in row for row in lines)
        assert lines[0]['view']['status'] == 'Not forwarded'
    sim.close()


def test_external_mode_forwards_batches_and_absorbs_repeated_start(hosts):
    host = hosts('external')
    sim = RawSim(host)
    with host.external() as (sock, stream):
        assert stream.readline() == sim.hello
        sock.sendall(b'{"type":"start","world_state":true}\n')
        assert sim.stream.readline() == b'{"type":"start","world_state":true}\n'
        sim.send(REQUEST)
        assert json.loads(stream.readline()) == REQUEST
        sock.sendall(b'{"type":"start","world_state":false}\n')
        assert not readable(sim.sock) and not readable(sock)
        host.wait(lambda status: any(row.get('status') == ABSORBED for row in host.records()))
        # The page only renders this text: the absorbed start leaves the actual world_state beside the pending request.
        assert host.http()[1]['status']['session_detail'] == 'world_state=true · Waiting for replies: "角色"'
        # One external write stays one write to the kernel: its receive-then-advance turn is unchanged.
        batch = b'{"type":"actions","actions":{"character":"wait"}}\n{"type":"observe","characters":[]}\n'
        sock.sendall(batch)
        assert sim.sock.recv(4096) == batch
        part = '{"type":"未知😀"}\r\n'.encode()
        sock.sendall(part[:12])
        assert not readable(sim.sock)
        sock.sendall(part[12:])
        assert sim.stream.readline() == part
        host.wait(lambda status: True)
        absorbed = [row for row in host.records() if row.get('status') == ABSORBED]
        assert len(absorbed) == 1 and absorbed[0]['view']['summary'].startswith('Absorbed duplicate start') and host.gateway.status()['world_state'] is True
    sim.close()


def test_switching_forwards_only_kernel_output_that_arrives_afterwards(hosts):
    host = hosts()
    sim = RawSim(host)
    with host.external() as (sock, stream):
        stream.readline()
        host.http('/api/control', {'type': 'start', 'world_state': True})
        assert sim.stream.readline() == b'{"type":"start","world_state":true}\n'
        sim.send(REQUEST)
        host.wait(lambda status: status['waiting'] == ['角色'])
        assert host.http('/api/mode', {'mode': 'external'})[1]['mode'] == 'external'
        assert not readable(sock)
        sim.send({'type': 'observation', 'agents': []})
        assert json.loads(stream.readline()) == {'type': 'observation', 'agents': []}
        sock.sendall(b'{"type":"start","world_state":false}\n')
        assert not readable(sim.sock)
        # The forwarded but unanswered request can still be answered by hand after switching back.
        assert host.http('/api/mode', {'mode': 'manual'})[0] == 200
        status, result = host.http('/api/actions', {'actions': {'character': 'wait'}})
        assert status == 200 and sim.stream.readline() == b'{"type":"actions","actions":{"character":"wait"}}\n'
        assert any(row['kind'] == 'mode_changed' for row in host.records())
    sim.close()


def test_external_disconnect_keeps_the_simulation_waiting(hosts):
    host = hosts('external')
    sim = RawSim(host)
    with host.external() as (sock, stream):
        stream.readline()
    host.wait(lambda status: status['external'] is None)
    sim.send(REQUEST)
    host.wait(lambda status: status['waiting'] == ['角色'])
    assert host.records()[-1]['status'] == UNFORWARDED and host.gateway.status()['sim'] is not None
    with host.external() as (sock, stream):
        assert stream.readline() == sim.hello
        assert not readable(sock)
    sim.close()


def test_half_closing_the_external_program_is_a_disconnect(hosts):
    host = hosts('external')
    sim = RawSim(host)
    with host.external() as (sock, stream):
        stream.readline()
        sock.sendall(b'{"type":"start","world_state":true}\n')
        assert sim.stream.readline() == b'{"type":"start","world_state":true}\n'
        sim.send(REQUEST)
        assert json.loads(stream.readline()) == REQUEST
        sock.sendall(b'{"type":"close"}\n')
        sock.shutdown(socket.SHUT_WR)
        # The close still reaches the kernel, but the panel ends this connection at EOF without waiting for the reply.
        assert sim.stream.readline() == b'{"type":"close"}\n'
        assert stream.read() == b''
        host.wait(lambda status: status['external'] is None)
        sim.send({'type': 'ended', 'episode': 1, 'time': 0, 'reason': 'client'})
        host.wait(lambda status: status['ended'])
    rows = host.records()
    close = next(index for index, row in enumerate(rows) if row['kind'] == 'line' and row['origin'] == 'external' and row['view']['type'] == 'close')
    disconnected = next(index for index, row in enumerate(rows) if row['kind'] == 'external_disconnected')
    ended = [row for row in rows if row['kind'] == 'line' and row['origin'] == 'kernel' and row['view']['type'] == 'ended']
    assert rows[close]['status'] == FORWARDED and close < disconnected and rows[disconnected]['message'] == 'External program disconnected'
    assert len(ended) == 1 and ended[0]['status'] == UNFORWARDED
    sim.close()


def test_simulation_end_forwards_its_last_output_then_closes_the_external_program(hosts):
    host = hosts('external')
    sim = RawSim(host)
    with host.external() as (sock, stream):
        stream.readline()
        sim.send({'type': 'ended', 'episode': 1, 'time': 0, 'reason': 'editor'})
        sim.close()
        assert json.loads(stream.readline())['reason'] == 'editor'
        assert stream.read() == b''
    host.wait(lambda status: status['sim'] is None and status['external'] is None)
    detached = next(row for row in host.records() if row['kind'] == 'sim_detached')
    assert detached['view']['level'] == 'info'


def transfer_request(row, **fields):
    return {'session': row['session'], 'seq': row['seq'], 'view': 'live', 'confirmed': False, **fields}


def test_manual_to_external_handoff_with_a_real_kernel(hosts):
    host = hosts()
    scene = ROOT / 'pysim/examples/fps.simscene.json'
    assert host.http('/api/pysim?name=scene.json', scene.read_bytes(), 'application/octet-stream')[0] == 200
    host.wait(lambda status: status['controls']['start'])
    host.http('/api/control', {'type': 'start', 'world_state': True})
    host.wait(lambda status: status['transfer']['request_line'] is not None)
    request = next(row for row in host.records() if row['view']['type'] == 'request')
    payload = transfer_request(request)
    assert host.http('/api/transfer', payload)[0] == 409
    host.http('/api/mode', {'mode': 'external'})
    assert host.http('/api/transfer', payload)[0] == 409
    with host.external() as (sock, stream):
        assert json.loads(stream.readline())['type'] == 'hello'
        sock.sendall(b'{"type":"start","world_state":false}\n')
        host.wait(lambda status: any(row.get('status') == ABSORBED for row in host.records()))
        assert not readable(sock)
        assert host.http('/api/transfer', transfer_request(request, view='replay'))[0] == 409
        assert host.http('/api/transfer', payload)[0] == 200
        wire = stream.readline()
        assert wire == b64decode(request['raw_b64'])
        sock.sendall(b'{"type":"actions","actions":{"character":"pick"}}\n')
        rejected = json.loads(stream.readline())
        assert rejected['code'] == 'invalid_action' and rejected['reason'] == 'unavailable'
        assert host.gateway.status()['transfer']['request_line'] == request['kernel_line']
        sock.sendall(b'{"type":"actions","actions":{"character":"wait"}}\n')
        assert json.loads(stream.readline())['time'] > 0
        status, result = host.http('/api/transfer', payload)
        assert status == 409 and result['code'] == 'CONFIRM_REQUIRED' and 'actions carries no request identifier' in result['message']
        assert not readable(sock)
        assert host.http('/api/transfer', transfer_request(request, confirmed=True))[0] == 200
        assert stream.readline() == wire
        sock.sendall(b'{"type":"close"}\n')
        assert json.loads(stream.readline())['type'] == 'ended'
        assert stream.read() == b''
    host.wait(lambda status: status['sim'] is None and status['external'] is None)
    rows = [row for row in host.records() if row.get('origin') == 'transfer']
    assert [(row['source_seq'], row['mark'], row['confirmed'], b64decode(row['raw_b64'])) for row in rows] == [
        (request['seq'], 'pending', False, wire), (request['seq'], 'expired', True, wire)]
    assert all(row['external'] for row in rows)
    offline = replay(host.gateway.journal.export())
    assert [row for row in offline['records'] if row.get('origin') == 'transfer'] == rows
    assert offline['sessions'] == host.gateway.journal.snapshot()['sessions']
    note, = [row for row in host.records() if 'preflight' in row]
    assert note['preflight']['code'] == 'invalid_action' and 'unavailable' in note['preflight']['message']
    assert [row for row in offline['records'] if 'preflight' in row] == [note]
    malformed = {key: value for key, value in note.items() if key != 'view'}
    with pytest.raises(ValueError, match='Invalid preflight annotation'):
        replay(json_line({**malformed, 'preflight': {'code': 1, 'message': '错误'}}))
    invalid = {key: value for key, value in rows[-1].items() if key != 'view'}
    with pytest.raises(ValueError, match='Invalid manual transfer record'):
        replay(json_line({**invalid, 'confirmed': False}))


def test_raw_transfer_and_pending_request_survive_the_timeline_window(hosts):
    host = hosts(memory_limit=5)
    sim = RawSim(host)
    try:
        host.wait(lambda status: status['controls']['start'])
        hello = next(row for row in host.records() if row['view']['type'] == 'hello')
        host.http('/api/control', {'type': 'start'})
        assert json.loads(sim.stream.readline())['type'] == 'start'
        raw = json.dumps(REQUEST, ensure_ascii=False).encode() + b'  \r\n'
        sim.sock.sendall(raw)
        host.wait(lambda status: status['transfer']['request_line'] is not None)
        request = next(row for row in host.records() if row['view']['type'] == 'request')
        host.http('/api/mode', {'mode': 'external'})
        with host.external() as (sock, stream):
            assert stream.readline() == sim.hello
            observe = b'{"type":"observe","characters":[]}\n'
            sock.sendall(observe * 8)
            assert [sim.stream.readline() for _ in range(8)] == [observe] * 8
            observation_bytes = b'{"type":"observation","agents":[]}\n'
            sim.sock.sendall(observation_bytes * 8)
            assert [stream.readline() for _ in range(8)] == [observation_bytes] * 8
            host.wait(lambda status: all(row['view']['type'] == 'observation' for row in host.records()))
            state = host.http()[1]
            assert state['pinned'] == request and request not in state['records']
            assert hello not in state['records']
            assert host.http('/api/transfer', transfer_request(hello))[0] == 200
            assert stream.readline() == sim.hello
            assert host.http('/api/transfer', transfer_request(request))[0] == 200
            assert stream.readline() == raw
            observation = next(row for row in host.records() if row['view']['type'] == 'observation')
            assert host.http('/api/transfer', transfer_request(observation))[0] == 200
            assert stream.readline() == b64decode(observation['raw_b64'])
        host.wait(lambda status: status['external'] is None)
    finally:
        sim.close()
    host.wait(lambda status: status['sim'] is None)
    with host.external():
        replacement = RawSim(host)
        try:
            host.wait(lambda status: status['sim'] is not None and status['external'] is not None)
            assert host.http('/api/transfer', transfer_request(request, confirmed=True))[0] == 409
        finally:
            replacement.close()


def test_real_pysim_process_controlled_from_the_panel(hosts, exported):
    host = hosts()
    sim = SimProcess(host, exported)
    assert sim.ready == {'type': 'ready', 'host': '127.0.0.1', 'port': host.gateway.sim_port, 'scene': example()['uid']}
    host.wait(lambda status: status['controls']['start'])
    reference = Session(load_scene(exported))
    assert host.http('/api/control', {'type': 'end'})[0] == 409
    assert host.http('/api/control', {'type': 'start', 'world_state': True, 'x': 1})[0] == 400
    status, result = host.http('/api/control', {'type': 'start', 'world_state': False})
    assert status == 200
    host.wait(lambda status: status['form'] is not None and status['form']['available'])
    request = reference.start(False)[0]
    form = host.gateway.status()['form']
    assert [agent['character'] for agent in form['agents']] == [agent['character'] for agent in request['agents']]
    choice = {agent['character']: next(row['name'] for row in agent['actions'] if row['enabled']) for agent in form['agents']}
    assert host.http('/api/actions', {'actions': {}})[1]['code'] == 'MISSING_ACTIONS'
    assert host.http('/api/actions', {'actions': choice})[0] == 200
    host.wait(lambda status: status['tick'] != '0')
    assert host.http('/api/control', {'type': 'end'})[0] == 200
    host.wait(lambda status: status['ended'])
    assert host.http('/api/control', {'type': 'reset'})[0] == 200
    host.wait(lambda status: status['episode'] == 2 and not status['ended'])
    assert host.http('/api/control', {'type': 'close'})[0] == 200
    assert sim.wait() == 0
    host.wait(lambda status: status['sim'] is None)
    rows = host.records()
    assert [row['origin'] for row in rows if row['kind'] == 'line' and row['origin'] != 'kernel'] == ['panel', 'manual', 'panel', 'panel', 'panel']
    assert all(row['status'] == 'sent' for row in rows if row['kind'] == 'line' and row['origin'] in ('panel', 'manual'))
    replies = host.gateway.journal.snapshot()['sessions'][0]['replies']
    assert replies and all(row['source'] == 'Manual' for row in replies)


def test_record_v2_exports_and_replays_and_rejects_v1(hosts, exported, tmp_path):
    record = tmp_path / 'record.jsonl'
    host = hosts(record=record)
    sim = SimProcess(host, exported)
    with host.external() as (sock, stream):
        stream.readline()
        sock.sendall(b'{"type":"start","world_state":true}\n')
        host.http('/api/control', {'type': 'start', 'world_state': True})
        host.wait(lambda status: status['waiting'])
        host.http('/api/mode', {'mode': 'external'})
        sock.sendall(b'{"type":"start","world_state":false}\n{"type":"close"}\n')
        assert json.loads(stream.readline())['type'] == 'ended'
        assert stream.read() == b''
    assert sim.wait() == 0
    host.wait(lambda status: status['sim'] is None and status['external'] is None)
    text = host.gateway.journal.export()
    rows = [json.loads(line) for line in text.splitlines()]
    assert {row['version'] for row in rows} == {2} and {row['format'] for row in rows} == {'sim-gateway-record'}
    statuses = {(row['origin'], row['status']) for row in rows if row['kind'] == 'line'}
    assert {('external', 'unforwarded'), ('panel', 'sent'), ('external', 'absorbed'), ('external', 'forwarded'), ('kernel', 'forwarded'), ('kernel', 'unforwarded')} <= statuses
    assert {'ready', 'sim_attached', 'external_connected', 'hello_sent', 'mode_changed', 'sim_detached', 'external_disconnected'} <= {row['kind'] for row in rows}
    assert record.read_text() == text
    replayed = replay(text)
    assert replayed['sessions'] == host.gateway.journal.snapshot()['sessions']
    assert host.http('/api/replay', text, 'application/x-ndjson')[1]['replay'] == replayed
    old = json.dumps({**rows[0], 'version': 1})
    with pytest.raises(ValueError, match='Only sim-gateway-record version 2'): replay(old)
    with pytest.raises(ValueError, match='Unknown recording kind'): replay(json.dumps({**rows[0], 'kind': 'connected'}))
    status, result = host.http('/api/replay', old, 'application/x-ndjson')
    assert status == 400 and 'version 2' in result['message']


def test_launch_pysim_from_the_panel(exported):
    host, closed = Host(), False
    try:
        _launch_pysim(host, exported)
        process, temp = host.gateway._pysim, host.gateway._temp
        host.close(); closed = True
        # Closing the panel ends the simulation process it started and removes the private copy.
        assert process.returncode is not None and not temp.exists()
    finally:
        if not closed: host.close()


def _launch_pysim(host, exported):
    content = exported.read_bytes()
    for raw, code in [(b'{bad', 'JSON_SYNTAX'), (json.dumps({**example(), 'nodes': [{**example()['nodes'][0], 'properties': {**example()['nodes'][0]['properties'], 'controller': 'directInput'}}]}).encode(), 'NO_CONTROLLED')]:
        status, result = host.http('/api/pysim?name=%E5%9C%BA%E6%99%AF.json', raw, 'application/octet-stream')
        assert status == 400 and result['code'] == code and result['path']
        assert host.gateway.status()['pysim']['file'] == '场景.json' and code in host.gateway.status()['pysim']['message']
    assert host.gateway.status()['sim'] is None and host.gateway._pysim is None
    status, result = host.http('/api/pysim?name=scene.simscene.json', content, 'application/octet-stream')
    assert status == 200 and result['pysim']['running']
    host.wait(lambda status: status['sim'] is not None and status['pysim']['message'] == 'Attached to the panel')
    temp = host.gateway._temp
    assert temp.is_dir() and [path.read_bytes() for path in temp.iterdir()] == [content]
    assert host.http('/api/pysim?name=again.json', content, 'application/octet-stream')[0] == 409
    host.http('/api/control', {'type': 'close'})
    host.wait(lambda status: not status['pysim']['running'] and 'exit code 0' in status['pysim']['message'])
    host.http('/api/pysim?name=scene.simscene.json', content, 'application/octet-stream')
    host.wait(lambda status: status['sim'] is not None)


def test_http_page_and_removed_source_interface(hosts):
    host = hosts()
    status, page = host.http('/')
    assert status == 200 and b'lang="en"' in page and b'>Start</button>' in page and b'>Manual input</button>' in page
    assert b'<script src="/json_view.js" defer></script>' in page
    with urlopen(f'http://127.0.0.1:{host.gateway.panel_port}/json_view.js') as response:
        assert response.status == 200 and response.headers.get_content_type() == 'text/javascript'
        assert b'const JsonView' in response.read()
    assert host.http('/api/source', {'kind': 'godot', 'port': 5577})[0] == 404
    for origin, expected in [(f'http://127.0.0.1:{host.gateway.panel_port}', 200), (f'http://localhost:{host.gateway.panel_port}', 200), ('http://evil.example', 400)]:
        assert host.http('/api/mode', {'mode': 'manual'}, headers={'Origin': origin})[0] == expected
    assert host.http('/api/mode', {'mode': 'remote'})[1]['code'] == 'MODE_INVALID'
    assert host.http('/api/mode', 'mode=external', 'text/plain')[1]['code'] == 'INPUT_TYPE'


def test_error_summary_omits_empty_parts():
    assert error_summary('CODE', '原因', file='a.json', path='$') == 'CODE · a.json · $ · 原因'
    assert error_summary('', '原因') == '原因'


def test_unparseable_kernel_output_is_recorded_without_stopping_the_journal(tmp_path):
    journal = Journal(tmp_path / 'record.jsonl')
    try:
        for raw in (b'\xff\n', b'{bad\n', b'[]\n', b'{"type":1}\n'):
            journal.line('s', 'kernel', UNFORWARDED, raw, parse_message(raw))
        journal.event('s', 'sim_detached', message='Simulation disconnected')
        journal.flush()
        views = [row['view'] for row in journal.snapshot()['records']]
        assert [view['type'] for view in views[:2]] == ['unparseable', 'unparseable'] and views[2]['type'] == 'json' and views[-1]['level'] == 'warning'
    finally: journal.close()


def _cli(config, *args, ready=False):
    process = subprocess.Popen([sys.executable, '-m', 'pysim.gateway', '--config', str(config), *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if not ready:
        out, err = process.communicate(timeout=15)
        return process.returncode, out, err
    assert select.select([process.stdout], [], [], 15)[0]
    return process, json.loads(process.stdout.readline())


@pytest.mark.parametrize('args', [['--godot', '5577'], ['--scene', 'x.json'], ['--sim-port', '0'], ['--listen', '65536'], ['--mode', 'auto'], ['--record', ' ']])
def test_cli_rejects_removed_or_invalid_arguments(args, tmp_path):
    code, out, err = _cli(tmp_path / 'gateway.json', *args)
    assert code != 0 and out == '' and err


def test_cli_ready_line_mode_and_shutdown(tmp_path):
    ports = [free_port(), free_port(), free_port()]
    process, ready = _cli(tmp_path / 'gateway.json', '--sim-port', str(ports[0]), '--listen', str(ports[1]), '--panel', str(ports[2]), '--mode', 'external', ready=True)
    try:
        assert ready == {'type': 'ready', 'host': '127.0.0.1', 'sim_port': ports[0], 'port': ports[1], 'panel': f'http://127.0.0.1:{ports[2]}/', 'mode': 'external'}
    finally:
        process.send_signal(signal.SIGTERM)
        assert process.wait(timeout=10) == 0
        process.stdout.close(); process.stderr.close()


@pytest.mark.parametrize('blocked,label', [(0, 'Simulation port'), (1, 'External program port'), (2, 'Panel web port')])
def test_cli_occupied_port_names_port_and_purpose(blocked, label, tmp_path):
    ports = [free_port(), free_port(), free_port()]
    with socket.socket() as occupied:
        occupied.bind(('127.0.0.1', ports[blocked])); occupied.listen()
        code, out, err = _cli(tmp_path / 'gateway.json', '--sim-port', str(ports[0]), '--listen', str(ports[1]), '--panel', str(ports[2]))
    assert code == 1 and out == '' and f'127.0.0.1:{ports[blocked]} ({label})' in err


def _stop_cli(process):
    process.send_signal(signal.SIGTERM)
    try:
        assert process.wait(timeout=10) == 0
        return process.stderr.read()
    finally:
        if process.poll() is None:
            process.kill()
            process.wait(timeout=5)
        process.stdout.close()
        process.stderr.close()


def test_port_change_and_cli_override_persist_only_on_apply(hosts, tmp_path):
    config = tmp_path / 'nested' / 'gateway.json'
    host = hosts(config=config)
    old, changed, override = host.gateway.port, free_port(), free_port()
    assert host.http('/api/port', {'port': old})[0] == 200 and not config.exists()
    with host.external():
        host.wait(lambda status: status['external'] is not None)
        assert host.http()[1]['status']['port_settings']['reason']
        assert host.http('/api/port', {'port': changed})[1]['code'] == 'PORT_CONNECTED'
    host.wait(lambda status: status['external'] is None)
    assert not config.exists()
    with socket.socket() as occupied:
        occupied.bind(('127.0.0.1', 0))
        occupied.listen()
        blocked = occupied.getsockname()[1]
        result = host.http('/api/port', {'port': blocked})
        assert result[0] == 409 and str(blocked) in result[1]['message']
        assert host.gateway.port == old and not config.exists()
        with host.external():
            host.wait(lambda status: status['external'] is not None)
    host.wait(lambda status: status['external'] is None)
    assert host.http('/api/port', {'port': True})[1]['code'] == 'PORT_INVALID'
    assert host.http('/api/port', {'port': changed})[1]['port'] == changed
    with pytest.raises(ConnectionRefusedError):
        socket.create_connection(('127.0.0.1', old), timeout=2)
    with host.external():
        host.wait(lambda status: status['external'] is not None)
    host.wait(lambda status: status['external'] is None)
    assert json.loads(config.read_text()) == {'external_port': changed}
    assert [row['kind'] for row in host.records() if row['kind'].startswith('port_')] == [
        'port_bind_error', 'port_changed', 'port_saved']
    host.close()

    def launch(*args):
        return _cli(config, '--sim-port', str(free_port()), '--panel', str(free_port()), *args, ready=True)

    process, ready = launch()
    try:
        assert ready['port'] == changed
    finally:
        _stop_cli(process)
    with socket.create_server(('127.0.0.1', changed)):
        code, out, err = _cli(config, '--sim-port', str(free_port()), '--panel', str(free_port()))
        assert code == 1 and not out and f'{changed} (External program port)' in err
    before = config.read_bytes()
    process, ready = launch('--listen', str(override))
    try:
        assert ready['port'] == override and config.read_bytes() == before
        panel_port = int(ready['panel'].rsplit(':', 1)[1][:-1])
        request = Request(ready['panel'] + 'api/port', json.dumps({'port': old}).encode(),
                          {'Content-Type': 'application/json', 'Origin': f'http://127.0.0.1:{panel_port}'})
        with urlopen(request, timeout=5) as response:
            assert json.load(response)['port'] == old
        assert json.loads(config.read_text()) == {'external_port': old}
    finally:
        _stop_cli(process)


@pytest.mark.parametrize('contents,warning,kept', [
    (b'{}', '', {}),
    (b'[]', 'JSON object', {}),
    (b'{"external_port":false,"extra":{"x":1}}', '1 to 65535', {'extra': {'x': 1}}),
    (b'{"external_port":4567,"extra":["x",2]}', 'unregistered setting', {'extra': ['x', 2]}),
    (b'{"external_port":1', 'Cannot read settings', None),
])
def test_port_setting_shape_warnings_and_save_policy(hosts, tmp_path, capsys, contents, warning, kept):
    from pysim.gateway.settings import DEFAULT_EXTERNAL_PORT, load

    config = tmp_path / 'gateway.json'
    config.write_bytes(contents)
    configured, warnings = load(config)
    assert configured == {'external_port': (4567 if contents.startswith(b'{"external_port":4567') else DEFAULT_EXTERNAL_PORT), 'language': 'en'}
    host = hosts(config=config)
    assert host.http()[1]['status']['port_settings']['warnings'] == warnings
    assert bool(warnings) == bool(warning)
    if warning:
        assert warning in capsys.readouterr().err
    new_port = free_port()
    code, result = host.http('/api/port', {'port': new_port})
    assert code == 200 and result['port'] == new_port
    with host.external():
        host.wait(lambda status: status['external'] is not None)
    if kept is None:
        assert 'not saved' in result['port_settings']['message'] and 'repair or remove' in result['port_settings']['message']
        assert config.read_bytes() == contents
    else:
        assert json.loads(config.read_text()) == {**kept, 'external_port': new_port}
    offline = replay(host.gateway.journal.export())['records']
    assert bool([row for row in offline if row['kind'] == 'config_warning']) == bool(warning)
    assert bool([row for row in offline if row['kind'] == 'port_save_error']) == (kept is None)


def test_port_activates_before_atomic_save_and_survives_io_failure(hosts, tmp_path, monkeypatch):
    from pysim.gateway import settings

    config = tmp_path / 'gateway.json'
    original, destination = free_port(), free_port()
    config.write_text(json.dumps({'external_port': original}))
    host = hosts(config=config)
    before, saving, release = config.read_bytes(), threading.Event(), threading.Event()

    def fail_save(path, port):
        assert path == config and port == destination
        saving.set()
        assert release.wait(5)
        raise OSError('写入失败')

    monkeypatch.setattr(settings, 'save', fail_save)
    result = asyncio.run_coroutine_threadsafe(host.gateway.set_external_port(destination), host.loop)
    try:
        assert saving.wait(5)
        assert host.gateway.status()['port'] == destination and config.read_bytes() == before
        with pytest.raises(ConnectionRefusedError):
            socket.create_connection(('127.0.0.1', host.initial_port), timeout=2)
        with host.external():
            host.wait(lambda status: status['external'] is not None)
    finally:
        release.set()
    assert 'not saved' in result.result(timeout=5)['port_settings']['message']
    assert config.read_bytes() == before
