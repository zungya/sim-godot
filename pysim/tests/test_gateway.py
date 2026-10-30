"""Gateway boundaries, lifecycle and exact recording; no third protocol validator."""
import asyncio
from base64 import b64decode
from contextlib import contextmanager
import http.client
import json
from pathlib import Path
import select
import socket
import struct
import subprocess
import sys
import threading
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen
import pytest
from conftest import ROOT
from pysim import Session, Scene, load_scene
from pysim.gateway import Gateway, GatewayError, Source
from pysim.gateway.recording import Journal, Projection, json_line, replay
from pysim.protocol import encode, error
from test_scene import example, node


def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


class Host:
    def __init__(self, source, record=None, memory_limit=2000):
        self.loop = asyncio.new_event_loop()
        self.thread = threading.Thread(target=self.loop.run_forever, daemon=True)
        self.thread.start()
        self.gateway = Gateway(source, record, memory_limit)
        try: self.call(self.gateway.start(0, 0))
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
    def client(self):
        with socket.create_connection(('127.0.0.1', self.gateway.port), timeout=5) as sock:
            sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            with sock.makefile('rb') as stream: yield sock, stream

    def idle(self):
        deadline = time.monotonic() + 5
        while self.gateway.status()['active']:
            assert time.monotonic() < deadline, 'gateway did not release client'
            time.sleep(0.01)
        self.gateway.journal.flush()

    def http(self, path='/api/state', value=None, content_type='application/json', headers=None):
        raw = (json.dumps(value) if content_type == 'application/json' else value).encode() if value is not None else None
        request = Request(f'http://127.0.0.1:{self.gateway.panel_port}{path}', raw, {'Content-Type': content_type, **(headers or {})})
        try:
            with urlopen(request, timeout=10) as response: return response.status, response.read()
        except HTTPError as issue:
            return issue.code, issue.read()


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


def test_python_busy_batch_fragment_close_and_fresh_session(hosts, exported):
    host = hosts(Source(kind='python', scene=str(exported)))
    reference = Session(load_scene(exported))
    with host.client() as (sock, stream):
        assert stream.readline() == reference.hello_line().encode()
        with host.client() as (_, other):
            assert other.readline() == encode(error('busy', '已有客户端连接。')).encode()
            assert other.read() == b''
        assert host.http('/api/source', {'kind': 'godot', 'port': 5577})[0] == 409
        # A split multibyte character and split JSON do not advance before LF.
        raw = '{"type":"未知😀"}\r\n'.encode()
        sock.sendall(raw[:12]); assert not select.select([sock], [], [], 0.05)[0]
        sock.sendall(raw[12:]); assert stream.readline() == reference.exchange_line(raw)[0].encode()
        for batch in [b'{bad\n\xff\n', b'{"type":"start","world_state":true}\r\n',
                      b'{"type":"actions","actions":{"character":"wait"}}\n{"type":"observe","characters":[]}\n',
                      b'{"type":"end"}\n{"type":"reset"}\n', b'{"type":"close"}\n{bad\n']:
            expected = []
            for line in batch.splitlines(keepends=True): expected += reference.receive_line(line)
            expected += [encode(row) for row in reference.advance()]
            sock.sendall(batch)
            assert [stream.readline() for _ in expected] == [line.encode() for line in expected]
        assert stream.read() == b''
    host.idle()
    with host.client() as (sock, stream):
        assert json.loads(stream.readline())['type'] == 'hello'
        sock.sendall(b'{"type":"close"}\n'); assert stream.read() == b''
    host.idle()
    snapshot = json.loads(host.http()[1])
    assert any(row['kind'] == 'busy' for row in snapshot['records'])
    assert any(row['view']['type'] == 'unparseable' for row in snapshot['records'])


@pytest.mark.parametrize('failure,code', [('missing', 'SCENE_IO'), ('invalid', 'JSON_SYNTAX'), ('no_controlled', 'NO_CONTROLLED')])
def test_reload_each_connection_and_recover(hosts, exported, failure, code):
    host = hosts(Source(kind='python', scene=str(exported)))
    if failure == 'missing': exported.unlink()
    elif failure == 'invalid': exported.write_text('{bad')
    else:
        scene = example(); scene['nodes'][0]['properties']['controller'] = 'directInput'; exported.write_text(json.dumps(scene))
    with host.client() as (_, stream): assert stream.read() == b''
    host.idle()
    snapshot = json.loads(host.http()[1])
    issue = next(row for row in snapshot['records'] if row['kind'] == 'scene_error')
    assert issue['code'] == code and issue['file'] == str(exported) and issue['path'] and issue['message']
    assert issue['view']['level'] == 'error' and code in issue['view']['summary']
    updated = example(); updated['name'] = '重新导出😀'; exported.write_text(json.dumps(updated))
    with host.client() as (sock, stream):
        assert json.loads(stream.readline())['scene']['name'] == '重新导出😀'
        sock.sendall(b'{"type":"close"}\n'); assert stream.read() == b''
    host.idle()
    assert host.http('/api/source', {'kind': 'godot', 'port': 5566})[0] == 200
    assert host.gateway.status()['source']['port'] == 5566
    assert host.http('/api/source', {'kind': 'python', 'scene': str(exported)})[0] == 200
    assert host.gateway.status()['source']['kind'] == 'python'


def test_unavailable_backend_sends_no_fabricated_message_and_switch_guard(hosts, exported):
    host = hosts(Source(port=free_port()))
    with host.client() as (_, stream): assert stream.read() == b''
    host.idle()
    snapshot = json.loads(host.http()[1])
    issue = next(row for row in snapshot['records'] if row['kind'] == 'backend_unavailable')
    assert issue['code'] == 'BACKEND_UNAVAILABLE'
    assert issue['view']['level'] == 'error' and 'BACKEND_UNAVAILABLE' in issue['view']['summary']
    assert not any(row['kind'] == 'line' for row in snapshot['records'])
    assert host.http('/api/source', {'kind': 'godot', 'port': host.gateway.port})[0] == 400
    assert host.http('/api/source', {'kind': 'python', 'scene': str(exported)})[0] == 200
    assert host.http('/api/source', {'kind': 'future'})[0] == 400


def test_relay_arbitrary_bytes_both_directions_and_partial_record(hosts, tmp_path):
    host = hosts(Source(), tmp_path / 'traffic.jsonl')
    payload = b'\xffnot json\r\n{bad\nlast fragment'
    greeting = b'garbage\r\n\xfe\n'
    received = []
    async def backend(reader, writer):
        writer.write(greeting); await writer.drain()
        received.append(await reader.readexactly(len(payload)))
        writer.write(payload); await writer.drain(); writer.close(); await writer.wait_closed()
    async def start(): return await asyncio.start_server(backend, '127.0.0.1', 0)
    server = host.call(start())
    try:
        host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        with host.client() as (sock, stream):
            sock.sendall(payload[:4]); sock.sendall(payload[4:]); assert stream.read() == greeting + payload
        host.idle()
        assert received == [payload]
        rows = [json.loads(line) for line in (tmp_path / 'traffic.jsonl').read_text().splitlines()]
        for direction, expected in [('client', payload), ('server', greeting + payload)]:
            assert b''.join(b64decode(row['raw_b64']) for row in rows if row['kind'] == 'line' and row['direction'] == direction) == expected
            assert any(row['partial'] for row in rows if row['kind'] == 'line' and row['direction'] == direction)
        assert any(row['view']['level'] == 'warning' and '意外断开' in row['view']['summary'] for row in host.gateway.journal.snapshot()['records'])
        assert host.gateway.journal.snapshot()['records'][-1]['message'] == 'Godot 后端断开'
    finally:
        server.close(); host.call(server.wait_closed())


def test_slow_monitor_does_not_block_forwarding(hosts, monkeypatch):
    host = hosts(Source())
    original = Projection.apply
    def slow(self, row, line=None):
        if row['kind'] == 'line': time.sleep(0.02)
        return original(self, row, line)
    monkeypatch.setattr(Projection, 'apply', slow)
    payload = (json_line({'type': 'large', 'text': 'x' * 50000}).encode()) * 40
    async def backend(reader, writer):
        writer.write(payload); await writer.drain(); writer.close(); await writer.wait_closed()
    async def start(): return await asyncio.start_server(backend, '127.0.0.1', 0)
    server = host.call(start())
    monitor = http.client.HTTPConnection('127.0.0.1', host.gateway.panel_port, timeout=5)
    try:
        host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        monitor.request('GET', '/api/events'); assert monitor.getresponse().status == 200
        start_time = time.monotonic()
        with host.client() as (_, stream): assert stream.read() == payload
        assert time.monotonic() - start_time < 3
        host.idle()
    finally:
        monitor.close(); server.close(); host.call(server.wait_closed())


def test_client_disconnect_closes_upstream(hosts):
    host = hosts(Source())
    disconnected = threading.Event()
    async def backend(reader, writer):
        writer.write(b'connected\n'); await writer.drain()
        assert await reader.read() == b''
        disconnected.set(); writer.close(); await writer.wait_closed()
    async def start(): return await asyncio.start_server(backend, '127.0.0.1', 0)
    server = host.call(start())
    try:
        host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        with host.client() as (_, stream): assert stream.readline() == b'connected\n'
        host.idle()
        assert disconnected.wait(2)
    finally:
        server.close(); host.call(server.wait_closed())


def test_relay_half_close_delivers_reply_sent_after_eof(hosts):
    host = hosts(Source())
    payload = b'{"type":"close"}\r\n'
    reply = b'{"type":"ended","episode":1,"time":0,"reason":"client"}\r\n' + b'x' * 150000 + b'\xff\n'
    received = []
    async def backend(reader, writer):
        received.append(await reader.read())
        writer.write(reply); await writer.drain(); writer.close(); await writer.wait_closed()
    async def start(): return await asyncio.start_server(backend, '127.0.0.1', 0)
    server = host.call(start())
    try:
        host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        with host.client() as (sock, stream):
            sock.sendall(payload)
            sock.shutdown(socket.SHUT_WR)
            assert stream.read() == reply
        host.idle()
        assert received == [payload]
        records = host.gateway.journal.snapshot()['records']
        assert b''.join(b64decode(row['raw_b64']) for row in records if row['kind'] == 'line' and row['direction'] == 'server') == reply
        assert not any(row['kind'] == 'io_error' for row in records)
        assert records[-1]['kind'] == 'disconnected' and records[-1]['view']['level'] == 'info'
    finally:
        server.close(); host.call(server.wait_closed())


@pytest.mark.parametrize('reset', [False, True], ids=['fin', 'rst'])
def test_relay_full_close_cleans_up_without_connection_io(hosts, reset):
    host = hosts(Source())
    accepted, release, finished = threading.Event(), threading.Event(), threading.Event()
    async def backend(reader, writer):
        try:
            assert await reader.readline() == b'{"type":"close"}\n'
            accepted.set()
            await reader.read()
            await asyncio.to_thread(release.wait, 5)
            writer.write(b'{"type":"ended"}\n' * 100000)
            await writer.drain()
        except ConnectionError:
            pass
        finally:
            writer.close()
            try: await writer.wait_closed()
            except ConnectionError: pass
            finished.set()
    async def start(): return await asyncio.start_server(backend, '127.0.0.1', 0)
    server = host.call(start())
    try:
        host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        with host.client() as (sock, _):
            sock.sendall(b'{"type":"close"}\n')
            assert accepted.wait(5)
            if reset: sock.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
        release.set()
        assert finished.wait(5)
        host.idle()
        records = host.gateway.journal.snapshot()['records']
        assert not any(row['kind'] == 'io_error' for row in records)
        assert records[-1]['kind'] == 'disconnected' and records[-1]['view']['level'] == 'info'
    finally:
        release.set(); server.close(); host.call(server.wait_closed())


def test_record_projection_replay_and_bounded_download_prefix(tmp_path):
    source, connection = {'kind': 'python', 'scene': '/scene'}, 'session-1'
    journal = Journal(tmp_path / 'records.jsonl', limit=4)
    scene = example(); scene['nodes'] += [node('signalFormatOut', name='目标😀', fields=[{'key': 'z', 'value': ''}, {'key': 'a', 'value': ''}, {'key': '中文', 'value': ''}]), node('rule', 'rule_1', name='得分')]
    session = Session(Scene(scene))
    try:
        journal.event(connection, source, 'connected', message='已连接')
        journal.traffic(connection, source, 'server', session.hello_line().encode())
        message = {'type': 'request', 'episode': 1, 'time': 12, 'world': {'events': [{'kind': 'signal', 'time': 12, 'source': 'signalFormatOut', 'actor': 'character', 'rule': 'rule_1', 'name': '不采用事件显示名', 'fields': [{'key': 'z', 'value': '中文😀\x01'}, {'key': 'a', 'value': '第二字段'}, {'key': '中文', 'value': ''}]}]}, 'agents': [{'character': 'character', 'observation': {'time': 12}}]}
        journal.traffic(connection, source, 'server', encode(message).encode())
        journal.traffic(connection, source, 'client', b'{"type":"actions","actions":{"character":"wait"}}\r\n')
        journal.traffic(connection, source, 'client', b'\xff\n')
        journal.finish(connection, source, '测试断开')
        journal.flush()
        snapshot = journal.snapshot()
        context = snapshot['connections'][0]
        assert context['tick'] == '1/5' and context['scene'] == scene['name'] and context['protocol'] == '5'
        assert context['replies'][0]['name'] == 'character' and context['agents']['character']['observation']['time'] == 12
        assert context['signals'][0]['name'] == '目标😀' and context['signals'][0]['fields'] == ['z', 'a', '中文']
        assert context['signals'][0]['rows'][0]['values'] == ['中文😀\x01', '第二字段', '']
        assert context['events'][0]['labels']['rule'] == '得分'
        exported = journal.export()
        rebuilt = replay(exported)
        assert rebuilt['connections'] == snapshot['connections']
        context['signals'][0]['rows'][0]['values'][0] = '外部修改'
        assert journal.snapshot()['connections'][0]['signals'][0]['rows'][0]['values'][0] == '中文😀\x01'
        assert len(rebuilt['records']) == 6 and len(snapshot['records']) == 4
        assert b64decode(rebuilt['records'][-2]['raw_b64']) == b'\xff\n'
    finally: journal.close()
    rows = [json.loads(line) for line in (tmp_path / 'records.jsonl').read_text().splitlines()]
    assert len(rows) == 6 and all('view' not in row for row in rows)
    journal = Journal(tmp_path / 'records.jsonl')
    journal.event('session-2', source, 'connected', message='新会话'); journal.close()
    assert len((tmp_path / 'records.jsonl').read_text().splitlines()) == 7


@pytest.mark.parametrize('raw,level,kind,summary', [
    (encode(error('busy', '已有客户端连接。')).encode(), 'warning', 'error', 'busy'),
    (b'{bad\n', 'error', 'unparseable', '无法解析的行'),
    (b'\xff\n', 'error', 'unparseable', '无法解析的行'),
    (encode(error('unknown_type', '未知消息类型。')).encode(), 'error', 'error', 'unknown_type'),
], ids=['busy', 'invalid-json', 'invalid-utf8', 'protocol-error'])
def test_projection_line_highlight_classes(raw, level, kind, summary):
    journal = Journal()
    try:
        journal.event('one', {}, 'connected')
        journal.traffic('one', {}, 'server', raw)
        journal.flush()
        view = next(row['view'] for row in journal.snapshot()['records'] if row['kind'] == 'line')
        assert (view['level'], view['type']) == (level, kind)
        assert summary in view['summary'] and view['json']
    finally: journal.close()


@pytest.mark.parametrize('direction,message', [
    ('client', {'type': 'close'}),
    ('server', {'type': 'ended', 'episode': 1, 'time': 0, 'reason': 'client'}),
    ('server', error('busy', '已有客户端连接。')),
], ids=['close', 'ended', 'busy'])
def test_projection_expected_disconnect_is_not_warning(direction, message):
    journal = Journal()
    try:
        journal.event('one', {}, 'connected')
        journal.traffic('one', {}, direction, encode(message).encode())
        journal.finish('one', {}, '连接已关闭'); journal.flush()
        record = journal.snapshot()['records'][-1]
        assert record['kind'] == 'disconnected'
        assert record['view']['level'] == 'info' and '意外断开' not in record['view']['summary']
    finally: journal.close()


def test_projection_unexpected_disconnect_is_warning():
    journal = Journal()
    try:
        journal.event('one', {}, 'connected')
        journal.finish('one', {}, '客户端断开'); journal.flush()
        record = journal.snapshot()['records'][-1]
        assert record['kind'] == 'disconnected'
        assert record['view']['level'] == 'warning' and '意外断开' in record['view']['summary']
    finally: journal.close()


def test_record_cursor_only_advances_with_published_rows(monkeypatch, tmp_path):
    import builtins
    opened, release = threading.Event(), threading.Event()
    real_open = builtins.open
    class SlowFile:
        def __init__(self, stream): self.stream = stream
        def write(self, text):
            opened.set(); assert release.wait(5)
            return self.stream.write(text)
        def flush(self): self.stream.flush()
        def close(self): self.stream.close()
    path = tmp_path / 'slow.jsonl'
    def slow_open(file, *args, **kwargs):
        stream = real_open(file, *args, **kwargs)
        return SlowFile(stream) if file == path else stream
    monkeypatch.setattr(builtins, 'open', slow_open)
    journal = Journal(path)
    try:
        journal.event('one', {}, 'connected')
        assert opened.wait(5)
        snapshot = journal.snapshot()
        assert snapshot['cursor'] == 0 and snapshot['records'] == []
        release.set(); journal.flush()
        published = journal.snapshot(snapshot['cursor'])
        assert published['cursor'] == 1 and len(published['records']) == 1
    finally:
        release.set(); journal.close()


def test_bounded_download_preserves_observations_actions_and_old_events():
    journal = Journal(limit=3)
    session, source = Session(Scene(example())), {'kind': 'python'}
    try:
        journal.event('one', source, 'connected')
        journal.traffic('one', source, 'server', session.hello_line().encode())
        for message in ({'type': 'start', 'world_state': True}, {'type': 'actions', 'actions': {'character': 'wait'}}, *[{'type': 'unknown'} for _ in range(12)], {'type': 'close'}):
            raw = encode(message)
            journal.traffic('one', source, 'client', raw.encode())
            for reply in session.exchange_line(raw): journal.traffic('one', source, 'server', reply.encode())
        journal.finish('one', source, '会话关闭'); journal.flush()
        snapshot = journal.snapshot()
        rebuilt = replay(journal.export())
        assert snapshot['connections'] == rebuilt['connections']
        assert snapshot['records'] == rebuilt['records'][-3:]
    finally: journal.close()


@pytest.mark.parametrize('raw', ['null\n', '[]\n', '{"type":"hello","scene":{"nodes":3}}\n', '{"type":"observation","agents":[{"character":[],"observation":{}}]}\n', '{"type":"request","world":{"events":[{"kind":"signal","source":{}}]}}\n', '{bad\n'])
def test_monitor_malformed_wire_cannot_stop_recorder(tmp_path, raw):
    journal = Journal()
    try:
        journal.event('one', {}, 'connected')
        journal.traffic('one', {}, 'server', raw.encode())
        journal.finish('one', {}, '测试断开'); journal.flush()
        assert journal.snapshot()['records'][-1]['kind'] == 'disconnected'
    finally: journal.close()


@pytest.mark.parametrize('raw', ['', '{}', '{bad', '{"format":"sim-gateway-record","version":2}', json_line({'format': 'sim-gateway-record', 'version': 1, 'seq': 1, 'connection': 'x', 'timestamp': '', 'source': {}, 'kind': 'line', 'direction': 'client', 'partial': False, 'raw_b64': '@@@'})])
def test_replay_rejects_invalid_file(raw):
    with pytest.raises(ValueError): replay(raw)


def test_http_assets_replay_and_no_protocol_write_endpoint(hosts, exported):
    host = hosts(Source(kind='python', scene=str(exported)))
    for path, text in [('/', '监控面板'), ('/panel.css', '@media'), ('/panel.js', 'textContent')]:
        status, body = host.http(path); assert status == 200 and text in body.decode()
    assert host.http('/api/actions', {'type': 'actions'})[0] == 404
    with host.client() as (sock, stream):
        stream.readline(); sock.sendall(b'{"type":"close"}\n'); assert stream.read() == b''
    host.idle()
    raw = host.http('/api/record')[1].decode()
    status, result = host.http('/api/replay', raw, 'application/x-ndjson')
    assert status == 200 and json.loads(result)['replay']['connections'] == json.loads(host.http()[1])['connections']
    assert host.http('/api/replay', '{}', 'application/x-ndjson')[0] == 400
    assert host.gateway.status()['source']['kind'] == 'python'


@pytest.mark.parametrize('args', [['--listen', '0'], ['--panel', '65536'], ['--godot', 'bad'], ['--godot', '5577', '--scene', 'x'], ['--scene', '/does/not/exist']])
def test_cli_invalid_arguments(args):
    result = subprocess.run([sys.executable, '-m', 'pysim.gateway', *args], capture_output=True, timeout=10)
    assert result.returncode != 0 and result.stderr and not result.stdout


@pytest.mark.parametrize('kind', ['default', 'python'])
def test_cli_ready_and_shutdown(kind, exported):
    listen, panel = free_port(), free_port()
    args = ['--scene', str(exported)] if kind == 'python' else []
    process = subprocess.Popen([sys.executable, '-m', 'pysim.gateway', '--listen', str(listen), '--panel', str(panel), *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        assert select.select([process.stdout], [], [], 10)[0]
        ready = json.loads(process.stdout.readline())
        assert ready['type'] == 'ready' and ready['host'] == '127.0.0.1' and ready['port'] == listen and ready['panel'] == f'http://127.0.0.1:{panel}/'
        assert ready['source']['kind'] == ('python' if kind == 'python' else 'godot')
        if kind == 'default': assert ready['source']['port'] == 5577
        process.terminate(); assert process.wait(timeout=10) == 0
        assert process.stdout.read() == b'' and process.stderr.read() == b''
    finally:
        if process.poll() is None: process.kill(); process.wait()
        process.stdout.close(); process.stderr.close()


@pytest.mark.parametrize('blocked', ['listen', 'panel'])
def test_cli_occupied_port(blocked):
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0)); listener.listen()
        arguments = {'listen': free_port(), 'panel': free_port()}; arguments[blocked] = listener.getsockname()[1]
        result = subprocess.run([sys.executable, '-m', 'pysim.gateway', '--listen', str(arguments['listen']), '--panel', str(arguments['panel'])], capture_output=True, timeout=10)
        assert result.returncode != 0 and result.stderr and not result.stdout
        role = '外部端口' if blocked == 'listen' else '面板端口'
        assert result.stderr.decode().startswith(f'无法监听 127.0.0.1:{arguments[blocked]}（{role}）：')
