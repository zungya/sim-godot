"""Incremental monitor transport preserves the full Projection and record export."""
import http.client
import json
import threading
import time
from types import SimpleNamespace
import zlib
import pytest
from pysim.gateway import Source
from pysim.gateway import server
from pysim.gateway.recording import Journal, StreamUpdates, json_line, replay
from pysim.gateway.server import monitor_delay
from test_gateway import Host, hosts, exported


def traffic(journal, message, direction='server', connection='one'):
    journal.traffic(connection, {}, direction, json_line(message).encode())


class EventStream:
    def __init__(self, response):
        self.response, self.pending = response, b''
        self.decoder = zlib.decompressobj(31) if response.getheader('Content-Encoding') == 'gzip' else None

    def read(self):
        while True:
            while b'\n\n' in self.pending:
                packet, self.pending = self.pending.split(b'\n\n', 1)
                lines = packet.splitlines()
                data = next((line[6:] for line in lines if line.startswith(b'data: ')), None)
                if data is not None:
                    value = json.loads(data)
                    assert int(next(line[4:] for line in lines if line.startswith(b'id: '))) == value['cursor']
                    return value
            raw = self.response.read1(65536)
            assert raw, 'event stream ended before its next update'
            self.pending += self.decoder.decompress(raw) if self.decoder else raw


def test_monitor_cadence_publishes_sparse_updates_and_batches_bursts():
    assert monitor_delay(2, 0.25) == 0
    assert monitor_delay(256, 0.25) == 0.75
    assert monitor_delay(256, 2) == 0


def test_sparse_http_update_does_not_wait_for_a_full_speed_batch(hosts, monkeypatch):
    host = hosts(Source())
    waits = []
    original_sleep = time.sleep
    def observed(seconds):
        waits.append(seconds)
        if seconds <= 0.3: original_sleep(seconds)
    monkeypatch.setattr(time, 'sleep', observed)
    monitor = http.client.HTTPConnection('127.0.0.1', host.gateway.panel_port, timeout=5)
    try:
        monitor.request('GET', '/api/events')
        stream = EventStream(monitor.getresponse())
        initial = stream.read()
        host.gateway.journal.event('one', {}, 'connected')
        update = stream.read()
        assert update['cursor'] > initial['cursor'] and update['connections'][0]['replace']['id'] == 'one'
        assert all(seconds <= 0.3 for seconds in waits)
    finally: monitor.close()


def test_http_bursts_batch_from_each_previous_publication(monkeypatch):
    now, idle, waits = 100.0, 0.0, []
    coalescing, release = threading.Event(), threading.Event()

    def sleep(seconds):
        nonlocal now
        waits.append(seconds)
        if seconds == 0.1:
            # Hold the real HTTP loop until the entire next batch is journaled.
            coalescing.set()
            assert release.wait(5)
            release.clear()
            now += idle
        now += seconds

    # Replace this module's reference, leaving asyncio and other threads' time alone.
    monkeypatch.setattr(server, 'time', SimpleNamespace(monotonic=lambda: now, sleep=sleep))
    host = Host(Source())
    monitor = http.client.HTTPConnection('127.0.0.1', host.gateway.panel_port, timeout=5)
    try:
        host.gateway.journal.flush()
        monitor.request('GET', '/api/events')
        response = monitor.getresponse()
        assert response.status == 200
        stream = EventStream(response)
        cursor = stream.read()['cursor']
        # The short window plus each idle gap consumes 1/4, 1/2, then 3/8 s.
        for count, elapsed in [(16, 0.25), (32, 0.5), (24, 0.375), (2, 0.25)]:
            idle = elapsed - 0.1
            coalescing.clear()
            waits.clear()
            for _ in range(count): host.gateway.journal.event('one', {}, 'connected')
            host.gateway.journal.flush()
            assert coalescing.wait(5)
            release.set()
            update = stream.read()
            assert update['cursor'] == cursor + count
            assert [row['seq'] for row in update['records']] == list(range(cursor + 1, cursor + count + 1))
            expected = [0.1, 1 - elapsed] if count >= 16 else [0.1]
            assert waits == pytest.approx(expected), (count, elapsed, waits)
            cursor = update['cursor']
    finally:
        release.set()
        monitor.close()
        host.close()


def test_unchanged_connections_are_not_repeated_and_snapshots_remain_owned():
    journal, updates = Journal(), StreamUpdates()
    try:
        for id in ('one', 'two'): journal.event(id, {}, 'connected')
        journal.flush()
        initial = journal.changes(all_connections=True)
        update = updates.apply(initial)
        assert update['replace_connections'] and [p['replace']['id'] for p in update['connections']] == ['one', 'two']
        cursor = update['cursor']
        # This new timeline row leaves the connection projection unchanged.
        traffic(journal, {'type': 'unknown'})
        journal.flush()
        changed = journal.changes(cursor)
        assert [c['id'] for c in changed['connections']] == ['one']
        changed['connections'][0]['agents']['foreign'] = {'observation': {}}
        changed['records'][0]['view']['summary'] = '外部修改'
        assert journal.snapshot()['connections'][0]['agents'] == {}
        assert journal.snapshot()['records'][-1]['view']['summary'] == 'unknown'
        update = updates.apply(journal.changes(cursor))
        assert len(update['records']) == 1 and update['connections'] == []
        assert journal.changes(update['cursor'])['connections'] == []
    finally: journal.close()


def test_stream_sends_only_changed_agents_and_bounded_list_tails():
    journal, updates = Journal(), StreamUpdates()
    try:
        journal.event('one', {}, 'connected')
        traffic(journal, {'type': 'hello', 'version': 5, 'scene': {'name': '场景', 'nodes': [
            {'id': 'channel', 'type': 'signalFormatOut', 'properties': {'name': '信号', 'fields': [{'key': 'z', 'value': ''}, {'key': 'a', 'value': ''}]}},
            {'id': 'actor', 'type': 'character', 'properties': {'name': '角色'}}]}})
        def step(tick):
            traffic(journal, {'type': 'actions', 'actions': {'actor': 'wait'}}, 'client')
            traffic(journal, {'type': 'request', 'episode': 1, 'time': tick * 60,
                'agents': [{'character': id, 'observation': {'value': tick if id == 'actor' else 7}} for id in ('actor', 'unchanged')],
                'world': {'events': [{'kind': 'signal', 'time': tick * 60, 'source': 'channel', 'actor': 'actor', 'fields': [{'key': 'z', 'value': str(tick)}, {'key': 'a', 'value': '值'}]} for _ in range(3)]}})
        for tick in range(201): step(tick)
        journal.flush()
        cursor = updates.apply(journal.changes(all_connections=True))['cursor']
        step(201)
        journal.flush()
        delta = updates.apply(journal.changes(cursor))
        patch, = delta['connections']
        assert patch['set'] == {'time': 12060, 'tick': '201'}
        assert list(patch['agents']) == ['actor'] and patch['agents']['actor']['observation'] == {'value': 201}
        assert patch['replies'] == {'drop': 1, 'append': [{'character': 'actor', 'name': '角色', 'action': 'wait', 'tick': '200', 'episode': 1}]}
        assert patch['events']['drop'] == 3 and len(patch['events']['append']) == 3
        assert all(event['tick'] == '201' for event in patch['events']['append'])
        channel, = patch['signals']
        assert channel['id'] == 'channel' and set(channel) == {'id', 'rows'}
        assert channel['rows']['drop'] == 3 and [row['values'] for row in channel['rows']['append']] == [['201', '值']] * 3
        assert len(json_line(delta)) < len(json_line(journal.snapshot())) / 10
        assert replay(journal.export())['connections'] == journal.snapshot()['connections']
    finally: journal.close()


@pytest.mark.parametrize('fall_behind', [False, True])
def test_evicted_connections_are_removed_and_fallen_behind_stream_resets(fall_behind):
    journal, updates = Journal(limit=3), StreamUpdates()
    try:
        journal.event('old', {}, 'connected')
        journal.finish('old', {}, '客户端断开')
        journal.flush()
        cursor = updates.apply(journal.changes(all_connections=True))['cursor']
        journal.event('new', {}, 'connected')
        for _ in range(8 if fall_behind else 2): traffic(journal, {'type': 'unknown'}, connection='new')
        journal.flush()
        delta = updates.apply(journal.changes(cursor))
        assert delta['reset'] == delta['replace_connections'] == fall_behind
        assert 'old' in delta['removed']
        assert [p['replace']['id'] for p in delta['connections']] == ['new']
        expected = journal.snapshot()['records']
        assert [row['seq'] for row in delta['records']] == [row['seq'] for row in expected]
        assert all('search' not in row['view'] for row in delta['records'])
        for row, full in zip(delta['records'], expected):
            restored = {**row, 'view': {**row['view'], 'search': ' '.join([row['view']['summary'], row['view']['json'], row['connection']])}}
            assert restored == full
    finally: journal.close()


@pytest.mark.parametrize('encoding', [None, 'gzip'])
def test_http_events_resume_without_repeating_status_or_unchanged_projection(hosts, encoding):
    host = hosts(Source())
    journal = host.gateway.journal
    journal.event('one', {}, 'connected')
    journal.flush()
    before = json.loads(host.http()[1])
    monitor = http.client.HTTPConnection('127.0.0.1', host.gateway.panel_port, timeout=5)
    try:
        headers = {'Accept-Encoding': encoding} if encoding else {}
        monitor.request('GET', f'/api/events?after={before["cursor"]}', headers=headers)
        response = monitor.getresponse()
        assert response.status == 200
        assert response.getheader('Content-Encoding') == encoding
        stream = EventStream(response)
        initial = stream.read()
        assert initial['records'] == [] and initial['replace_connections']
        assert [p['replace'] for p in initial['connections']] == before['connections']
        assert initial['status'] == before['status']
        journal.event('one', {}, 'backend_unavailable', code='BACKEND_UNAVAILABLE', path='127.0.0.1:1', message='测试')
        journal.flush()
        event = stream.read()
        assert event['connections'] == [] and 'status' not in event
        assert [r['seq'] for r in event['records']] == [before['cursor'] + 1]
        traffic(journal, {'type': 'request', 'episode': 2, 'time': 30, 'extra': '中文\ud800'})
        journal.flush()
        event = stream.read()
        assert event['connections'] == [{'id': 'one', 'set': {'episode': 2, 'time': 30, 'tick': '1/2'}}]
        assert json.loads(event['records'][0]['view']['json'])['extra'] == '中文\ud800'
        assert 'status' not in event
    finally: monitor.close()
    resumed = http.client.HTTPConnection('127.0.0.1', host.gateway.panel_port, timeout=5)
    try:
        resumed.request('GET', '/api/events?after=0', headers={**headers, 'Last-Event-ID': str(event['cursor'])})
        update = EventStream(resumed.getresponse()).read()
        assert update['records'] == [] and update['replace_connections']
        assert [p['replace'] for p in update['connections']] == json.loads(host.http()[1])['connections']
    finally: resumed.close()


def test_replay_api_returns_only_projection_and_does_not_change_export(hosts, exported):
    host = hosts(Source(kind='python', scene=str(exported)))
    with host.client() as (sock, stream):
        stream.readline(); sock.sendall(b'{"type":"close"}\n'); assert stream.read() == b''
    host.idle()
    original = host.http('/api/record')[1]
    # Whitespace and CRLF belong to the browser's File; no echo or re-encoding.
    uploaded = '\r\n'.join(' ' + line + ' ' for line in original.decode().splitlines()) + '\r\n'
    status, body = host.http('/api/replay', uploaded, 'application/x-ndjson')
    result = json.loads(body)
    assert status == 200 and set(result) == {'replay'}
    assert result['replay'] == replay(uploaded)
    assert host.http('/api/record')[1] == original


def test_shutdown_during_monitor_batch_closes_stream_without_thread_error(monkeypatch, capsys):
    entered, release = threading.Event(), threading.Event()
    original_sleep = time.sleep
    def paused(seconds):
        if seconds > 0.3:
            entered.set()
            assert release.wait(5)
        else: original_sleep(seconds)
    monkeypatch.setattr(time, 'sleep', paused)
    host = Host(Source())
    monitor = http.client.HTTPConnection('127.0.0.1', host.gateway.panel_port, timeout=5)
    closed = False
    try:
        monitor.request('GET', '/api/events')
        response = monitor.getresponse()
        EventStream(response).read()
        for _ in range(32): host.gateway.journal.event('one', {}, 'connected')
        assert entered.wait(5)
        host.close(); closed = True
        release.set()
        assert response.read() == b''
        assert 'Traceback' not in capsys.readouterr().err
    finally:
        release.set(); monitor.close()
        if not closed: host.close()
