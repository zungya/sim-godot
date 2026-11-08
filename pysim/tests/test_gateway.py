"""Panel hub: routing rules, controls, manual input, record v2, pysim launcher and CLI; the kernel decides."""
import asyncio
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
from test_scene import example


def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


def readable(sock, timeout=0.15):
    return bool(select.select([sock], [], [], timeout)[0])


class Host:
    def __init__(self, mode='manual', record=None, memory_limit=2000):
        self.loop = asyncio.new_event_loop()
        self.thread = threading.Thread(target=self.loop.run_forever, daemon=True)
        self.thread.start()
        self.gateway = Gateway(mode, record, memory_limit)
        try: self.call(self.gateway.start(0, 0, 0))
        except BaseException:
            self.loop.call_soon_threadsafe(self.loop.stop)
            self.thread.join()
            self.loop.close()
            raise

    def call(self, coroutine):
        return asyncio.run_coroutine_threadsafe(coroutine, self.loop).result(timeout=15)

    def close(self):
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
    hub.kernel(error('not_waiting', '编辑器已暂停，请继续后重发动作。'))
    assert hub.form()['available'] and '编辑器已暂停' in hub.form()['rejection']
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
    assert status['world_state'] is True and status['waiting'] == ['角色'] and status['session_detail'] == 'world_state=true · 等待回复：「角色」'
    hub.external_line({'type': 'actions', 'actions': {'character': 'wait'}})
    assert hub.status()['session_detail'] == 'world_state=true · 等待回复：「角色」 · 已回复，等待内核推进'
    hub.kernel({'type': 'ended', 'episode': 1, 'time': 60, 'reason': 'client'})
    assert hub.status()['session_detail'] == 'world_state=true'
    hub.control('reset')
    hub.kernel({**REQUEST, 'episode': 2})
    assert hub.status()['session_detail'] == 'world_state=true · 等待回复：「角色」'
    hub.detach()
    assert hub.status()['session_detail'] == '—'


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
        assert lines[0]['view']['status'] == '未转发'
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
        assert host.http()[1]['status']['session_detail'] == 'world_state=true · 等待回复：「角色」'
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
        assert len(absorbed) == 1 and absorbed[0]['view']['summary'].startswith('已吸收的重复 start') and host.gateway.status()['world_state'] is True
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
    assert rows[close]['status'] == FORWARDED and close < disconnected and rows[disconnected]['message'] == '外部程序断开'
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
    assert replies and all(row['source'] == '人工' for row in replies)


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
    with pytest.raises(ValueError, match='只支持 sim-gateway-record 版本 2'): replay(old)
    with pytest.raises(ValueError, match='未知的记录类型'): replay(json.dumps({**rows[0], 'kind': 'connected'}))
    status, result = host.http('/api/replay', old, 'application/x-ndjson')
    assert status == 400 and '版本 2' in result['message']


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
    host.wait(lambda status: status['sim'] is not None and status['pysim']['message'] == '已接入面板')
    temp = host.gateway._temp
    assert temp.is_dir() and [path.read_bytes() for path in temp.iterdir()] == [content]
    assert host.http('/api/pysim?name=again.json', content, 'application/octet-stream')[0] == 409
    host.http('/api/control', {'type': 'close'})
    host.wait(lambda status: not status['pysim']['running'] and '退出码 0' in status['pysim']['message'])
    host.http('/api/pysim?name=scene.simscene.json', content, 'application/octet-stream')
    host.wait(lambda status: status['sim'] is not None)


def test_http_page_and_removed_source_interface(hosts):
    host = hosts()
    status, page = host.http('/')
    assert status == 200 and '只读'.encode() not in page and '开始'.encode() in page and '人工输入'.encode() in page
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
        journal.event('s', 'sim_detached', message='仿真进程断开')
        journal.flush()
        views = [row['view'] for row in journal.snapshot()['records']]
        assert [view['type'] for view in views[:2]] == ['unparseable', 'unparseable'] and views[2]['type'] == 'json' and views[-1]['level'] == 'warning'
    finally: journal.close()


def _cli(*args, ready=False):
    process = subprocess.Popen([sys.executable, '-m', 'pysim.gateway', *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if not ready:
        out, err = process.communicate(timeout=15)
        return process.returncode, out, err
    assert select.select([process.stdout], [], [], 15)[0]
    return process, json.loads(process.stdout.readline())


@pytest.mark.parametrize('args', [['--godot', '5577'], ['--scene', 'x.json'], ['--sim-port', '0'], ['--listen', '65536'], ['--mode', 'auto'], ['--record', ' ']])
def test_cli_rejects_removed_or_invalid_arguments(args):
    code, out, err = _cli(*args)
    assert code != 0 and out == '' and err


def test_cli_ready_line_mode_and_shutdown():
    ports = [free_port(), free_port(), free_port()]
    process, ready = _cli('--sim-port', str(ports[0]), '--listen', str(ports[1]), '--panel', str(ports[2]), '--mode', 'external', ready=True)
    try:
        assert ready == {'type': 'ready', 'host': '127.0.0.1', 'sim_port': ports[0], 'port': ports[1], 'panel': f'http://127.0.0.1:{ports[2]}/', 'mode': 'external'}
    finally:
        process.send_signal(signal.SIGTERM)
        assert process.wait(timeout=10) == 0
        process.stdout.close(); process.stderr.close()


@pytest.mark.parametrize('blocked,label', [(0, '仿真端口'), (1, '外部程序端口'), (2, '面板端口')])
def test_cli_occupied_port_names_port_and_purpose(blocked, label):
    ports = [free_port(), free_port(), free_port()]
    with socket.socket() as occupied:
        occupied.bind(('127.0.0.1', ports[blocked])); occupied.listen()
        code, out, err = _cli('--sim-port', str(ports[0]), '--listen', str(ports[1]), '--panel', str(ports[2]))
    assert code == 1 and out == '' and f'127.0.0.1:{ports[blocked]}（{label}）' in err
