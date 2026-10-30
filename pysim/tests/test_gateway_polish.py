"""Registered UI wording is tested in Godot; these cover gateway text and IO boundaries."""
import asyncio
from copy import deepcopy
import errno
import json
import select
import socket
import struct
import subprocess
import sys
import threading
import pytest
from pysim import Scene, Session
from pysim.gateway import Source
from pysim.gateway.recording import Journal, replay
from pysim.protocol import encode
from test_gateway import exported, free_port, hosts
from test_scene import example


@pytest.mark.parametrize('kind,fields,expected', [
    ('backend_unavailable', {'code': 'BACKEND_UNAVAILABLE', 'path': '127.0.0.1:5577', 'message': '连接被拒绝'}, 'BACKEND_UNAVAILABLE · 127.0.0.1:5577 · 连接被拒绝'),
    ('io_error', {'code': 'CONNECTION_IO', 'path': '', 'message': '读取失败'}, 'CONNECTION_IO · 读取失败'),
    ('scene_error', {'code': 'JSON_SYNTAX', 'file': '/scene.json', 'path': '$', 'message': 'JSON 无效'}, 'JSON_SYNTAX · /scene.json · $ · JSON 无效'),
], ids=['backend', 'io', 'scene-root'])
def test_error_summary_omits_empty_parts_without_changing_records(kind, fields, expected):
    journal = Journal()
    try:
        journal.event('one', {}, kind, **fields); journal.flush()
        record = journal.snapshot()['records'][0]
        assert record['view']['summary'] == expected and record['view']['level'] == 'error'
        assert {key: record[key] for key in fields} == fields
        assert ' ·  · ' not in record['view']['summary']
    finally: journal.close()


@pytest.mark.parametrize('failure', ['syntax', 'missing'])
def test_source_switch_rejects_invalid_file_with_path(hosts, exported, failure):
    host = hosts(Source())
    previous = host.gateway.status()['source']
    if failure == 'syntax': exported.write_text('{bad')
    else: exported.unlink()
    status, raw = host.http('/api/source', {'kind': 'python', 'scene': str(exported)})
    issue = json.loads(raw)
    assert status == 400 and issue['message']
    assert (issue['code'], issue['path']) == (('JSON_SYNTAX', '$') if failure == 'syntax' else ('SCENE_IO', str(exported)))
    assert host.gateway.status()['source'] == previous
    host.gateway.journal.flush()
    assert not any(row['kind'] == 'source_changed' for row in host.gateway.journal.snapshot()['records'])


def test_cli_source_loop_is_rejected():
    port = free_port()
    process = subprocess.Popen([sys.executable, '-m', 'pysim.gateway', '--godot', str(port), '--listen', str(port), '--panel', str(free_port())], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        assert select.select([process.stdout], [], [], 10)[0]
        assert process.stdout.readline() == b''
        assert process.wait(timeout=10) != 0 and b'SOURCE_LOOP' in process.stderr.read()
    finally:
        if process.poll() is None: process.terminate(); process.wait(timeout=10)
        process.stdout.close(); process.stderr.close()


def test_cli_record_open_error_names_file(tmp_path):
    path = tmp_path / 'missing' / 'record.jsonl'
    result = subprocess.run([sys.executable, '-m', 'pysim.gateway', '--record', str(path)], capture_output=True, timeout=10)
    assert result.returncode != 0 and not result.stdout
    assert result.stderr.decode().startswith(f'无法打开记录文件 {path}：')


@pytest.mark.parametrize('origin', ['127.0.0.1', 'localhost', 'external.example', None])
def test_post_origin_accepts_only_local_panel_origins(hosts, exported, origin):
    host = hosts(Source())
    host.gateway.journal.flush()
    recording = host.http('/api/record')[1].decode()
    headers = {} if origin is None else {'Origin': f'http://{origin}:{host.gateway.panel_port}'}
    for path, value, content_type in [('/api/source', {'kind': 'python', 'scene': str(exported)}, 'application/json'), ('/api/replay', recording, 'application/x-ndjson')]:
        status, raw = host.http(path, value, content_type, headers)
        if origin == 'external.example': assert status == 400 and json.loads(raw)['code'] == 'ORIGIN'
        else: assert status == 200


def test_replay_rejects_record_with_only_version_changed():
    journal = Journal()
    try:
        journal.event('one', {}, 'connected'); journal.flush()
        text = journal.export()
        assert replay(text)['connections'][0]['id'] == 'one'
        record = json.loads(text)
        record['version'] = 2
        with pytest.raises(ValueError, match='不支持的记录格式或版本'): replay(json.dumps(record))
    finally: journal.close()


@pytest.mark.parametrize('section', ['events', 'replies'])
def test_snapshot_events_and_replies_are_owned_and_public(section):
    journal = Journal()
    session = Session(Scene(example()))
    try:
        journal.event('one', {}, 'connected')
        journal.traffic('one', {}, 'server', session.hello_line().encode())
        for message in ({'type': 'start', 'world_state': True}, {'type': 'actions', 'actions': {'character': 'wait'}}):
            raw = encode(message)
            journal.traffic('one', {}, 'client', raw.encode())
            for reply in session.exchange_line(raw): journal.traffic('one', {}, 'server', reply.encode())
        journal.flush()
        items = journal.snapshot()['connections'][0][section]
        assert items and all(not key.startswith('_') for item in items for key in item)
        expected = deepcopy(items)
        if section == 'events': items[0]['event']['actor'] = '外部修改'
        else: items[0]['action'] = '外部修改'
        assert journal.snapshot()['connections'][0][section] == expected
    finally: journal.close()


@pytest.mark.parametrize('mode', ['python', 'godot-idle', 'godot-sending'])
def test_client_reset_is_attributed_to_client_in_both_sources(hosts, exported, monkeypatch, mode):
    host = hosts(Source(kind='python', scene=str(exported)) if mode == 'python' else Source())
    server = None
    finished = threading.Event()
    if mode == 'godot-sending':
        original_read = asyncio.StreamReader.read
        async def reset_after_writer(reader, n=-1):
            try: return await original_read(reader, n)
            except ConnectionError:
                # Exercise the sender's failure before the receiver reports the same RST.
                await asyncio.sleep(0)
                raise
        monkeypatch.setattr(asyncio.StreamReader, 'read', reset_after_writer)
    async def backend(reader, writer):
        session = Session(Scene(example()))
        try:
            writer.write(session.hello_line().encode()); await writer.drain()
            raw = await reader.readline()
            for reply in session.exchange_line(raw): writer.write(reply.encode())
            await writer.drain()
            if mode == 'godot-sending':
                for _ in range(512):
                    writer.write(b'x' * 16384)
                    await writer.drain()
            await reader.read()
        except ConnectionError:
            pass
        finally:
            writer.close()
            try: await writer.wait_closed()
            except ConnectionError: pass
            finished.set()
    try:
        if mode != 'python':
            server = host.call(asyncio.start_server(backend, '127.0.0.1', 0))
            host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        with host.client() as (sock, stream):
            assert json.loads(stream.readline())['type'] == 'hello'
            sock.sendall(encode({'type': 'start', 'world_state': True}).encode())
            assert json.loads(stream.readline())['type'] == 'request'
            if mode == 'godot-sending': assert stream.read(32768) == b'x' * 32768
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
        if server: assert finished.wait(5)
        host.idle()
        rows = host.gateway.journal.snapshot()['records']
        assert not any(row['kind'] == 'io_error' for row in rows)
        assert rows[-1]['kind'] == 'disconnected' and rows[-1]['message'] == '客户端断开'
        assert rows[-1]['view']['level'] == 'warning' and rows[-1]['view']['summary'] == '意外断开 · 客户端断开'
    finally:
        if server: server.close(); host.call(server.wait_closed())


def test_backend_reset_while_client_sends_is_attributed_to_backend_writer(hosts, monkeypatch):
    host = hosts(Source())
    write_failed = asyncio.Event()
    finished, stop = threading.Event(), threading.Event()
    original_read, original_drain = asyncio.StreamReader.read, asyncio.StreamWriter.drain
    async def delayed_read(reader, n=-1):
        try: return await original_read(reader, n)
        except ConnectionError:
            # Do not let the receiver report the reset before the sender fails.
            await write_failed.wait()
            raise
    async def observed_drain(writer):
        try: return await original_drain(writer)
        except ConnectionError:
            write_failed.set()
            raise
    monkeypatch.setattr(asyncio.StreamReader, 'read', delayed_read)
    monkeypatch.setattr(asyncio.StreamWriter, 'drain', observed_drain)
    async def backend(reader, writer):
        session = Session(Scene(example()))
        try:
            writer.write(session.hello_line().encode()); await writer.drain()
            for reply in session.exchange_line(await reader.readline()): writer.write(reply.encode())
            await writer.drain()
            assert await reader.read(65536)
            writer.get_extra_info('socket').setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
            writer.transport.abort()
        finally:
            writer.close()
            try: await writer.wait_closed()
            except ConnectionError: pass
            finished.set()
    server = host.call(asyncio.start_server(backend, '127.0.0.1', 0))
    host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
    try:
        with host.client() as (sock, stream):
            assert json.loads(stream.readline())['type'] == 'hello'
            sock.sendall(encode({'type': 'start', 'world_state': True}).encode())
            assert json.loads(stream.readline())['type'] == 'request'
            def upload():
                try:
                    for _ in range(512):
                        if stop.is_set(): break
                        sock.sendall(b'x' * 16384)
                except OSError: pass
            sender = threading.Thread(target=upload)
            sender.start()
            try:
                try: assert stream.read() == b''
                except ConnectionError: pass  # The gateway closes a socket with unread upload bytes.
            finally:
                stop.set()
                try: sock.shutdown(socket.SHUT_RDWR)
                except OSError: pass
                sender.join(5)
            assert not sender.is_alive() and write_failed.is_set()
        assert finished.wait(5)
        host.idle()
        rows = host.gateway.journal.snapshot()['records']
        assert not any(row['kind'] == 'io_error' for row in rows)
        assert rows[-1]['kind'] == 'disconnected' and rows[-1]['message'] == 'Godot 后端断开'
        assert rows[-1]['view']['level'] == 'warning' and rows[-1]['view']['summary'] == '意外断开 · Godot 后端断开'
    finally:
        server.close(); host.call(server.wait_closed())


@pytest.mark.parametrize('kind', ['python', 'godot'])
def test_other_io_errors_are_not_hidden(hosts, exported, monkeypatch, kind):
    host = hosts(Source(kind='python', scene=str(exported)) if kind == 'python' else Source())
    server = None
    release, finished = threading.Event(), threading.Event()
    async def backend(_reader, writer):
        try:
            writer.write(b'hello\n'); await writer.drain()
            await asyncio.to_thread(release.wait, 5)
        finally:
            writer.close()
            try: await writer.wait_closed()
            except ConnectionError: pass
            finished.set()
    original = asyncio.StreamReader.read
    pending = True
    async def broken_read(reader, n=-1):
        nonlocal pending
        if pending:
            pending = False
            raise OSError(errno.EIO, 'simulated IO failure')
        return await original(reader, n)
    try:
        if kind == 'godot':
            server = host.call(asyncio.start_server(backend, '127.0.0.1', 0))
            host.call(host.gateway.set_source({'kind': 'godot', 'port': server.sockets[0].getsockname()[1]}))
        monkeypatch.setattr(asyncio.StreamReader, 'read', broken_read)
        with host.client() as (_, stream): stream.read()
        host.idle()
        rows = host.gateway.journal.snapshot()['records']
        issues = [row for row in rows if row['kind'] == 'io_error']
        assert len(issues) == 1
        issue = issues[0]
        assert issue['code'] == 'CONNECTION_IO' and issue['view']['level'] == 'error'
        assert issue['view']['summary'] == 'CONNECTION_IO · [Errno 5] simulated IO failure'
    finally:
        release.set()
        if server:
            assert finished.wait(5)
            server.close(); host.call(server.wait_closed())
