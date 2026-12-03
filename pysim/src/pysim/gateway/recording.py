"""Asynchronous panel journal (record v2) and the projection shared by live view and offline replay.

A session is one accepted simulation link. Rows carry where a line came from (kernel, external program,
panel control or manual input) and what the panel did with it (forwarded, unforwarded, absorbed, sent).
"""
from base64 import b64decode, b64encode
from collections import deque
from copy import deepcopy
from datetime import datetime, timezone
from fractions import Fraction
import json
import queue
import sys
import threading
from ..protocol import decode_client_line
from .i18n import text, joined, render, explain

RECORD_FORMAT, RECORD_VERSION = 'sim-gateway-record', 2
ORIGINS = {'kernel': 'Simulation → panel', 'external': 'External → panel', 'panel': 'Panel → simulation', 'manual': 'Manual → simulation', 'transfer': 'Panel → external'}
STATUSES = {'forwarded': 'Forwarded', 'unforwarded': 'Not forwarded', 'absorbed': 'Absorbed', 'sent': 'Sent'}
LIFECYCLE = {'ready', 'sim_attached', 'sim_rejected', 'sim_detached', 'external_connected', 'external_rejected', 'external_disconnected',
             'hello_sent', 'mode_changed', 'pysim_started', 'pysim_exited', 'pysim_rejected', 'record_error', 'io_error',
             'port_changed', 'port_saved', 'port_bind_error', 'port_save_error', 'config_warning'}
REQUEST_MARKS = {'pending': 'Current pending request', 'expired': 'Expired', '': ''}
PORT_EVENT_FIELDS = {'port_changed': ('port', 'previous_port'), 'port_saved': ('port',),
                     'port_bind_error': ('port',), 'port_save_error': ('port',), 'config_warning': ()}


def json_line(value):
    return json.dumps(value, ensure_ascii=True, allow_nan=False, separators=(',', ':')) + '\n'


def timestamp():
    return datetime.now(timezone.utc).isoformat(timespec='microseconds')


def error_summary(code, message, *, file='', path=''):
    return ' · '.join(part for part in (code, file, path, message) if part)


def parse_message(raw):
    """Inspect JSON only; protocol acceptance remains entirely with the kernel."""
    try:
        message = json.loads(raw.decode('utf-8'))
        json.dumps(message, allow_nan=False)
        return message, ''
    except (UnicodeError, ValueError, RecursionError) as issue:
        return None, str(issue)


def parse_external(raw):
    message, issue = decode_client_line(raw)
    return message, issue['message'] if issue else ''


def _summary(view, message):
    view['summary'] = render(message)
    if isinstance(message, dict): view['text'] = message
    else: view.pop('text', None)


class Projection:
    def __init__(self):
        self.sessions = {}

    def apply(self, row, line=None):
        key = row['session']
        if key not in self.sessions:
            self.sessions[key] = {'id': key, 'status': 'Attached' if key else 'Panel', 'protocol': '', 'scene': '', 'episode': 0, 'time': 0, 'tick': '0',
                                  'units': 60, 'names': {}, 'agents': {}, 'replies': deque(maxlen=200), 'events': deque(maxlen=500), 'signals': {},
                                  'expected_close': False, 'prefix': [], 'state_rows': {}, 'active': bool(key)}
        context = self.sessions[key]
        kind = row['kind']
        view = {'type': kind, 'summary': row.get('message', kind), 'level': 'info', 'json': '', 'origin': 'Panel event', 'status': ''}
        _summary(view, explain(view['summary']))
        if kind == 'sim_attached':
            context['prefix'].append(row)
        elif kind in ('sim_rejected', 'external_rejected', 'config_warning'):
            view['level'] = 'warning'
        elif kind in ('pysim_rejected', 'record_error', 'io_error', 'port_bind_error', 'port_save_error'):
            view['level'] = 'error'
            _summary(view, joined([part for part in [row['code'], row.get('file', ''), row.get('path', ''), explain(row['message'])] if part]))
        elif kind == 'pysim_exited' and row.get('code') != 0:
            view['level'] = 'error'
        elif kind == 'sim_detached':
            context['state_rows']['status'] = row
            context['active'] = False
            context['status'] = 'Disconnected'
            if not context['expected_close']:
                view['level'] = 'warning'
                _summary(view, text('Unexpected disconnect · %s', explain(row['message'])))
        elif kind == 'line':
            view.update(origin=ORIGINS[row['origin']], status=STATUSES[row['status']])
            if line is None:
                raw = b64decode(row['raw_b64'])
                message, issue = parse_external(raw) if row['origin'] == 'external' else parse_message(raw)
            else:
                raw, message, issue = line
            view['json'] = raw.decode('utf-8', errors='replace')
            if issue:
                view.update(type='unparseable', level='error')
                _summary(view, text('Unparseable line · %s', issue))
            else:
                # The page expands this text only when details are selected. Keep Python's number
                # spelling and key order so browser parsing cannot round int64 or reorder keys.
                view['json'] = json.dumps(message, ensure_ascii=False, separators=(',', ':'))
                if isinstance(message, dict):
                    try:
                        if row['origin'] == 'transfer':
                            view['type'] = message.get('type', 'json') if isinstance(message.get('type'), str) else 'json'
                        else:
                            self._message(context, row, message, view)
                    except (KeyError, TypeError, ValueError) as issue:
                        view.update(type='json', level='warning')
                        _summary(view, text('Cannot display JSON structure · %s', str(issue)))
                else:
                    view['type'] = 'json'
                    _summary(view, text('JSON value'))
            if row['origin'] == 'transfer':
                mark = REQUEST_MARKS[row['mark']] or 'No mark'
                confirmed = 'Confirmed' if row['confirmed'] else 'Not confirmed'
                _summary(view, text('Manual transfer %s · source #%s · %s · %s · target %s', view['type'], row['source_seq'], text(mark), text(confirmed), row['external']))
            if 'preflight' in row:
                note = row['preflight']
                view['level'] = 'warning'
                _summary(view, text('Predicted rejection · %s · %s · %s', note['code'], note['message'], view.get('text', view['summary'])))
            if row['status'] == 'absorbed':
                _summary(view, text('Absorbed duplicate start · %s', view.get('text', view['summary'])))
            if row['partial']:
                view['level'] = 'warning'
                _summary(view, text('Incomplete line at disconnect · %s', view.get('text', view['summary'])))
        return view

    def _message(self, context, row, message, view):
        kind = message.get('type', 'json')
        view.update(type=kind if isinstance(kind, str) else 'json', summary=str(kind))
        view.pop('text', None)
        if row['origin'] != 'kernel':
            reached = row['status'] in ('forwarded', 'sent')
            if kind == 'close' and reached:
                context['expected_close'] = True
                context['state_rows']['closing'] = row
            if kind == 'actions' and isinstance(message.get('actions'), dict):
                labels = []
                for actor, action in message['actions'].items():
                    name = context['names'].get(actor, actor)
                    if reached:
                        context['replies'].append({'character': actor, 'name': name, 'action': action, 'source': 'Manual' if row['origin'] == 'manual' else 'External program',
                                                   'tick': context['tick'], 'episode': context['episode'], '_record': row, '_clock': context['state_rows'].get('clock')})
                    labels.append(f'{name} → {action}')
                _summary(view, text('Actions · %s', ', '.join(labels)))
            elif kind == 'start' and isinstance(message.get('world_state'), bool):
                view['summary'] = f"start · world_state={'true' if message['world_state'] else 'false'}"
            return
        if kind == 'hello' and isinstance(message.get('scene'), dict):
            scene = message['scene']
            context.update(protocol=str(message.get('version', '')), scene=scene.get('name', ''), units=message.get('units_per_tick', 60))
            context['prefix'] = [item for item in context['prefix'] if item['kind'] == 'sim_attached'][:1] + [row]
            for node in scene.get('nodes', []):
                if not isinstance(node, dict) or not isinstance(node.get('properties'), dict): continue
                props, id = node['properties'], node.get('id', '')
                context['names'][id] = props.get('name', id)
                if node.get('type') == 'signalFormatOut':
                    context['signals'][id] = {'id': id, 'name': props.get('name', id),
                                             'fields': [field['key'] for field in props.get('fields', []) if isinstance(field, dict) and isinstance(field.get('key'), str)], 'rows': deque(maxlen=200)}
            _summary(view, text('hello · %s · protocol v%s', context['scene'], context['protocol']))
        elif kind == 'error':
            view.update(level='error', summary=f"{message.get('code', '')} · {message.get('message', '')}")
        elif kind in ('request', 'ended'):
            context['state_rows']['clock'] = row
            if kind == 'request':
                context['expected_close'] = False
                context['state_rows'].pop('closing', None)
            context['episode'] = message.get('episode', context['episode'])
            context['time'] = message.get('time', context['time'])
            context['tick'] = self._tick(context, context['time'])
            _summary(view, text('%s · episode %s · tick %s', kind, context['episode'], context['tick']))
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
        for context in self.sessions.values():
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
        context = self.sessions[id]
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
        self._sessions = {}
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
    def _session(cls, before, after):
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
        if replace: self._sessions.clear()
        removed = snapshot['removed']
        for id in removed: self._sessions.pop(id, None)
        patches = []
        for context in snapshot['sessions']:
            patch = self._session(self._sessions.get(context['id']), context)
            if len(patch) > 1: patches.append(patch)
            self._sessions[context['id']] = context
        self._initial = False
        return {**snapshot, 'sessions': patches, 'delta': True, 'replace_sessions': replace}


class Journal:
    """Only this worker projects rows or waits for the recording filesystem."""
    def __init__(self, path=None, limit=2000):
        self.path = path
        self._file = open(path, 'a', encoding='utf-8') if path else None
        self._queue = queue.SimpleQueue()
        self._condition = threading.Condition()
        self._rows = deque(maxlen=limit)
        self._request = None
        self._projection = Projection()
        self._revisions = {}
        self._removed = deque(maxlen=limit)
        self._seq = 0
        self._thread = threading.Thread(target=self._work, name='panel-journal', daemon=True)
        self._thread.start()

    def event(self, session, kind, **fields):
        self._queue.put(({'timestamp': timestamp(), 'session': session, 'kind': kind, **fields}, None))

    def line(self, session, origin, status, raw, parsed, partial=False, **fields):
        """parsed is the (message, issue) pair the hub already decoded for routing."""
        row = {'timestamp': timestamp(), 'session': session, 'kind': 'line', 'origin': origin, 'status': status,
               'raw_b64': b64encode(raw).decode('ascii'), 'partial': partial, **fields}
        self._queue.put((row, (raw, *parsed)))

    def flush(self):
        ready = threading.Event()
        self._queue.put(('flush', ready))
        if not ready.wait(10): raise TimeoutError('Recording thread did not finish writing')

    def close(self):
        self._queue.put(('stop', None))
        self._thread.join(10)
        if self._thread.is_alive(): raise TimeoutError('Recording thread did not stop')

    def _work(self):
        while True:
            row, line = self._queue.get()
            if row == 'stop':
                if self._file: self._file.close()
                return
            if row == 'flush': line.set()
            else: self._append(row, line)

    def _append(self, row, line=None):
        number = self._seq + 1
        row = {'format': RECORD_FORMAT, 'version': RECORD_VERSION, 'seq': number, **row}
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
            self._revisions[row['session']] = number
            evicted = self._rows[0]['session'] if len(self._rows) == self._rows.maxlen else None
            display = {**row, 'view': view}
            self._rows.append(display)
            if 'kernel_line' in row and view['type'] == 'request':
                self._request = display
            elif self._request and row['session'] == self._request['session'] and (row['kind'] == 'sim_detached' or ('kernel_line' in row and view['type'] == 'ended')):
                self._request = None
            if evicted is not None and evicted != row['session'] and not any(item['session'] == evicted for item in self._rows):
                context = self._projection.sessions[evicted]
                if not context['active']:
                    del self._projection.sessions[evicted]
                    del self._revisions[evicted]
                    self._removed.append((number, evicted))
            self._condition.notify_all()
        if failure:
            print(f'RECORD_IO · {self.path} · {failure}', file=sys.stderr, flush=True)
            self._append({'timestamp': timestamp(), 'session': row['session'], 'kind': 'record_error', 'code': 'RECORD_IO', 'file': str(self.path), 'message': failure})

    def kernel_record(self, session, seq):
        with self._condition:
            for row in self._rows:
                if row['seq'] == seq and row['session'] == session and 'kernel_line' in row:
                    return row
            if self._request and self._request['seq'] == seq and self._request['session'] == session:
                return self._request
            if session in self._projection.sessions:
                return next((row for row in self._projection.retained_rows(session)
                             if row['seq'] == seq and 'kernel_line' in row), None)
            return None

    def _pinned(self):
        if self._request and self._request['seq'] < self._rows[0]['seq']:
            return deepcopy(self._request)
        return None

    def snapshot(self, after=0):
        with self._condition:
            reset = bool(self._rows and after < self._rows[0]['seq'] - 1)
            return {'cursor': self._seq, 'reset': reset, 'records': deepcopy([row for row in self._rows if reset or row['seq'] > after]), 'sessions': self._projection.snapshot(), 'pinned': self._pinned()}

    def changes(self, after=0, *, all_sessions=False):
        with self._condition:
            reset = bool(self._rows and after < self._rows[0]['seq'] - 1)
            ids = None if reset or all_sessions else {id for id, revision in self._revisions.items() if revision > after}
            return {'cursor': self._seq, 'reset': reset,
                    'records': deepcopy([row for row in self._rows if reset or row['seq'] > after]),
                    'sessions': self._projection.snapshot(ids), 'pinned': self._pinned(),
                    'removed': [id for revision, id in self._removed if revision > after]}

    def wait(self, after, timeout=10):
        with self._condition:
            self._condition.wait_for(lambda: self._seq > after, timeout)
            return self._seq

    def export(self):
        with self._condition:
            rows = [{key: value for key, value in row.items() if key != 'view'} for row in self._rows]
            ids = {row['seq'] for row in rows}
            for id in set(self._projection.sessions):
                for row in self._projection.retained_rows(id):
                    if row['seq'] not in ids:
                        rows.append(row)
                        ids.add(row['seq'])
            return ''.join(json_line(row) for row in sorted(rows, key=lambda row: row['seq']))


def _check_phase_two(row):
    kind = row['kind']
    if 'kernel_line' in row:
        if (kind != 'line' or row['origin'] != 'kernel' or row['partial']
                or type(row['kernel_line']) is not int or row['kernel_line'] < 1):
            raise ValueError('Invalid kernel message number')
    if 'preflight' in row:
        note = row['preflight']
        if (kind != 'line' or row['origin'] != 'external' or row['status'] != 'forwarded' or row['partial']
                or type(note) is not dict or set(note) != {'code', 'message'}
                or not all(type(value) is str and value for value in note.values())):
            raise ValueError('Invalid preflight annotation')
    if kind == 'line' and row['origin'] == 'transfer':
        if (row['status'] != 'sent' or row['partial'] or not row['session']
                or type(row['source_seq']) is not int or not 0 < row['source_seq'] < row['seq']
                or row['mark'] not in REQUEST_MARKS or type(row['confirmed']) is not bool
                or (row['mark'] == 'expired' and not row['confirmed'])
                or type(row['external']) is not str or not row['external']):
            raise ValueError('Invalid manual transfer record')
    if kind in PORT_EVENT_FIELDS:
        if type(row['message']) is not str or not row['message']:
            raise ValueError('Invalid port or settings event message')
        for key in PORT_EVENT_FIELDS[kind]:
            if type(row[key]) is not int or not 1 <= row[key] <= 65535:
                raise ValueError('Invalid event port')
        if kind not in ('port_changed', 'port_saved') and not all(type(row[key]) is str and row[key] for key in ('code', 'path')):
            raise ValueError('Invalid port or settings event diagnostic')


def replay(text):
    """File input boundary. Never trusts saved presentation data or alters live state."""
    projection, rows = Projection(), []
    for line_number, line in enumerate(text.splitlines(), 1):
        try:
            row = json.loads(line)
            if not isinstance(row, dict) or row['format'] != RECORD_FORMAT or type(row['version']) is not int or row['version'] != RECORD_VERSION:
                raise ValueError(f'Only {RECORD_FORMAT} version {RECORD_VERSION} recordings are supported')
            if type(row['seq']) is not int or not isinstance(row['timestamp'], str) or not isinstance(row['session'], str) or not isinstance(row['kind'], str): raise ValueError('Invalid recording field types')
            if row['kind'] == 'line':
                if row['origin'] not in ORIGINS or row['status'] not in STATUSES or type(row['partial']) is not bool: raise ValueError('Invalid line origin, forwarding status or completion status')
                b64decode(row['raw_b64'], validate=True)
            elif row['kind'] not in LIFECYCLE:
                raise ValueError('Unknown recording kind: ' + row['kind'])
            _check_phase_two(row)
            view = projection.apply(row)
        except (KeyError, TypeError, ValueError, UnicodeError, RecursionError) as issue:
            raise ValueError(f'Line {line_number}: {issue}') from issue
        rows.append({**row, 'view': view})
    if not rows: raise ValueError('Recording file is empty')
    return {'cursor': rows[-1]['seq'], 'reset': True, 'records': rows, 'sessions': projection.snapshot()}
