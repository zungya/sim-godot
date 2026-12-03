"""Panel session rules without sockets: routing, start absorption, controls and the manual form.

The kernel stays the only protocol authority. The hub records what it saw, decides whether a line is
forwarded, and offers controls; it never fabricates a v5 reply.
"""
from fractions import Fraction
import json
from ..protocol import ERROR_BUSY, client_message_error, encode, error
from .preflight import Preflight
from .i18n import text, joined, render, explain

MANUAL, EXTERNAL = 'manual', 'external'
MODES = (MANUAL, EXTERNAL)
MODE_LABELS = {MANUAL: 'Manual input', EXTERNAL: 'External program'}
LINK_ACCEPTED = (json.dumps({'type': 'link', 'status': 'accepted'}, separators=(',', ':')) + '\n').encode()
LINK_BUSY = (json.dumps({'type': 'link', 'status': 'busy', 'message': 'A simulation is already attached to the panel.'}, ensure_ascii=False, separators=(',', ':')) + '\n').encode()
EXTERNAL_BUSY = encode(error(ERROR_BUSY, 'A client is already connected.')).encode('utf-8')
FORWARDED, UNFORWARDED, ABSORBED, SENT = 'forwarded', 'unforwarded', 'absorbed', 'sent'
CONTROLS = ('start', 'end', 'reset', 'close')
REQUEST_CONFIRMATION = 'This request has expired. External replies apply to the currently pending kernel request (actions carries no request identifier).'


class HubError(ValueError):
    """Panel input rejected at the form boundary; STATE_CODES depend on the session, not the input."""
    STATE_CODES = ('CONTROL_UNAVAILABLE', 'NOT_WAITING', 'MODE_EXTERNAL', 'TRANSFER_UNAVAILABLE', 'CONFIRM_REQUIRED')

    def __init__(self, code, path, message):
        self.code, self.path, self.message = code, path, message
        super().__init__(message)


def valid_start(message):
    """Exactly the kernel's own start shape, so a forwarded start that the kernel rejects is not counted."""
    return isinstance(message, dict) and set(message) == {'type', 'world_state'} and message['type'] == 'start' and type(message['world_state']) is bool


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
        if isinstance(message, dict) and message.get('type') == 'start' and self.started:
            return ABSORBED, None
        issue = decode_issue or client_message_error(message)
        predicted = self.preflight.check(message, issue, self.pending, self.actors)
        self.preflight.sent(None if issue else message['type'])
        if valid_start(message): self.started, self.world_state = True, message['world_state']
        if isinstance(message, dict) and message.get('type') == 'actions' and self.pending is not None: self.answered = True
        return FORWARDED, {key: predicted[key] for key in ('code', 'message')} if predicted else None

    def transfer_status(self):
        if self.mode != EXTERNAL: reason = 'Switch to external mode first.'
        elif self.sim is None: reason = 'There is no attached simulation.'
        elif self.external is None: reason = 'There is no connected external program.'
        else: reason = ''
        return {'reason': reason, 'request_line': self.request_line if self.preflight.waiting else None,
                'current_label': 'Current pending request', 'previous_label': 'Expired', 'confirmation': REQUEST_CONFIRMATION}

    def transfer(self, session, line, kind, confirmed, view='live'):
        if view != 'live':
            raise HubError('TRANSFER_UNAVAILABLE', 'view', 'Offline replay does not support manual transfer.')
        status = self.transfer_status()
        if status['reason']:
            raise HubError('TRANSFER_UNAVAILABLE', 'seq', status['reason'])
        if session != self.sim or line is None:
            raise HubError('TRANSFER_UNAVAILABLE', 'seq', 'Only retained complete kernel messages from the current simulation can be transferred.')
        mark = ''
        if kind == 'request':
            mark = 'pending' if line == status['request_line'] else 'expired'
            if mark == 'expired' and not confirmed:
                raise HubError('CONFIRM_REQUIRED', 'confirmed', REQUEST_CONFIRMATION)
        return mark

    # Panel side
    def set_mode(self, mode):
        if mode not in MODES: raise HubError('MODE_INVALID', 'mode', 'Mode must be manual or external.')
        changed = mode != self.mode
        self.mode = mode
        return changed

    def controls(self):
        attached = self.sim is not None
        return {'start': attached and not self.started, 'end': attached and self.started and not self.ended,
                'reset': attached and self.started, 'close': attached}

    def control(self, kind, world_state=True):
        if kind not in CONTROLS: raise HubError('CONTROL_INVALID', 'type', 'Control must be start, end, reset or close.')
        if not self.controls()[kind]: raise HubError('CONTROL_UNAVAILABLE', 'type', f'Control {kind} is currently unavailable.')
        message = {'type': kind}
        if kind == 'start':
            if type(world_state) is not bool: raise HubError('INPUT_INVALID', 'world_state', 'world_state must be a boolean.')
            message['world_state'] = world_state
            self.started, self.world_state = True, world_state
        self.preflight.sent(kind)
        return encode(message).encode('utf-8')

    def submit(self, actions):
        """Manual answer for the pending request; checked against that request so the form cannot drift."""
        if self.mode != MANUAL: raise HubError('MODE_EXTERNAL', 'mode', 'Manual submission is unavailable in external mode.')
        if self.pending is None or self.answered: raise HubError('NOT_WAITING', 'actions', 'There is no pending request.')
        if type(actions) is not dict: raise HubError('INPUT_INVALID', 'actions', 'actions must be an object.')
        agents = {agent['character']: agent for agent in self.pending.get('agents', [])}
        if set(actions) != set(agents): raise HubError('MISSING_ACTIONS', 'actions', 'actions must cover exactly all characters in the current request.')
        for id, action in actions.items():
            row = next((row for row in agents[id]['observation']['actions'] if row['name'] == action), None) if type(action) is str else None
            if row is None or not row['enabled']: raise HubError('ACTION_UNAVAILABLE', f'actions.{id}', f'{self.names.get(id, id)} cannot select action: {action}')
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
                'available': self.mode == MANUAL and not self.answered,
                'rejection_text': joined([self.rejection.split(' · ', 1)[0], explain(self.rejection.split(' · ', 1)[1])]) if ' · ' in self.rejection else self.rejection}

    def tick(self, value):
        if type(value) is int and type(self.units) is int and self.units > 0: return str(Fraction(value, self.units))
        return str(value)

    def status(self):
        waiting = [self.names.get(agent.get('character', ''), agent.get('character', '')) for agent in self.pending.get('agents', [])] if self.pending is not None else []
        if self.sim is None: session = text('Waiting for a simulation')
        elif not self.started: session = text('Waiting to start')
        elif self.ended: session = text('Episode %s ended', self.episode)
        elif self.pending is None and self.episode == 0: session = text('Start sent')
        else: session = text('Episode %s in progress · tick %s', self.episode, self.tick(self.time))
        detail = [] if self.world_state is None else [f"world_state={'true' if self.world_state else 'false'}"]
        if waiting:
            detail.append(text('Waiting for replies: %s', ', '.join(f'"{name}"' for name in waiting)))
            if self.answered: detail.append(text('Answered; waiting for the kernel'))
        detail = joined(detail) if detail else '—'
        return {'mode': self.mode, 'mode_label': MODE_LABELS[self.mode], 'sim': self.sim, 'scene': self.scene, 'session': render(session), 'session_detail': render(detail), 'texts': {'session': session, 'session_detail': detail},
                'started': self.started, 'ended': self.ended, 'episode': self.episode, 'tick': self.tick(self.time), 'world_state': self.world_state,
                'waiting': waiting, 'answered': self.answered, 'external': self.external, 'controls': self.controls(), 'form': self.form(), 'transfer': self.transfer_status()}


CONTROL_LABELS = {'start': 'Start', 'end': 'End', 'reset': 'Reset', 'close': 'Close'}
