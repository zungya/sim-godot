"""Asynchronous wire journal and read-only projections shared by live and replay."""
from base64 import b64decode, b64encode
from collections import deque
from copy import deepcopy
from datetime import datetime, timezone
from fractions import Fraction
import json
import queue
import sys
import threading


def json_line(value):
    return json.dumps(value, ensure_ascii=True, allow_nan=False, separators=(',', ':')) + '\n'


def timestamp():
    return datetime.now(timezone.utc).isoformat(timespec='microseconds')


def error_summary(code, message, *, file='', path=''):
    return ' · '.join(part for part in (code, file, path, message) if part)


def parse_message(raw):
    """Inspect JSON only; protocol acceptance remains entirely with the backend."""
    try:
        message = json.loads(raw.decode('utf-8'))
        json.dumps(message, allow_nan=False)
        return message, ''
    except (UnicodeError, ValueError, RecursionError) as issue:
        return None, str(issue)


class Projection:
    def __init__(self):
        self.connections = {}

    def apply(self, row, line=None):
        key = row['connection']
        if key not in self.connections:
            self.connections[key] = {'id': key, 'source': row['source'], 'status': '已连接',
                                     'protocol': '', 'scene': '', 'episode': 0, 'time': 0, 'tick': '0',
                                     'units': 60, 'names': {}, 'agents': {}, 'replies': deque(maxlen=200),
                                     'events': deque(maxlen=500), 'signals': {}, 'expected_close': False,
                                     'prefix': [], 'state_rows': {}, 'active': True}
        context = self.connections[key]
        view = {'type': row['kind'], 'summary': row.get('message', row['kind']), 'level': 'info', 'json': ''}
        if row['kind'] == 'connected':
            context['prefix'].append(row)
        elif row['kind'] in ('scene_error', 'backend_unavailable', 'record_error', 'io_error'):
            view.update(level='error', summary=error_summary(row['code'], row['message'], file=row.get('file', ''), path=row.get('path', '')))
        elif row['kind'] == 'disconnected':
            context['state_rows']['status'] = row
            context['active'] = False
            context['status'] = '已断开'
            view['summary'] = row['message']
            if not context['expected_close']:
                view.update(level='warning', summary='意外断开 · ' + row['message'])
        elif row['kind'] == 'line':
            if line is None:
                raw = b64decode(row['raw_b64'])
                message, issue = parse_message(raw)
            else:
                raw, message, issue = line
            view['json'] = raw.decode('utf-8', errors='replace')
            if issue:
                view.update(type='unparseable', level='error', summary='无法解析的行 · ' + issue)
            else:
                view['json'] = json.dumps(message, ensure_ascii=False, indent=2)
                if isinstance(message, dict):
                    try:
                        self._message(context, row, message, view)
                    except (KeyError, TypeError, ValueError) as issue:
                        view.update(type='json', level='warning', summary='JSON 结构无法展示 · ' + str(issue))
                else:
                    view.update(type='json', summary='JSON 值')
            if row['partial']:
                view.update(level='warning', summary='断开时未完成的行 · ' + view['summary'])
        view['search'] = ' '.join([view['summary'], view['json'], key])
        return view

    def _message(self, context, row, message, view):
        kind = message.get('type', 'json')
        view.update(type=kind if isinstance(kind, str) else 'json', summary=str(kind))
        if row['direction'] == 'client':
            if kind == 'close':
                context['expected_close'] = True
                context['state_rows']['closing'] = row
            if kind == 'actions' and isinstance(message.get('actions'), dict):
                labels = []
                for actor, action in message['actions'].items():
                    name = context['names'].get(actor, actor)
                    context['replies'].append({'character': actor, 'name': name, 'action': action, 'tick': context['tick'], 'episode': context['episode'], '_record': row, '_clock': context['state_rows'].get('clock')})
                    labels.append(f'{name} → {action}')
                view['summary'] = '动作 · ' + ', '.join(labels)
            return
        if kind == 'hello' and isinstance(message.get('scene'), dict):
            scene = message['scene']
            context.update(protocol=str(message.get('version', '')), scene=scene.get('name', ''), units=message.get('units_per_tick', 60))
            context['prefix'] = [item for item in context['prefix'] if item['kind'] == 'connected'][:1] + [row]
            for node in scene.get('nodes', []):
                if not isinstance(node, dict) or not isinstance(node.get('properties'), dict): continue
                props, id = node['properties'], node.get('id', '')
                context['names'][id] = props.get('name', id)
                if node.get('type') == 'signalFormatOut':
                    context['signals'][id] = {'id': id, 'name': props.get('name', id),
                                             'fields': [field['key'] for field in props.get('fields', []) if isinstance(field, dict) and isinstance(field.get('key'), str)], 'rows': deque(maxlen=200)}
            view['summary'] = f"hello · {context['scene']} · 协议 v{context['protocol']}"
        elif kind == 'error':
            view.update(level='warning' if message.get('code') == 'busy' else 'error', summary=f"{message.get('code', '')} · {message.get('message', '')}")
            if message.get('code') == 'busy':
                context['expected_close'] = True
                context['state_rows']['closing'] = row
        elif kind in ('request', 'ended'):
            context['state_rows']['clock'] = row
            if kind == 'request':
                context['expected_close'] = False
                context['state_rows'].pop('closing', None)
            context['episode'] = message.get('episode', context['episode'])
            context['time'] = message.get('time', context['time'])
            context['tick'] = self._tick(context, context['time'])
            view['summary'] = f"{kind} · 回合 {context['episode']} · tick {context['tick']}"
            if kind == 'ended':
                context['expected_close'] = True
                context['state_rows']['closing'] = row
        for agent in message.get('agents', []) if isinstance(message.get('agents'), list) else []:
            if isinstance(agent, dict) and 'character' in agent and isinstance(agent.get('observation'), dict):
                id = agent['character']
                context['state_rows']['agent:' + id] = row
                context['agents'][id] = {'character': id, 'name': context['names'].get(id, id), 'observation': agent['observation']}
        world = message.get('world', {})
        for index, event in enumerate(world.get('events', []) if isinstance(world, dict) and isinstance(world.get('events', []), list) else []):
            if not isinstance(event, dict): continue
            tick = self._tick(context, event.get('time', 0))
            labels = {field: context['names'].get(event[field], event[field]) for field in ('actor', 'source', 'rule', 'by', 'target') if isinstance(event.get(field), str)}
            context['events'].append({'id': f'{row["seq"]}:{index}', 'episode': context['episode'], 'tick': tick, 'event': event, 'labels': labels, '_record': row})
            if event.get('kind') == 'signal' and event.get('source') in context['signals']:
                channel = context['signals'][event['source']]
                fields = {field['key']: field['value'] for field in event.get('fields', []) if isinstance(field, dict) and isinstance(field.get('key'), str) and 'value' in field}
                channel['rows'].append({'episode': context['episode'], 'tick': tick, 'actor': labels.get('actor', ''), 'rule': labels.get('rule', ''), 'values': [fields.get(key, '—') for key in channel['fields']], '_record': row})

    @staticmethod
    def _tick(context, value):
        if type(value) is int and type(context['units']) is int and context['units'] > 0:
            return str(Fraction(value, context['units']))
        return str(value)

    def snapshot(self, ids=None):
        result = []
        for context in self.connections.values():
            if not context['id'] or (ids is not None and context['id'] not in ids): continue
            item = {key: deepcopy(value) for key, value in context.items() if key not in ('names', 'prefix', 'state_rows', 'expected_close', 'active', 'signals', 'events', 'replies')}
            item['events'] = self._visible(context['events'])
            item['replies'] = self._visible(context['replies'])
            item['signals'] = deepcopy([{**channel, 'rows': self._visible(channel['rows'])} for channel in context['signals'].values()])
            result.append(item)
        return result

    @staticmethod
    def _visible(rows):
        return deepcopy([{key: value for key, value in row.items() if not key.startswith('_')} for row in rows])

    def retained_rows(self, id):
        """Keep actual source records for the bounded view, never synthetic messages."""
        context = self.connections[id]
        yield from context['prefix']
        yield from context['state_rows'].values()
        for item in (*context['events'], *context['replies']):
            yield item['_record']
            if item.get('_clock') is not None: yield item['_clock']
        for channel in context['signals'].values():
            for item in channel['rows']: yield item['_record']


class StreamUpdates:
    """Encode owned snapshots for one subscriber; Projection and /api/state stay full."""
    def __init__(self):
        self._connections = {}
        self._initial = True

    @staticmethod
    def _tail(before, after):
        # Bounded lists retain a suffix of their previous contents, in order.
        for drop in range(len(before) + 1):
            overlap = len(before) - drop
            if before[drop:] == after[:overlap]:
                return {'drop': drop, 'append': after[overlap:]}

    @classmethod
    def _channel(cls, before, after):
        if before is None: return {'id': after['id'], 'replace': after}
        patch = {'id': after['id']}
        fields = {key: value for key, value in after.items() if key != 'rows' and value != before[key]}
        if fields: patch['set'] = fields
        if before['rows'] != after['rows']: patch['rows'] = cls._tail(before['rows'], after['rows'])
        return patch

    @classmethod
    def _connection(cls, before, after):
        if before is None: return {'id': after['id'], 'replace': after}
        patch = {'id': after['id']}
        fields = {key: value for key, value in after.items() if key not in ('agents', 'replies', 'events', 'signals') and value != before[key]}
        if fields: patch['set'] = fields
        agents = {key: value for key, value in after['agents'].items() if value != before['agents'].get(key)}
        if agents: patch['agents'] = agents
        for key in ('replies', 'events'):
            if before[key] != after[key]: patch[key] = cls._tail(before[key], after[key])
        channels = {channel['id']: channel for channel in before['signals']}
        changed = [cls._channel(channels.get(channel['id']), channel) for channel in after['signals'] if channel != channels.get(channel['id'])]
        if changed: patch['signals'] = changed
        return patch

    def apply(self, snapshot):
        replace = self._initial or snapshot['reset']
        if replace: self._connections.clear()
        removed = snapshot['removed']
        for id in removed: self._connections.pop(id, None)
        patches = []
        for context in snapshot['connections']:
            patch = self._connection(self._connections.get(context['id']), context)
            if len(patch) > 1: patches.append(patch)
            self._connections[context['id']] = context
        self._initial = False
        # Search text is a concatenation of these exact strings, not another parse.
        records = [{**row, 'view': {key: value for key, value in row['view'].items() if key != 'search'}} for row in snapshot['records']]
        return {**snapshot, 'records': records, 'connections': patches, 'delta': True, 'replace_connections': replace}


class Journal:
    """Only this worker parses traffic or waits for the recording filesystem."""
    def __init__(self, path=None, limit=2000):
        self.path = path
        self._file = open(path, 'a', encoding='utf-8') if path else None
        self._queue = queue.SimpleQueue()
        self._condition = threading.Condition()
        self._rows = deque(maxlen=limit)
        self._projection = Projection()
        self._revisions = {}
        self._removed = deque(maxlen=limit)
        self._buffers = {}
        self._seq = 0
        self._thread = threading.Thread(target=self._work, name='signal-journal', daemon=True)
        self._thread.start()

    def event(self, connection, source, kind, **fields):
        self._queue.put(('event', {'timestamp': timestamp(), 'connection': connection, 'source': source, 'kind': kind, **fields}))

    def traffic(self, connection, source, direction, raw):
        self._queue.put(('traffic', (timestamp(), connection, source, direction, raw)))

    def finish(self, connection, source, message):
        self._queue.put(('finish', (timestamp(), connection, source, message)))

    def flush(self):
        ready = threading.Event()
        self._queue.put(('flush', ready))
        if not ready.wait(10): raise TimeoutError('记录线程未完成写入')

    def close(self):
        self._queue.put(('stop', None))
        self._thread.join(10)
        if self._thread.is_alive(): raise TimeoutError('记录线程未停止')

    def _work(self):
        while True:
            kind, value = self._queue.get()
            if kind == 'stop':
                if self._file: self._file.close()
                return
            if kind == 'flush':
                value.set()
            elif kind == 'event':
                self._append(value)
            elif kind == 'traffic':
                stamp, connection, source, direction, data = value
                key = (connection, direction)
                pending = self._buffers.pop(key, b'') + data
                while b'\n' in pending:
                    raw, pending = pending.split(b'\n', 1)
                    self._line(stamp, connection, source, direction, raw + b'\n', False)
                if pending: self._buffers[key] = pending
            elif kind == 'finish':
                stamp, connection, source, message = value
                for direction in ('client', 'server'):
                    pending = self._buffers.pop((connection, direction), b'')
                    if pending: self._line(stamp, connection, source, direction, pending, True)
                self._append({'timestamp': stamp, 'connection': connection, 'source': source, 'kind': 'disconnected', 'message': message})

    def _line(self, stamp, connection, source, direction, raw, partial):
        row = {'timestamp': stamp, 'connection': connection, 'source': source, 'kind': 'line', 'direction': direction, 'raw_b64': b64encode(raw).decode('ascii'), 'partial': partial}
        message, issue = parse_message(raw)
        self._append(row, (raw, message, issue))
        if direction == 'server' and isinstance(message, dict) and message.get('type') == 'error' and message.get('code') == 'busy':
            self._append({'timestamp': stamp, 'connection': connection, 'source': source, 'kind': 'busy', 'message': '已有客户端连接。'})

    def _append(self, row, line=None):
        number = self._seq + 1
        row = {'format': 'sim-gateway-record', 'version': 1, 'seq': number, **row}
        failure = None
        if self._file:
            try:
                self._file.write(json_line(row))
                self._file.flush()
            except OSError as issue:
                failure = str(issue)
                try: self._file.close()
                except OSError: pass
                self._file = None
        with self._condition:
            view = self._projection.apply(row, line)
            self._seq = number
            self._revisions[row['connection']] = number
            evicted = self._rows[0]['connection'] if len(self._rows) == self._rows.maxlen else None
            self._rows.append({**row, 'view': view})
            if evicted is not None and evicted != row['connection'] and not any(item['connection'] == evicted for item in self._rows):
                context = self._projection.connections[evicted]
                if not context['active']:
                    del self._projection.connections[evicted]
                    del self._revisions[evicted]
                    self._removed.append((number, evicted))
            self._condition.notify_all()
        if failure:
            print(f'RECORD_IO · {self.path} · {failure}', file=sys.stderr, flush=True)
            self._append({'timestamp': timestamp(), 'connection': row['connection'], 'source': row['source'], 'kind': 'record_error', 'code': 'RECORD_IO', 'file': str(self.path), 'message': failure})

    def snapshot(self, after=0):
        with self._condition:
            reset = bool(self._rows and after < self._rows[0]['seq'] - 1)
            return {'cursor': self._seq, 'reset': reset, 'records': deepcopy([row for row in self._rows if reset or row['seq'] > after]), 'connections': self._projection.snapshot()}

    def changes(self, after=0, *, all_connections=False):
        with self._condition:
            reset = bool(self._rows and after < self._rows[0]['seq'] - 1)
            ids = None if reset or all_connections else {id for id, revision in self._revisions.items() if revision > after}
            return {'cursor': self._seq, 'reset': reset,
                    'records': deepcopy([row for row in self._rows if reset or row['seq'] > after]),
                    'connections': self._projection.snapshot(ids),
                    'removed': [id for revision, id in self._removed if revision > after]}

    def wait(self, after, timeout=10):
        with self._condition:
            self._condition.wait_for(lambda: self._seq > after, timeout)
            return self._seq

    def export(self):
        with self._condition:
            rows = [{key: value for key, value in row.items() if key != 'view'} for row in self._rows]
            ids = {row['seq'] for row in rows}
            represented = set(self._projection.connections)
            for id in represented:
                for row in self._projection.retained_rows(id):
                    if row['seq'] not in ids:
                        rows.append(row)
                        ids.add(row['seq'])
            return ''.join(json_line(row) for row in sorted(rows, key=lambda row: row['seq']))


def replay(text):
    """File input boundary. Never trusts saved presentation data or alters live state."""
    projection, rows = Projection(), []
    for line_number, line in enumerate(text.splitlines(), 1):
        try:
            row = json.loads(line)
            if not isinstance(row, dict) or row['format'] != 'sim-gateway-record' or type(row['version']) is not int or row['version'] != 1: raise ValueError('不支持的记录格式或版本')
            if type(row['seq']) is not int or not isinstance(row['timestamp'], str) or not isinstance(row['connection'], str) or not isinstance(row['source'], dict) or not isinstance(row['kind'], str): raise ValueError('记录字段类型错误')
            if row['kind'] == 'line':
                if row['direction'] not in ('client', 'server') or type(row['partial']) is not bool: raise ValueError('行的方向或完成状态无效')
                b64decode(row['raw_b64'], validate=True)
            view = projection.apply(row)
        except (KeyError, TypeError, ValueError, UnicodeError, RecursionError) as issue:
            raise ValueError(f'第 {line_number} 行：{issue}') from issue
        rows.append({**row, 'view': view})
    if not rows: raise ValueError('记录文件为空')
    return {'cursor': rows[-1]['seq'], 'reset': True, 'records': rows, 'connections': projection.snapshot()}
