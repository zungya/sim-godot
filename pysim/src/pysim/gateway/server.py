"""Panel hub transport: simulation link, external program port, local HTTP page and the pysim launcher.

All sockets and hub changes run on the asyncio loop; HTTP threads only submit coroutines or read a
locked status snapshot. The kernel remains the protocol authority; the hub only routes and records.
"""
import asyncio
from base64 import b64decode
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from importlib.resources import files
import json
from pathlib import Path
import shutil
import sys
import tempfile
import threading
import time
from urllib.parse import parse_qs, urlsplit
from uuid import uuid4
import zlib
from .. import SceneError, Session, parse_scene
from ..protocol import decode_client_line
from . import settings
from .i18n import text, joined, explain
from .hub import EXTERNAL_BUSY, FORWARDED, LINK_ACCEPTED, LINK_BUSY, MANUAL, SENT, UNFORWARDED, Hub, HubError
from .recording import Journal, StreamUpdates, error_summary, json_line, parse_external, parse_message, replay

PORT_LABELS = {'sim': 'Simulation port', 'external': 'External program port', 'panel': 'Panel web port'}


class GatewayError(ValueError):
    def __init__(self, code, path, message, status=400):
        self.code, self.path, self.message, self.status = code, path, message, status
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


def split_lines(pending, chunk):
    """Complete LF-terminated lines (terminator kept) and the unfinished rest."""
    pending += chunk
    lines = []
    while b'\n' in pending:
        line, pending = pending.split(b'\n', 1)
        lines.append(line + b'\n')
    return lines, pending


class Gateway:
    def __init__(self, mode=MANUAL, record=None, memory_limit=2000, *, config=None, language=None):
        if language is not None and language not in settings.LANGUAGES: raise ValueError('Language must be en or zh_CN.')
        self.language = language
        self._language_message = ''
        self.hub = Hub(mode)
        self.record, self.memory_limit = record, memory_limit
        self.journal = None
        self.config = Path(config).expanduser() if config is not None else None
        self._config_messages = []
        self._port_message = ''
        self._settings_lock = asyncio.Lock()
        self._sim_server = self._external_server = None
        self._external_listener = None
        self._kernel_line = 0
        self._http = self._http_thread = None
        self._loop = None
        self._tasks = set()
        self._lock = threading.Lock()
        self._stopping = threading.Event()
        self._run = uuid4().hex[:12]
        self._number = 0
        self._sim_writer = self._external_writer = None
        self._session = ''
        self._pysim = None
        self._pysim_file = self._pysim_message = ''
        self._pysim_text = ''
        self._temp = None
        self.sim_port = self.port = self.panel_port = 0

    async def start(self, sim_port=5577, port=None, panel_port=8765):
        self._loop = asyncio.get_running_loop()
        try:
            self.journal = Journal(self.record, self.memory_limit)
        except OSError as issue:
            raise OSError(f'Cannot open recording file {self.record}: {issue}') from issue
        try:
            configured, warnings = await asyncio.to_thread(settings.load, self.config)
            self.language = self.language if self.language is not None else configured['language']
            self._config_messages = warnings
            for message in warnings:
                self._port_event('config_warning', 'CONFIG_WARNING', str(self.config), message)
            self._sim_server = await self._listen(self._sim_client, sim_port, 'sim')
            self.sim_port = self._sim_server.sockets[0].getsockname()[1]
            self._external_server, self._external_listener = await self._listen_external(configured['external_port'] if port is None else port)
            self.port = self._external_server.sockets[0].getsockname()[1]
            try:
                self._http = ThreadingHTTPServer(('127.0.0.1', panel_port), _Handler)
            except OSError as issue:
                raise OSError(f'Cannot listen on 127.0.0.1:{panel_port} ({PORT_LABELS["panel"]}): {issue}') from issue
            self._http.daemon_threads = True
            self._http.gateway = self
            self.panel_port = self._http.server_address[1]
            self._http_thread = threading.Thread(target=self._http.serve_forever, name='panel-http', daemon=True)
            self._http_thread.start()
            self.journal.event('', 'ready', sim_port=self.sim_port, port=self.port, panel=self.panel_url(), mode=self.hub.mode, message='Panel ready')
        except BaseException:
            await self.close()
            raise
        return self

    async def _listen(self, handler, port, kind):
        try:
            server = await asyncio.start_server(lambda reader, writer: self._spawn(handler(reader, writer)), '127.0.0.1', port)
        except OSError as issue:
            raise OSError(f'Cannot listen on 127.0.0.1:{port} ({PORT_LABELS[kind]}): {issue}') from issue
        return server

    async def _listen_external(self, port):
        listener = object()

        async def connect(reader, writer):
            if listener is self._external_listener:
                await self._external_client(reader, writer)
            else:
                await self._close_writer(writer)

        return await self._listen(connect, port, 'external'), listener

    def _port_event(self, kind, code, path, message, **fields):
        print(error_summary(code, message, path=path), file=sys.stderr, flush=True)
        self.journal.event(self._session, kind, code=code, path=path, message=message, **fields)

    def _spawn(self, coroutine):
        task = asyncio.create_task(coroutine)
        self._tasks.add(task)
        task.add_done_callback(self._tasks.discard)
        return task

    def panel_url(self):
        return f'http://127.0.0.1:{self.panel_port}/'

    def status(self):
        with self._lock:
            pysim = {'file': self._pysim_file, 'running': self._pysim is not None and self._pysim.returncode is None, 'message': self._pysim_message, 'text': self._pysim_text}
            port_settings = {'message': self._port_message, 'warnings': self._config_messages,
                             'text': explain(self._port_message), 'warning_texts': [explain(item) for item in self._config_messages],
                             'reason': 'Disconnect the external program before changing its port.' if self.hub.external is not None else ''}
            return {**self.hub.status(), 'sim_port': self.sim_port, 'port': self.port, 'panel': self.panel_url(), 'pysim': pysim, 'port_settings': port_settings, 'language': self.language, 'language_message': self._language_message}

    def _next_id(self):
        self._number += 1
        return f'{self._run}-{self._number}'

    # Simulation link
    async def _sim_client(self, reader, writer):
        id = self._next_id()
        with self._lock:
            busy = self._sim_writer is not None
            if not busy: self._sim_writer, self._session = writer, id
        if busy:
            self.journal.event(self._session, 'sim_rejected', message='A simulation is already attached; the new simulation received busy and was closed')
            await self._refuse(reader, writer, LINK_BUSY)
            return
        reason, pending, attached = 'Simulation disconnected', b'', False
        try:
            writer.write(LINK_ACCEPTED)
            await writer.drain()
            self.journal.event(id, 'sim_attached', sim=id, message='Simulation attached')
            while True:
                chunk = await reader.read(1 << 20)
                if not chunk: break
                lines, pending = split_lines(pending, chunk)
                forwarded = []
                for raw in lines:
                    parsed = parse_message(raw)
                    self._kernel_line += 1
                    with self._lock:
                        if not attached:
                            attached = True
                            hello = self.hub.attach(id, raw, parsed[0])
                            status = FORWARDED if hello else UNFORWARDED
                        else:
                            status = self.hub.kernel(parsed[0], self._kernel_line)
                        target = self._external_writer
                    self.journal.line(id, 'kernel', status, raw, parsed, kernel_line=self._kernel_line)
                    if status == FORWARDED: forwarded.append(raw)
                if forwarded and target is not None: await self._write_external(target, b''.join(forwarded))
            if attached and not pending: reason = 'Simulation closed the link'
        except ConnectionError:
            reason = 'Simulation disconnected'
        except OSError as issue:
            self.journal.event(id, 'io_error', code='CONNECTION_IO', path='', message=str(issue))
            reason = 'Simulation link IO failed'
        except asyncio.CancelledError:
            reason = 'Panel stopped'
            raise
        finally:
            if pending: self.journal.line(id, 'kernel', UNFORWARDED, pending, parse_message(pending), partial=True)
            with self._lock:
                self._sim_writer = None
                close_external = self.hub.detach() if attached else False
                external = self._external_writer
                self._session = ''
            self.journal.event(id, 'sim_detached', message=reason)
            await self._close_writer(writer)
            # After the simulation's final lines are handled, the external program connection ends too.
            if close_external and external is not None: await self._close_writer(external)

    # External program
    async def _external_client(self, reader, writer):
        id = self._next_id()
        with self._lock:
            accepted, hello = self.hub.connect_external(id)
            session = self._session
            if accepted: self._external_writer = writer
        if not accepted:
            self.journal.event(session, 'external_rejected', external=id, message='An external program is already connected; the new connection received busy and was closed')
            await self._refuse(reader, writer, EXTERNAL_BUSY)
            return
        self.journal.event(session, 'external_connected', external=id, message='External program connected')
        if hello and await self._write_external(writer, hello): self.journal.event(session, 'hello_sent', external=id, message='Sent hello to the external program')
        reason, pending = 'External program disconnected', b''
        try:
            while True:
                chunk = await reader.read(1 << 20)
                if not chunk: break
                lines, pending = split_lines(pending, chunk)
                forwarded = []
                for raw in lines:
                    message, issue = decode_client_line(raw)
                    with self._lock:
                        status, note = self.hub.external_decision(message, issue)
                        session, target = self._session, self._sim_writer
                    fields = {'preflight': note} if note else {}
                    self.journal.line(session, 'external', status, raw, (message, issue['message'] if issue else ''), **fields)
                    if status == FORWARDED: forwarded.append(raw)
                # One external read stays one write, so the kernel keeps its receive-then-advance turn.
                if forwarded and target is not None: await self._write(target, b''.join(forwarded))
        except ConnectionError:
            reason = 'External program disconnected'
        except OSError as issue:
            self.journal.event(self._session, 'io_error', code='CONNECTION_IO', path='', message=str(issue))
            reason = 'External program connection IO failed'
        except asyncio.CancelledError:
            reason = 'Panel stopped'
            raise
        finally:
            with self._lock:
                session = self._session
                self.hub.disconnect_external(id)
                if self._external_writer is writer: self._external_writer = None
            if pending: self.journal.line(session, 'external', UNFORWARDED, pending, parse_external(pending), partial=True)
            self.journal.event(session, 'external_disconnected', external=id, message=reason)
            await self._close_writer(writer)

    async def _write_external(self, writer, data):
        """A vanished external program never stops the simulation link; its own task records the end."""
        try:
            await self._write(writer, data)
            return True
        except ConnectionError:
            return False

    @staticmethod
    async def _refuse(reader, writer, line):
        """Write the busy line, then read what the peer already sent so closing does not reset the connection."""
        try:
            writer.write(line)
            await writer.drain()
            if writer.can_write_eof(): writer.write_eof()
            async with asyncio.timeout(3):
                while await reader.read(65536): pass
        except (ConnectionError, TimeoutError):
            pass
        await Gateway._close_writer(writer)

    @staticmethod
    async def _write(writer, data):
        writer.write(data)
        await writer.drain()

    @staticmethod
    async def _close_writer(writer):
        writer.close()
        try: await writer.wait_closed()
        except (OSError, ConnectionError): pass

    # Panel actions, called on the loop from HTTP threads
    async def set_mode(self, mode):
        with self._lock:
            changed = self.hub.set_mode(mode)
            session = self._session
        if changed: self.journal.event(session, 'mode_changed', mode=mode, message=f'Switched to {mode} mode')
        return self.status()

    async def control(self, kind, world_state=True):
        with self._lock:
            raw = self.hub.control(kind, world_state)
            session, writer = self._session, self._sim_writer
        await self._send_panel(session, writer, 'panel', raw)
        return self.status()

    async def submit(self, actions):
        with self._lock:
            raw = self.hub.submit(actions)
            session, writer = self._session, self._sim_writer
        await self._send_panel(session, writer, 'manual', raw)
        return self.status()

    async def _send_panel(self, session, writer, origin, raw):
        self.journal.line(session, origin, SENT, raw, parse_message(raw))
        try:
            await self._write(writer, raw)
        except ConnectionError:
            pass

    async def transfer(self, session, seq, confirmed, view):
        source = self.journal.kernel_record(session, seq)
        raw = b64decode(source['raw_b64']) if source else b''
        parsed = parse_message(raw) if source else (None, '')
        kind = parsed[0].get('type') if isinstance(parsed[0], dict) else None
        with self._lock:
            mark = self.hub.transfer(session, source['kernel_line'] if source else None, kind, confirmed, view)
            writer, external = self._external_writer, self.hub.external
        if writer.is_closing() or not await self._write_external(writer, raw):
            raise GatewayError('TRANSFER_UNAVAILABLE', 'seq', 'The external program connection is closed.', 409)
        self.journal.line(session, 'transfer', SENT, raw, parsed, source_seq=seq,
                          mark=mark, confirmed=confirmed, external=external)
        return self.status()

    async def set_external_port(self, port):
        if not settings.valid_port(port):
            raise GatewayError('PORT_INVALID', 'port', 'Port must be an integer from 1 to 65535.')
        async with self._settings_lock:
            self._check_port_change()
            if port == self.port:
                return self.status()
            try:
                server, listener = await self._listen_external(port)
            except OSError as issue:
                self._port_event('port_bind_error', 'PORT_BIND', 'port', str(issue), port=port)
                raise GatewayError('PORT_BIND', 'port', str(issue), 409) from issue
            # Binding yields to the event loop. An external program may have
            # connected to the old listener during that time.
            try:
                self._check_port_change()
            except GatewayError:
                server.close()
                raise
            previous = self.port
            self._external_server.close()
            self._external_server, self._external_listener = server, listener
            with self._lock:
                self.port, self._port_message = port, ''
            self.journal.event(self._session, 'port_changed', previous_port=previous, port=port,
                               message=f'External program port changed from {previous} to {port}.')
            if self.config is not None:
                try:
                    warnings = await asyncio.to_thread(settings.save, self.config, port)
                except (OSError, ValueError, RecursionError) as issue:
                    message = f'Port {port} is active but was not saved: {issue}'
                    with self._lock:
                        self._port_message = message
                    self._port_event('port_save_error', 'PORT_SAVE', str(self.config), message, port=port)
                else:
                    with self._lock:
                        self._config_messages = warnings
                        self._port_message = f'Port {port} saved.'
                    self.journal.event(self._session, 'port_saved', port=port, message=f'External program port {port} saved.')
            return self.status()

    async def set_language(self, language):
        if language not in settings.LANGUAGES:
            raise GatewayError('LANGUAGE_INVALID', 'language', 'Language must be en or zh_CN.')
        # Share the port transaction lock so updates cannot overwrite another setting.
        async with self._settings_lock:
            if self.config is not None:
                try:
                    warnings = await asyncio.to_thread(settings.save_language, self.config, language)
                except (OSError, ValueError, RecursionError) as issue:
                    raise GatewayError('LANGUAGE_SAVE', 'language', f'Cannot save language: {issue}', 409) from issue
                with self._lock: self._config_messages = warnings
            with self._lock:
                self.language = language
                self._language_message = 'Language saved.' if self.config is not None else 'Language changed for this run.'
        return self.status()

    def _check_port_change(self):
        if self.hub.external is not None:
            raise GatewayError('PORT_CONNECTED', 'port', 'Disconnect the external program before changing its port.', 409)
        if self._stopping.is_set():
            raise GatewayError('PORT_UNAVAILABLE', 'port', 'The panel is stopping.', 409)

    async def launch_pysim(self, name, content):
        """Strictly validated upload → private temporary copy → `python -m pysim connect` on the simulation port."""
        if self.hub.sim is not None or self._sim_writer is not None:
            raise GatewayError('SIM_ATTACHED', 'pysim', 'End the attached simulation before starting pysim.', 409)
        if self._pysim is not None and self._pysim.returncode is None:
            raise GatewayError('PYSIM_RUNNING', 'pysim', 'The pysim simulation started by the panel is still running.', 409)
        try:
            Session(parse_scene(content))
        except SceneError as issue:
            self.journal.event(self._session, 'pysim_rejected', code=issue.code, path=issue.path or '$', file=name, message=issue.message)
            with self._lock:
                self._pysim_file, self._pysim_message = name, error_summary(issue.code, issue.message, file=name, path=issue.path or '$')
                self._pysim_text = joined([issue.code, name, issue.path or '$', explain(issue.message)])
            raise
        if self._temp is None: self._temp = Path(tempfile.mkdtemp(prefix='sim-panel-'))
        copy = self._temp / f'scene-{self._next_id()}.simscene.json'
        copy.write_bytes(content)
        process = await asyncio.create_subprocess_exec(sys.executable, '-m', 'pysim', 'connect', str(copy), '--port', str(self.sim_port),
                                                       stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        with self._lock:
            self._pysim, self._pysim_file, self._pysim_message = process, name, 'Connecting to the panel…'
            self._pysim_text = text('Connecting to the panel…')
        self.journal.event(self._session, 'pysim_started', file=name, message=f'Started pysim simulation: {name}')
        self._spawn(self._watch_pysim(process, name))
        return self.status()

    async def _watch_pysim(self, process, name):
        ready = await process.stdout.readline()
        if ready:
            with self._lock:
                self._pysim_message = 'Attached to the panel'
                self._pysim_text = text('Attached to the panel')
        errors = await process.stderr.read()
        code = await process.wait()
        stderr = errors.decode('utf-8', errors='replace').strip()
        message = f'pysim simulation exited (exit code {code})' + (f': {stderr}' if stderr else '')
        with self._lock:
            if self._pysim is process:
                self._pysim_message = message
                self._pysim_text = text('pysim simulation exited (exit code %s): %s', code, stderr) if stderr else text('pysim simulation exited (exit code %s)', code)
        self.journal.event(self._session, 'pysim_exited', code=code, file=name, message=message)

    async def close(self):
        self._stopping.set()
        async with self._settings_lock:
            servers = [server for server in (self._sim_server, self._external_server) if server is not None]
            for server in servers: server.close()
        if self._pysim is not None and self._pysim.returncode is None:
            self._pysim.terminate()
            try: await asyncio.wait_for(self._pysim.wait(), 5)
            except TimeoutError:
                self._pysim.kill()
                await self._pysim.wait()
        for task in list(self._tasks): task.cancel()
        await asyncio.gather(*self._tasks, return_exceptions=True)
        # Connection tasks close their writers when cancelled; only then can the servers finish closing.
        for server in servers: await server.wait_closed()
        if self._http_thread:
            await asyncio.to_thread(self._http.shutdown)
            self._http.server_close()
            self._http_thread.join()
        if self.journal:
            await asyncio.to_thread(self.journal.close)
            self.journal = None
        if self._temp is not None:
            shutil.rmtree(self._temp, ignore_errors=True)
            self._temp = None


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
        static = {'/': ('index.html', 'text/html; charset=utf-8'), '/panel.js': ('panel.js', 'text/javascript; charset=utf-8'), '/json_view.js': ('json_view.js', 'text/javascript; charset=utf-8'), '/i18n.js': ('i18n.js', 'text/javascript; charset=utf-8'), '/zh_CN.json': ('zh_CN.json', 'application/json; charset=utf-8'), '/panel.css': ('panel.css', 'text/css; charset=utf-8')}
        try:
            if url.path in static:
                name, kind = static[url.path]
                self._reply(200, files(__package__).joinpath('static', name).read_bytes(), kind)
            elif url.path == '/api/state':
                self._reply(200, json_line({**gateway.journal.snapshot(), 'status': gateway.status()}))
            elif url.path == '/api/record':
                self._reply(200, gateway.journal.export(), 'application/x-ndjson; charset=utf-8', Content_Disposition='attachment; filename="sim-gateway.jsonl"')
            elif url.path == '/api/events':
                self._events(gateway, url)
            else:
                self._reply(404, json_line({'message': 'Page not found.'}))
        except (BrokenPipeError, ConnectionResetError, TimeoutError):
            self.close_connection = True
        except ValueError as issue:
            self._reply(400, json_line({'message': str(issue), 'text': explain(str(issue))}))

    def _events(self, gateway, url):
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
            snapshot = updates.apply(journal.changes(after, all_sessions=initial))
            current_status = gateway.status()
            if initial or current_status != status: snapshot['status'] = current_status
            status = current_status
            initial = False
            after = snapshot['cursor']
            if snapshot['records'] or snapshot['sessions'] or snapshot['removed'] or snapshot['reset'] or 'status' in snapshot:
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

    def _json(self, raw):
        if self.headers.get('Content-Type') != 'application/json': raise GatewayError('INPUT_TYPE', 'Content-Type', 'Request must use JSON.')
        value = json.loads(raw.decode('utf-8'))
        if type(value) is not dict: raise GatewayError('INPUT_INVALID', 'body', 'Request must be a JSON object.')
        return value

    def _call(self, coroutine):
        gateway = self.server.gateway
        return asyncio.run_coroutine_threadsafe(coroutine, gateway._loop).result(timeout=20)

    def do_POST(self):
        gateway = self.server.gateway
        url = urlsplit(self.path)
        try:
            origin = self.headers.get('Origin')
            if origin and origin not in (f'http://127.0.0.1:{gateway.panel_port}', f'http://localhost:{gateway.panel_port}'):
                raise GatewayError('ORIGIN', 'Origin', 'Request must originate from the local panel.')
            size = int(self.headers.get('Content-Length', '0'))
            if not 0 < size <= 64 * 1024 * 1024: raise GatewayError('INPUT_SIZE', 'body', 'Input size must be from 1 byte to 64 MiB.')
            raw = self.rfile.read(size)
            if url.path == '/api/mode':
                value = self._json(raw)
                if set(value) != {'mode'}: raise GatewayError('INPUT_INVALID', 'body', 'Request may contain only mode.')
                self._reply(200, json_line(self._call(gateway.set_mode(value['mode']))))
            elif url.path == '/api/control':
                value = self._json(raw)
                if 'type' not in value or set(value) - {'type', 'world_state'} or (value.get('type') != 'start' and 'world_state' in value):
                    raise GatewayError('INPUT_INVALID', 'body', 'Control request may contain only type and, for start, world_state.')
                self._reply(200, json_line(self._call(gateway.control(value['type'], value.get('world_state', True)))))
            elif url.path == '/api/actions':
                value = self._json(raw)
                if set(value) != {'actions'}: raise GatewayError('INPUT_INVALID', 'body', 'Request may contain only actions.')
                self._reply(200, json_line(self._call(gateway.submit(value['actions']))))
            elif url.path == '/api/transfer':
                value = self._json(raw)
                if (set(value) != {'session', 'seq', 'confirmed', 'view'} or type(value['session']) is not str
                        or type(value['seq']) is not int or value['seq'] < 1 or type(value['confirmed']) is not bool
                        or value['view'] not in ('live', 'replay')):
                    raise GatewayError('INPUT_INVALID', 'body', 'Transfer request must contain valid session, seq, confirmed and view fields.')
                self._reply(200, json_line(self._call(gateway.transfer(**value))))
            elif url.path == '/api/port':
                value = self._json(raw)
                if set(value) != {'port'}: raise GatewayError('INPUT_INVALID', 'body', 'Request may contain only port.')
                self._reply(200, json_line(self._call(gateway.set_external_port(value['port']))))
            elif url.path == '/api/language':
                value = self._json(raw)
                if set(value) != {'language'}: raise GatewayError('INPUT_INVALID', 'body', 'Request may contain only language.')
                self._reply(200, json_line(self._call(gateway.set_language(value['language']))))
            elif url.path == '/api/pysim':
                name = parse_qs(url.query).get('name', [''])[0].strip()
                if not name: raise GatewayError('INPUT_INVALID', 'name', 'Select an exported scene file.')
                self._reply(200, json_line(self._call(gateway.launch_pysim(name, raw))))
            elif url.path == '/api/replay':
                self._reply(200, json_line({'replay': replay(raw.decode('utf-8'))}))
            else:
                self._reply(404, json_line({'message': 'Endpoint not found.'}))
        except (GatewayError, HubError, SceneError) as issue:
            path = issue.path or ('$' if isinstance(issue, SceneError) else '')
            status = issue.status if isinstance(issue, GatewayError) else 409 if isinstance(issue, HubError) and issue.code in HubError.STATE_CODES else 400
            self._reply(status, json_line({'code': issue.code, 'path': path, 'message': issue.message, 'text': explain(issue.message)}))
        except (ValueError, UnicodeError, TimeoutError, RecursionError) as issue:
            self._reply(400, json_line({'code': 'INPUT_INVALID', 'path': 'body', 'message': str(issue), 'text': explain(str(issue))}))
