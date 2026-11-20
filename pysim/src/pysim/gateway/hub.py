"""Panel session rules without sockets: routing, start absorption, controls and the manual form.

The kernel stays the only protocol authority. The hub records what it saw, decides whether a line is
forwarded, and offers controls; it never fabricates a v5 reply.
"""
from fractions import Fraction
import json
from ..protocol import ERROR_BUSY, client_message_error, encode, error
from .preflight import Preflight

MANUAL, EXTERNAL = 'manual', 'external'
MODES = (MANUAL, EXTERNAL)
MODE_LABELS = {MANUAL: '人工输入', EXTERNAL: '外部程序'}
LINK_ACCEPTED = (json.dumps({'type': 'link', 'status': 'accepted'}, separators=(',', ':')) + '\n').encode()
LINK_BUSY = (json.dumps({'type': 'link', 'status': 'busy', 'message': '面板已有仿真接入。'}, ensure_ascii=False, separators=(',', ':')) + '\n').encode()
EXTERNAL_BUSY = encode(error(ERROR_BUSY, '已有客户端连接。')).encode('utf-8')
FORWARDED, UNFORWARDED, ABSORBED, SENT = 'forwarded', 'unforwarded', 'absorbed', 'sent'
CONTROLS = ('start', 'end', 'reset', 'close')
REQUEST_CONFIRMATION = '这条 request 已过期。外部程序的回复会作用于内核当前待回复的请求（actions 不带请求编号）。'


class HubError(ValueError):
    """Panel input rejected at the form boundary; STATE_CODES depend on the session, not the input."""
    STATE_CODES = ('CONTROL_UNAVAILABLE', 'NOT_WAITING', 'MODE_EXTERNAL', 'TRANSFER_UNAVAILABLE', 'CONFIRM_REQUIRED')

    def __init__(self, code, path, message):
        self.code, self.path, self.message = code, path, message
        super().__init__(message)


def valid_start(message):
    """Exactly the kernel's own start shape, so a forwarded start that the kernel rejects is not counted."""
    return isinstance(message, dict) and message.get('type') == 'start' and client_message_error(message) is None


class Hub:
    def __init__(self, mode=MANUAL):
        if mode not in MODES: raise ValueError(mode)
        self.mode = mode
        self.sim = self.external = None
        self.hello = b''
        self.hello_sent = False
        self._clear_session()

    def _clear_session(self):
        self.scene = ''
        self.names = {}
        self.actors = set()
        self.preflight = Preflight()
        self.request_line = None
        self.units = 60
        self.started = self.ended = False
        self.episode = 0
        self.time = 0
        self.world_state = None
        self.pending = None
        self.answered = False
        self.rejection = ''

    # Simulation side
    def attach(self, sim, hello_raw, hello):
        """A newly accepted simulation; returns the hello for the waiting external program, if any."""
        self.sim, self.hello = sim, hello_raw
        self._clear_session()
        if isinstance(hello, dict) and isinstance(hello.get('scene'), dict):
            self.scene = str(hello['scene'].get('name', ''))
            self.units = hello.get('units_per_tick', 60)
            for node in hello['scene'].get('nodes', []):
                if isinstance(node, dict) and isinstance(node.get('properties'), dict):
                    self.names[node.get('id', '')] = node['properties'].get('name', node.get('id', ''))
                    if node.get('type') == 'character': self.actors.add(node['id'])
        if self.external is not None and not self.hello_sent:
            self.hello_sent = True
            return self.hello
        return b''

    def detach(self):
        """The simulation link ended; the external program connection is closed after it."""
        self.sim, self.hello = None, b''
        self._clear_session()
        return self.external is not None

    def kernel(self, message, line=None):
        """A v5 server line from the simulation; returns whether it goes to the external program."""
        if isinstance(message, dict):
            kind = message.get('type')
            self.preflight.received(message)
            if kind == 'request':
                self.request_line = line
                self.started, self.ended = True, False
                self.episode, self.time = message.get('episode', self.episode), message.get('time', self.time)
                self.pending, self.answered, self.rejection = message, False, ''
            elif kind == 'ended':
                self.ended = True
                self.episode, self.time = message.get('episode', self.episode), message.get('time', self.time)
                self.pending, self.answered, self.rejection = None, False, ''
                self.request_line = None
            elif kind == 'error' and self.answered:
                # Only the kernel decides; its error reopens the request for another answer.
                self.answered, self.rejection = False, f"{message.get('code', '')} · {message.get('message', '')}"
        return FORWARDED if self.mode == EXTERNAL and self.external is not None else UNFORWARDED

    # External program side
    def connect_external(self, external):
        """Returns (accepted, hello to send now)."""
        if self.external is not None: return False, b''
        self.external, self.hello_sent = external, False
        if self.sim is not None:
            self.hello_sent = True
            return True, self.hello
        return True, b''

    def disconnect_external(self, external):
        if self.external == external: self.external, self.hello_sent = None, False

    def external_line(self, message):
        return self.external_decision(message)[0]

    def external_decision(self, message, decode_issue=None):
        """Route, annotate and account for a complete line at arrival."""
        if self.sim is None or self.mode != EXTERNAL:
            return UNFORWARDED, None
        issue = decode_issue or client_message_error(message)
        if isinstance(message, dict) and message.get('type') == 'start' and self.started and not (issue and issue.get('field') == 'seed'):
            return ABSORBED, None
        predicted = self.preflight.check(message, issue, self.pending, self.actors)
        self.preflight.sent(None if issue else message['type'])
        if valid_start(message): self.started, self.world_state = True, message['world_state']
        if isinstance(message, dict) and message.get('type') == 'actions' and self.pending is not None: self.answered = True
        return FORWARDED, {key: predicted[key] for key in ('code', 'message')} if predicted else None

    def transfer_status(self):
        if self.mode != EXTERNAL: reason = '请先切换到外部程序模式。'
        elif self.sim is None: reason = '当前没有仿真接入。'
        elif self.external is None: reason = '当前没有外部程序连接。'
        else: reason = ''
        return {'reason': reason, 'request_line': self.request_line if self.preflight.waiting else None,
                'current_label': '当前待回复', 'previous_label': '已过期', 'confirmation': REQUEST_CONFIRMATION}

    def transfer(self, session, line, kind, confirmed, view='live'):
        if view != 'live':
            raise HubError('TRANSFER_UNAVAILABLE', 'view', '离线回放不能手动转发。')
        status = self.transfer_status()
        if status['reason']:
            raise HubError('TRANSFER_UNAVAILABLE', 'seq', status['reason'])
        if session != self.sim or line is None:
            raise HubError('TRANSFER_UNAVAILABLE', 'seq', '只能转发当前仿真接入中仍保留的完整内核消息。')
        mark = ''
        if kind == 'request':
            mark = 'pending' if line == status['request_line'] else 'expired'
            if mark == 'expired' and not confirmed:
                raise HubError('CONFIRM_REQUIRED', 'confirmed', REQUEST_CONFIRMATION)
        return mark

    # Panel side
    def set_mode(self, mode):
        if mode not in MODES: raise HubError('MODE_INVALID', 'mode', '模式必须是 manual 或 external。')
        changed = mode != self.mode
        self.mode = mode
        return changed

    def controls(self):
        attached = self.sim is not None
        return {'start': attached and not self.started, 'end': attached and self.started and not self.ended,
                'reset': attached and self.started, 'close': attached}

    def control(self, kind, world_state=True):
        if kind not in CONTROLS: raise HubError('CONTROL_INVALID', 'type', '控制必须是 start、end、reset 或 close。')
        if not self.controls()[kind]: raise HubError('CONTROL_UNAVAILABLE', 'type', f'当前不能{CONTROL_LABELS[kind]}。')
        message = {'type': kind}
        if kind == 'start':
            if type(world_state) is not bool: raise HubError('INPUT_INVALID', 'world_state', 'world_state 必须是布尔值。')
            message['world_state'] = world_state
            self.started, self.world_state = True, world_state
        self.preflight.sent(kind)
        return encode(message).encode('utf-8')

    def submit(self, actions):
        """Manual answer for the pending request; checked against that request so the form cannot drift."""
        if self.mode != MANUAL: raise HubError('MODE_EXTERNAL', 'mode', '外部程序模式下不能人工提交。')
        if self.pending is None or self.answered: raise HubError('NOT_WAITING', 'actions', '当前没有待回复的 request。')
        if type(actions) is not dict: raise HubError('INPUT_INVALID', 'actions', 'actions 必须是对象。')
        agents = {agent['character']: agent for agent in self.pending.get('agents', [])}
        if set(actions) != set(agents): raise HubError('MISSING_ACTIONS', 'actions', 'actions 必须恰好覆盖当前 request 的全部角色。')
        for id, action in actions.items():
            row = next((row for row in agents[id]['observation']['actions'] if row['name'] == action), None) if type(action) is str else None
            if row is None or not row['enabled']: raise HubError('ACTION_UNAVAILABLE', f'actions.{id}', f'「{self.names.get(id, id)}」不能选择动作：{action}')
        self.answered, self.rejection = True, ''
        self.preflight.sent('actions')
        return encode({'type': 'actions', 'actions': {agent: actions[agent] for agent in agents}}).encode('utf-8')

    def form(self):
        if self.pending is None: return None
        agents = []
        for agent in self.pending.get('agents', []):
            id = agent.get('character', '')
            rows = agent.get('observation', {}).get('actions', [])
            agents.append({'character': id, 'name': self.names.get(id, id),
                           'actions': [{'name': row['name'], 'cost': row.get('cost'), 'enabled': row['enabled'], 'reason': row.get('reason', '')} for row in rows]})
        return {'episode': self.episode, 'tick': self.tick(self.time), 'agents': agents, 'answered': self.answered, 'rejection': self.rejection,
                'available': self.mode == MANUAL and not self.answered}

    def tick(self, value):
        if type(value) is int and type(self.units) is int and self.units > 0: return str(Fraction(value, self.units))
        return str(value)

    def status(self):
        waiting = [self.names.get(agent.get('character', ''), agent.get('character', '')) for agent in self.pending.get('agents', [])] if self.pending is not None else []
        if self.sim is None: session = '等待仿真接入'
        elif not self.started: session = '已接入 · 等待开始'
        elif self.ended: session = f'回合 {self.episode} 已结束'
        elif self.pending is None and self.episode == 0: session = '已发送开始'
        else: session = f'回合 {self.episode} 进行中 · tick {self.tick(self.time)}'
        # The session's actual world_state stays visible next to a pending request.
        detail = [] if self.world_state is None else [f"world_state={'true' if self.world_state else 'false'}"]
        if waiting: detail.append('等待回复：' + '、'.join(f'「{name}」' for name in waiting) + (' · 已回复，等待内核推进' if self.answered else ''))
        return {'mode': self.mode, 'mode_label': MODE_LABELS[self.mode], 'sim': self.sim, 'scene': self.scene, 'session': session, 'session_detail': ' · '.join(detail) or '—',
                'started': self.started, 'ended': self.ended, 'episode': self.episode, 'tick': self.tick(self.time), 'world_state': self.world_state,
                'waiting': waiting, 'answered': self.answered, 'external': self.external, 'controls': self.controls(), 'form': self.form(), 'transfer': self.transfer_status()}


CONTROL_LABELS = {'start': '开始', 'end': '结束', 'reset': '重置', 'close': '关闭'}
