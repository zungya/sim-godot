"""sim-protocol v5 state machine and in-process unlimited-speed host."""
from copy import deepcopy
from . import PROTOCOL_VERSION, UNITS_PER_TICK
from . import json_text, observation
from .kernel import Kernel
from .scene import Scene, SceneError

CLIENT_TYPES = ('start', 'actions', 'observe', 'end', 'reset', 'close')
ERROR_BUSY = 'busy'
ERROR_CODES = ('malformed_json', 'invalid_message', 'unknown_type', 'not_started',
               'episode_ended', 'not_waiting', 'unknown_character', 'eliminated',
               'missing_actions', 'invalid_action', ERROR_BUSY)
ENDED_REASONS = ('client', 'eliminated')


def encode(message: dict) -> str:
    return json_text.dumps(message) + '\n'


def error(code, message, fields=None):
    assert code in ERROR_CODES, code
    return {'type': 'error', 'code': code, 'message': message, **(fields or {})}


def decode_client_line(line):
    """The text boundary shared by the v5 receiver and the gateway."""
    try:
        if isinstance(line, bytes):
            line = line.decode('utf-8')
        elif isinstance(line, str):
            line.encode('utf-8')
        line = line.removesuffix('\n').removeprefix('\ufeff').partition('\x00')[0]
        return json_text.loads(line), None
    except UnicodeError:
        return None, error('malformed_json', '消息必须使用有效 UTF-8。')
    except json_text.JsonError as issue:
        return None, error('malformed_json', issue.message)


def client_message_error(message):
    if type(message) is not dict or 'type' not in message or type(message['type']) is not str:
        return error('invalid_message', '消息必须是包含字符串 type 的 JSON 对象。')
    kind = message['type']
    if kind not in CLIENT_TYPES:
        return error('unknown_type', '未知消息类型：' + kind)
    if kind in ('start', 'reset') and 'seed' in message and not valid_seed(message['seed']):
        return error('invalid_message', 'seed 必须为 0–2147483647 的整数。', {'field': 'seed'})
    if not _valid_client_fields(message):
        return error('invalid_message', '消息字段缺失、类型错误、重复或包含未知字段。')


def _valid_client_fields(message):
    fields = ['type']
    kind = message['type']
    if kind in ('start', 'reset') and 'seed' in message:
        fields.append('seed')
    if kind == 'start':
        fields.append('world_state')
        if 'world_state' not in message or type(message['world_state']) is not bool:
            return False
    elif kind == 'actions':
        fields.append('actions')
        if 'actions' not in message or type(message['actions']) is not dict or any(type(v) is not str for v in message['actions'].values()):
            return False
    elif kind == 'observe':
        fields.append('characters')
        if 'characters' not in message or type(message['characters']) is not list:
            return False
        seen = set()
        for id in message['characters']:
            if type(id) is not str or id in seen:
                return False
            seen.add(id)
    return len(message) == len(fields)


def valid_seed(seed):
    return type(seed) is int and 0 <= seed <= 2147483647


class Session:
    """Owns one CLI-style connection. receive() and advance() also allow host batching."""
    def __init__(self, scene: Scene):
        self._scene = scene.export()
        self.kernel = Kernel(self._scene)
        self.controlled = [id for id in self.kernel.actors if self.kernel.properties(id)['controller'] == 'formatInput']
        if not self.controlled:
            raise SceneError('NO_CONTROLLED', 'nodes', '地图没有 formatInput 角色，无法建立会话。')
        self.pending = []
        self.episode = 0
        self.started = self.ended = self.closed = False
        self._world_state, self._world_cursor = False, 0
        self._agent_cursors, self._last_requests = {}, {}

    def hello(self) -> dict:
        return {'type': 'hello', 'protocol': 'sim-protocol', 'version': PROTOCOL_VERSION, 'units_per_tick': UNITS_PER_TICK, 'scene': deepcopy(self._scene), 'controlled': self.controlled.copy()}

    def hello_line(self) -> str:
        return encode(self.hello())

    def _receive_text(self, line):
        if self.closed:
            return []
        message, issue = decode_client_line(line)
        return [issue] if issue else self._receive(message)

    def receive_line(self, line: str | bytes) -> list[str]:
        """Receive only, without advancing; preserves the host's batching boundary."""
        return [encode(row) for row in self._receive_text(line)]

    def receive(self, message: dict) -> list[dict]:
        return self._receive_text(json_text.dumps(message))

    def exchange_line(self, line: str | bytes) -> list[str]:
        """One client message plus the CLI host's automatic advance."""
        return self.receive_line(line) + [encode(row) for row in self.advance()]

    def exchange(self, message: dict) -> list[dict]:
        return self.receive(message) + self.advance()

    def _receive(self, message):
        if issue := client_message_error(message):
            return [issue]
        kind = message['type']
        if kind == 'close':
            self.closed = True
            return [self._end()] if self.started and not self.ended else []
        if not self.started:
            if kind != 'start':
                return [error('not_started', '请先发送 start。')]
            self._world_state = message['world_state']
            self.started = True
            return [self._start_episode(message.get('seed', self.episode + 1))]
        if kind == 'reset':
            return [self._start_episode(message.get('seed', self.episode + 1))]
        if self.ended:
            return [error('episode_ended', '回合已结束，只接受 reset 或 close。')]
        if kind == 'start':
            return [error('invalid_message', '已经开始，请使用 reset 开始新回合。')]
        if kind == 'end':
            return [self._end()]
        if kind in ('actions', 'observe'):
            if not self.pending:
                return [error('not_waiting', '当前没有待回复的 request。')]
            if kind == 'actions':
                return self._actions(message['actions'])
            agents = []
            for id in message['characters']:
                if id not in self.kernel.actors:
                    return [error('unknown_character', '未知角色：' + id, {'character': id})]
                if not self.kernel.exists(id):
                    return [error('eliminated', '角色已出局：' + id, {'character': id})]
                agents.append({'character': id, 'observation': observation.encode(self.kernel, id, self._agent_cursors[id])})
            return [{'type': 'observation', 'agents': agents}]
        return []

    def advance(self) -> list[dict]:
        if not self.started or self.ended or self.closed or self.pending:
            return []
        while not self.kernel.waiting and not self.kernel.external_eliminated():
            self.kernel.advance_to(self.kernel.next_time())
        if self.kernel.external_eliminated():
            return [self._end('eliminated')]
        return [self._request()]

    def _start_episode(self, seed):
        self.episode += 1
        self.ended = False
        self.kernel = Kernel(self._scene, seed)
        self._world_cursor = 0
        self._agent_cursors = {id: 0 for id in self.kernel.actors}
        self._last_requests = {id: 0 for id in self.kernel.actors}
        return self._request()

    def _request(self):
        self.pending = [id for id in self.kernel.waiting if id in self.controlled]
        world = {'events': observation.world_events(self.kernel, self._world_cursor)}
        if self._world_state:
            world['state'] = observation.world_state(self.kernel)
        agents = []
        for id in self.pending:
            agents.append({'character': id, 'elapsed': self.kernel.time - self._last_requests[id], 'observation': observation.encode(self.kernel, id, self._agent_cursors[id])})
            self._agent_cursors[id] = self.kernel.event_count(id)
            self._last_requests[id] = self.kernel.time
        self._world_cursor = len(self.kernel.world_events)
        return {'type': 'request', 'episode': self.episode, 'time': self.kernel.time, 'world': world, 'agents': agents}

    def _actions(self, actions):
        for id in actions:
            if id not in self.kernel.actors:
                return [error('unknown_character', '未知角色：' + id, {'character': id})]
        if len(actions) != len(self.pending) or any(id not in actions for id in self.pending):
            return [error('missing_actions', 'actions 必须恰好覆盖当前 request 的全部角色。')]
        for id in self.pending:
            for action in self.kernel.available_actions(id):
                if action['name'] == actions[id]:
                    if not action['enabled']:
                        return [error('invalid_action', '动作当前不可用。', {'character': id, 'action': actions[id], 'reason': 'unavailable'})]
                    break
            else:
                return [error('invalid_action', '动作不在该角色的 Action 栏中。', {'character': id, 'action': actions[id], 'reason': 'not_listed'})]
        for id in self.pending:
            accepted = self.kernel.submit(id, actions[id])
            assert accepted
        self.pending.clear()
        return []

    def _end(self, reason='client'):
        assert reason in ENDED_REASONS, reason
        self.ended = True
        self.pending.clear()
        result = {'type': 'ended', 'episode': self.episode, 'time': self.kernel.time, 'reason': reason}
        if reason == 'eliminated':
            result['world'] = {'events': observation.world_events(self.kernel, self._world_cursor)}
            if self._world_state:
                result['world']['state'] = observation.world_state(self.kernel)
            self._world_cursor = len(self.kernel.world_events)
        return result

    def start(self, world_state: bool = False, *, seed: int | None = None) -> list[dict]:
        message = {'type': 'start', 'world_state': world_state}
        if seed is not None:
            message['seed'] = seed
        return self.exchange(message)

    def actions(self, choices: dict[str, str]) -> list[dict]:
        return self.exchange({'type': 'actions', 'actions': choices})

    def observe(self, characters: list[str]) -> list[dict]:
        return self.exchange({'type': 'observe', 'characters': characters})

    def end(self) -> list[dict]:
        return self.exchange({'type': 'end'})

    def reset(self, *, seed: int | None = None) -> list[dict]:
        return self.exchange({'type': 'reset'} if seed is None else {'type': 'reset', 'seed': seed})

    def close(self) -> list[dict]:
        return self.exchange({'type': 'close'})
