"""TCP transport and local HTTP monitor. No protocol validation in the relay."""
import asyncio
from dataclasses import asdict, dataclass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from importlib.resources import files
import json
from pathlib import Path
import threading
import time
from urllib.parse import parse_qs, urlsplit
from uuid import uuid4
import zlib
from .. import SceneError, Session, load_scene
from ..protocol import encode, error
from .recording import Journal, StreamUpdates, error_summary, json_line, replay


class GatewayError(ValueError):
    def __init__(self, code, path, message):
        self.code, self.path, self.message = code, path, message
        super().__init__(error_summary(code, message, path=path))


def monitor_delay(records, elapsed):
    """Sparse updates publish immediately; bursts share a one-second batch window."""
    return max(0, 1 - elapsed) if records >= 16 else 0


def event_chunks(snapshot):
    """Encode records separately so one large frame does not monopolize the GIL."""
    def encoded(value):
        return json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(',', ':')).encode('utf-8', errors='backslashreplace')
    yield f'id: {snapshot["cursor"]}\ndata: {{'.encode()
    for index, (key, value) in enumerate(snapshot.items()):
        yield (b',' if index else b'') + encoded(key) + b':'
        if key == 'records':
            yield b'['
            for number, row in enumerate(value):
                yield (b',' if number else b'') + encoded(row)
            yield b']'
        else:
            yield encoded(value)
    yield b'}\n\n'


@dataclass(frozen=True)
class Source:
    kind: str = 'godot'
    port: int = 5577
    scene: str = ''

    @classmethod
    def from_form(cls, value):
        if type(value) is not dict: raise GatewayError('SOURCE_INVALID', 'source', '来源必须为对象。')
        if value.get('kind') == 'godot' and set(value) == {'kind', 'port'}:
            if type(value['port']) is int and 1 <= value['port'] <= 65535: return cls(port=value['port'])
        elif value.get('kind') == 'python' and set(value) == {'kind', 'scene'}:
            if isinstance(value['scene'], str) and value['scene'].strip(): return cls(kind='python', scene=str(Path(value['scene']).expanduser().resolve()))
        raise GatewayError('SOURCE_INVALID', 'source', '请选择 Godot 端口（1–65535）或 Python 导出文件。')

    def session(self):
        return Session(load_scene(self.scene))


class Gateway:
    def __init__(self, source=Source(), record=None, memory_limit=2000):
        self.source = source
        self.record, self.memory_limit = record, memory_limit
        self.journal = None
        self._server = self._http = None
        self._http_thread = None
        self._loop = None
        self._tasks = set()
        self._active = {}
        self._lock = threading.Lock()
        self._stopping = threading.Event()
        self._run = uuid4().hex[:12]
        self._number = 0
        self.port = self.panel_port = 0

    async def start(self, port=5578, panel_port=8765):
        if self.source.kind == 'python': self.source.session()
        self._loop = asyncio.get_running_loop()
        try:
            self.journal = Journal(self.record, self.memory_limit)
        except OSError as issue:
            raise OSError(f'无法打开记录文件 {self.record}：{issue}') from issue
        try:
            try:
                self._server = await asyncio.start_server(self._accept, '127.0.0.1', port)
            except OSError as issue:
                raise OSError(f'无法监听 127.0.0.1:{port}（外部端口）：{issue}') from issue
            self.port = self._server.sockets[0].getsockname()[1]
            if self.source.kind == 'godot' and self.source.port == self.port:
                raise GatewayError('SOURCE_LOOP', 'port', 'Godot 来源端口不能与中间件外部端口相同。')
            try:
                self._http = ThreadingHTTPServer(('127.0.0.1', panel_port), _Handler)
            except OSError as issue:
                raise OSError(f'无法监听 127.0.0.1:{panel_port}（面板端口）：{issue}') from issue
            self._http.daemon_threads = True
            self._http.gateway = self
            self.panel_port = self._http.server_address[1]
            self._http_thread = threading.Thread(target=self._http.serve_forever, name='signal-panel', daemon=True)
            self._http_thread.start()
            self.journal.event('', asdict(self.source), 'ready', message='中间件已就绪')
        except BaseException:
            await self.close()
            raise
        return self

    def status(self):
        with self._lock:
            return {'source': asdict(self.source), 'active': list(self._active), 'switchable': not self._active,
                    'port': self.port, 'panel': f'http://127.0.0.1:{self.panel_port}/'}

    async def set_source(self, value):
        source = Source.from_form(value)
        with self._lock:
            if self._active: raise GatewayError('SOURCE_BUSY', 'source', '有外部连接，断开后才能切换来源。')
        if source.kind == 'godot' and source.port == self.port:
            raise GatewayError('SOURCE_LOOP', 'port', 'Godot 来源端口不能与中间件外部端口相同。')
        if source.kind == 'python': source.session()
        with self._lock: self.source = source
        self.journal.event('', asdict(source), 'source_changed', message='来源已切换，下一个连接生效')
        return self.status()

    def _accept(self, reader, writer):
        task = asyncio.create_task(self._client(reader, writer))
        self._tasks.add(task)
        task.add_done_callback(self._tasks.discard)

    async def _client(self, reader, writer):
        self._number += 1
        id = f'{self._run}-{self._number}'
        with self._lock:
            source = self.source
            busy = bool(self._active)
            self._active[id] = source
        config = asdict(source)
        self.journal.event(id, config, 'connected', message='外部客户端已连接')
        reason = '客户端断开'
        try:
            if source.kind == 'godot':
                reason = await self._relay(id, config, source, reader, writer)
            elif busy:
                await self._send(id, config, writer, [encode(error('busy', '已有客户端连接。'))])
                reason = 'busy：已有客户端连接'
            else:
                try:
                    session = source.session()
                except SceneError as issue:
                    self.journal.event(id, config, 'scene_error', code=issue.code, path=issue.path or '$', file=source.scene, message=issue.message)
                    reason = '导出文件无法建立会话'
                else:
                    reason = await self._python(id, config, session, reader, writer)
        except ConnectionError:
            reason = '客户端断开'
        except OSError as issue:
            self.journal.event(id, config, 'io_error', code='CONNECTION_IO', path='', message=str(issue))
            reason = '连接 IO 失败'
        except asyncio.CancelledError:
            reason = '中间件停止'
            raise
        finally:
            writer.close()
            try: await writer.wait_closed()
            except (OSError, ConnectionError): pass
            with self._lock: self._active.pop(id)
            self.journal.finish(id, config, reason)

    async def _send(self, id, config, writer, lines):
        for line in lines:
            data = line.encode('utf-8')
            writer.write(data)
            self.journal.traffic(id, config, 'server', data)
        await writer.drain()

    async def _python(self, id, config, session, reader, writer):
        await self._send(id, config, writer, [session.hello_line()])
        pending = b''
        while not session.closed:
            # read(n) returns currently buffered bytes; n does not allocate a buffer.
            chunk = await reader.read(1 << 31)
            if not chunk: return '客户端断开'
            self.journal.traffic(id, config, 'client', chunk)
            pending += chunk
            outgoing = []
            while b'\n' in pending and not session.closed:
                line, pending = pending.split(b'\n', 1)
                outgoing.extend(session.receive_line(line))
            outgoing.extend(encode(message) for message in session.advance())
            await self._send(id, config, writer, outgoing)
        return '会话关闭，全部回复已发送'

    async def _relay(self, id, config, source, reader, writer):
        try:
            upstream, downstream = await asyncio.wait_for(asyncio.open_connection('127.0.0.1', source.port), timeout=3)
        except (OSError, TimeoutError) as issue:
            self.journal.event(id, config, 'backend_unavailable', code='BACKEND_UNAVAILABLE', path=f'127.0.0.1:{source.port}', message=str(issue))
            return 'Godot 后端不可用'

        async def pump(incoming, outgoing, direction):
            origin = '客户端断开' if direction == 'client' else 'Godot 后端断开'
            destination = 'Godot 后端断开' if direction == 'client' else '客户端断开'
            while True:
                try:
                    chunk = await incoming.read(65536)
                except ConnectionError:
                    return direction, origin, False
                if not chunk: return direction, origin, True
                try:
                    outgoing.write(chunk)
                    self.journal.traffic(id, config, direction, chunk)
                    await outgoing.drain()
                except ConnectionError:
                    return direction, destination, False

        tasks = [asyncio.create_task(pump(reader, downstream, 'client')), asyncio.create_task(pump(upstream, writer, 'server'))]
        try:
            direction, reason, eof = await next(asyncio.as_completed(tasks))
            if direction == 'client' and eof:
                # Client EOF closes only its write direction; drain the backend reply.
                try:
                    downstream.write_eof()
                    await downstream.drain()
                except ConnectionError:
                    pass
                await tasks[1]
            return reason
        finally:
            for task in tasks: task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)
            downstream.close()
            try: await downstream.wait_closed()
            except (OSError, ConnectionError): pass

    async def close(self):
        self._stopping.set()
        if self._server:
            self._server.close()
            await self._server.wait_closed()
        for task in list(self._tasks): task.cancel()
        await asyncio.gather(*self._tasks, return_exceptions=True)
        if self._http_thread:
            await asyncio.to_thread(self._http.shutdown)
            self._http.server_close()
            self._http_thread.join()
        if self.journal:
            await asyncio.to_thread(self.journal.close)
            self.journal = None


class _Handler(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, *_args):
        pass

    def setup(self):
        super().setup()
        self.connection.settimeout(15)

    def _reply(self, status, body, content_type='application/json; charset=utf-8', **headers):
        if isinstance(body, str): body = body.encode('utf-8')
        self.send_response(status)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('Content-Security-Policy', "default-src 'self'; script-src 'self'; style-src 'self'; connect-src 'self'")
        for key, value in headers.items(): self.send_header(key.replace('_', '-'), value)
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        gateway = self.server.gateway
        url = urlsplit(self.path)
        static = {'/': ('index.html', 'text/html; charset=utf-8'), '/panel.js': ('panel.js', 'text/javascript; charset=utf-8'), '/panel.css': ('panel.css', 'text/css; charset=utf-8')}
        try:
            if url.path in static:
                name, kind = static[url.path]
                self._reply(200, files(__package__).joinpath('static', name).read_bytes(), kind)
            elif url.path == '/api/state':
                self._reply(200, json_line({**gateway.journal.snapshot(), 'status': gateway.status()}))
            elif url.path == '/api/record':
                self._reply(200, gateway.journal.export(), 'application/x-ndjson; charset=utf-8', Content_Disposition='attachment; filename="sim-gateway.jsonl"')
            elif url.path == '/api/events':
                query = parse_qs(url.query)
                after = int(self.headers.get('Last-Event-ID') or query.get('after', ['0'])[0])
                self.send_response(200)
                self.send_header('Content-Type', 'text/event-stream; charset=utf-8')
                self.send_header('Cache-Control', 'no-store')
                self.send_header('Connection', 'close')
                compressed = 'gzip' in [item.strip() for item in self.headers.get('Accept-Encoding', '').split(',')]
                compressor = zlib.compressobj(1, wbits=31) if compressed else None
                if compressed: self.send_header('Content-Encoding', 'gzip')
                self.end_headers()
                journal = gateway.journal
                updates, initial, status = StreamUpdates(), True, None
                published = time.monotonic()
                while not gateway._stopping.is_set():
                    if not initial: journal.wait(after)
                    if gateway._stopping.is_set(): break
                    if not initial:
                        time.sleep(0.1)
                        records = journal.wait(after, timeout=0) - after
                        delay = monitor_delay(records, time.monotonic() - published)
                        if delay: time.sleep(delay)
                    if gateway._stopping.is_set(): break
                    snapshot = updates.apply(journal.changes(after, all_connections=initial))
                    current_status = gateway.status()
                    if initial or current_status != status: snapshot['status'] = current_status
                    status = current_status
                    initial = False
                    after = snapshot['cursor']
                    if snapshot['records'] or snapshot['connections'] or snapshot['removed'] or snapshot['reset'] or 'status' in snapshot:
                        chunks = event_chunks(snapshot)
                    else:
                        chunks = (b': keepalive\n\n',)
                    pending = bytearray()
                    for body in chunks:
                        pending.extend(body)
                        if len(pending) >= 65536:
                            self.wfile.write(compressor.compress(pending) if compressor else pending)
                            pending.clear()
                    if pending: self.wfile.write(compressor.compress(pending) if compressor else pending)
                    if compressor: self.wfile.write(compressor.flush(zlib.Z_SYNC_FLUSH))
                    self.wfile.flush()
                    published = time.monotonic()
                if compressor: self.wfile.write(compressor.flush())
                self.close_connection = True
            else:
                self._reply(404, json_line({'message': '找不到页面。'}))
        except (BrokenPipeError, ConnectionResetError, TimeoutError):
            self.close_connection = True
        except ValueError as issue:
            self._reply(400, json_line({'message': str(issue)}))

    def do_POST(self):
        gateway = self.server.gateway
        try:
            origin = self.headers.get('Origin')
            if origin and origin not in (f'http://127.0.0.1:{gateway.panel_port}', f'http://localhost:{gateway.panel_port}'):
                raise GatewayError('ORIGIN', 'Origin', '请求必须来自本地面板。')
            size = int(self.headers.get('Content-Length', '0'))
            if not 0 < size <= 64 * 1024 * 1024: raise GatewayError('INPUT_SIZE', 'body', '输入必须为 1 字节至 64 MiB。')
            raw = self.rfile.read(size).decode('utf-8')
            if self.path == '/api/source':
                if self.headers.get('Content-Type') != 'application/json': raise GatewayError('INPUT_TYPE', 'Content-Type', '来源设置必须为 JSON。')
                value = json.loads(raw)
                result = asyncio.run_coroutine_threadsafe(gateway.set_source(value), gateway._loop).result(timeout=10)
                self._reply(200, json_line(result))
            elif self.path == '/api/replay':
                self._reply(200, json_line({'replay': replay(raw)}))
            else:
                self._reply(404, json_line({'message': '找不到接口。'}))
        except (GatewayError, SceneError) as issue:
            path = issue.path or ('$' if isinstance(issue, SceneError) else '')
            self._reply(409 if issue.code == 'SOURCE_BUSY' else 400, json_line({'code': issue.code, 'path': path, 'message': issue.message}))
        except (ValueError, UnicodeError, TimeoutError, RecursionError) as issue:
            self._reply(400, json_line({'code': 'INPUT_INVALID', 'path': 'body', 'message': str(issue)}))
