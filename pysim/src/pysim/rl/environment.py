"""CPU sessions with tensor policy inputs; reward/critic data stays in infos."""
from copy import deepcopy
from dataclasses import dataclass
import torch
from .. import Session
from ..protocol import valid_seed
from .. import observation as projection
from .encoding import ACTIONS, ACTION_INDEX, CHANNELS, FEATURES, ObservationEncoder


@dataclass(frozen=True)
class ObservationBatch:
    grid: torch.Tensor
    features: torch.Tensor
    action_mask: torch.Tensor
    needs_action: torch.Tensor
    present: torch.Tensor
    time: torch.Tensor
    episode: torch.Tensor


@dataclass(frozen=True)
class RewardContext:
    env_index: int
    controlled: tuple[str, ...]
    previous: dict
    message: dict
    world: dict
    terminated: bool
    truncated: bool


@dataclass(frozen=True)
class StepResult:
    observation: ObservationBatch
    rewards: torch.Tensor
    terminated: torch.Tensor
    truncated: torch.Tensor
    infos: tuple[dict, ...]


class BatchEnv:
    """N independent copies of a validated scene, stable Priority-ordered slots.

    Actions are int64 [N,A]; every slot without a decision must be -1.
    A time limit is an exact positive integer in simulation units (60 per tick).
    """
    def __init__(self, scene, num_envs=1, *, device='cpu', max_time=None, auto_reset=True, reward=None, seed=None):
        if type(num_envs) is not int or num_envs < 1:
            raise ValueError('num_envs must be a positive integer')
        if max_time is not None and (type(max_time) is not int or max_time < 1):
            raise ValueError('max_time must be a positive integer number of simulation units')
        if type(auto_reset) is not bool:
            raise ValueError('auto_reset must be bool')
        if reward is not None and not callable(reward):
            raise TypeError('reward must be callable or None')
        seeds = self._seeds(seed, num_envs)
        self.num_envs, self.device = num_envs, torch.device(device)
        self.max_time, self.auto_reset, self.reward = max_time, auto_reset, reward
        self._closed = False
        self._sessions = [Session(scene) for _ in range(num_envs)]
        self.controlled = tuple(self._sessions[0].controlled)
        self.num_agents = len(self.controlled)
        self._encoders = [ObservationEncoder(scene, id) for id in self.controlled]
        self._shape = len(CHANNELS), self._encoders[0].rows, self._encoders[0].columns
        self._frames = []
        self._cursors = [{id: 0 for id in self.controlled} for _ in range(num_envs)]
        self._last_requests = [{id: 0 for id in self.controlled} for _ in range(num_envs)]
        self._world_cursors = [0] * num_envs
        for index, session in enumerate(self._sessions):
            self._frames.append(self._frame(index, session.start(world_state=True, seed=seeds[index])[0], False, False))

    @staticmethod
    def _seeds(seed, count):
        if isinstance(seed, (list, tuple)):
            if len(seed) != count:
                raise ValueError('seed must contain one entry per selected environment')
            seeds = tuple(seed)
        else:
            if seed is not None and not valid_seed(seed):
                raise ValueError('seed must be an integer in 0..2147483647')
            return (seed,) * count
        for index, value in enumerate(seeds):
            if value is not None and not valid_seed(value):
                raise ValueError(f'seed[{index}] must be an integer in 0..2147483647')
        return seeds

    def _frame(self, index, message, terminated, truncated):
        session = self._sessions[index]
        kernel = session.kernel
        pending = {a['character']: a for a in message['agents']} if message['type'] == 'request' else {}
        observations, elapsed = {}, {}
        for id in self.controlled:
            if not kernel.exists(id): continue
            if id in pending:
                observations[id] = pending[id]['observation']
                elapsed[id] = pending[id]['elapsed']
                self._cursors[index][id] = kernel.event_count(id)
                self._last_requests[index][id] = kernel.time
            else:
                observations[id] = projection.encode(kernel, id, self._cursors[index][id])
                elapsed[id] = kernel.time - self._last_requests[index][id]
        world = {'events': projection.world_events(kernel, self._world_cursors[index]), 'state': projection.world_state(kernel)}
        self._world_cursors[index] = len(kernel.world_events)
        return {'message': message, 'world': world, 'observations': observations, 'elapsed': elapsed,
                'pending': set(pending), 'terminated': terminated, 'truncated': truncated,
                'time': kernel.time, 'episode': session.episode}

    def _reset_one(self, index, seed=None):
        self._cursors[index] = {id: 0 for id in self.controlled}
        self._last_requests[index] = {id: 0 for id in self.controlled}
        self._world_cursors[index] = 0
        message = self._sessions[index].reset(seed=seed)[0]
        self._frames[index] = self._frame(index, message, False, False)

    def _encode(self, frames):
        count = len(frames)
        grid = torch.zeros((count, self.num_agents, *self._shape), dtype=torch.float32)
        features = torch.zeros((count, self.num_agents, len(FEATURES)), dtype=torch.float32)
        mask = torch.zeros((count, self.num_agents, len(ACTIONS)), dtype=torch.bool)
        needs, present = torch.zeros((count, self.num_agents), dtype=torch.bool), torch.zeros((count, self.num_agents), dtype=torch.bool)
        for i, frame in enumerate(frames):
            for slot, id in enumerate(self.controlled):
                if id not in frame['observations']: continue
                encoded = self._encoders[slot].encode(frame['observations'][id], elapsed=frame['elapsed'][id])
                grid[i, slot], features[i, slot], mask[i, slot] = encoded.grid, encoded.features, encoded.action_mask
                present[i, slot] = True
                needs[i, slot] = id in frame['pending'] and not frame['terminated'] and not frame['truncated']
        return ObservationBatch(grid.to(self.device), features.to(self.device), mask.to(self.device),
                                needs.to(self.device), present.to(self.device),
                                torch.tensor([f['time'] for f in frames], dtype=torch.int64, device=self.device),
                                torch.tensor([f['episode'] for f in frames], dtype=torch.int64, device=self.device))

    def observe(self):
        return self._encode(self._frames)

    def info(self):
        """Independent raw messages, world events and state for rewards/critics."""
        return tuple({'message': deepcopy(f['message']), 'world': deepcopy(f['world'])} for f in self._frames)

    def reset(self, indices=None, *, seed=None):
        if self._closed: raise RuntimeError('BatchEnv is closed')
        selected = list(range(self.num_envs)) if indices is None else list(indices)
        if any(type(i) is not int or not 0 <= i < self.num_envs for i in selected) or len(set(selected)) != len(selected):
            raise ValueError('reset indices must be distinct valid environment indices')
        for index, value in zip(selected, self._seeds(seed, len(selected))): self._reset_one(index, value)
        return self.observe()

    def _choices(self, actions):
        if not isinstance(actions, torch.Tensor) or actions.dtype != torch.int64 or actions.shape != (self.num_envs, self.num_agents):
            raise ValueError(f'actions must be an int64 tensor of shape {(self.num_envs, self.num_agents)}')
        values = actions.detach().cpu().tolist()
        batches = []
        # Validate the entire batch before any session advances.
        for index, (row, frame) in enumerate(zip(values, self._frames)):
            choices = {}
            finished = frame['terminated'] or frame['truncated']
            for slot, (id, value) in enumerate(zip(self.controlled, row)):
                if finished or id not in frame['pending']:
                    if value != -1: raise ValueError(f'actions[{index},{slot}] must be -1: no decision is due')
                    continue
                if not 0 <= value < len(ACTIONS):
                    raise ValueError(f'actions[{index},{slot}] is outside the nine action indices')
                enabled = {a['name'] for a in frame['observations'][id]['actions'] if a['enabled']}
                if ACTIONS[value] not in enabled:
                    raise ValueError(f'actions[{index},{slot}] selects masked action {ACTIONS[value]}')
                choices[id] = ACTIONS[value]
            batches.append(choices)
        return batches

    def _advance(self, index, choices):
        session = self._sessions[index]
        errors = session.receive({'type': 'actions', 'actions': choices})
        assert not errors, errors
        kernel = session.kernel
        while not kernel.waiting and not kernel.external_eliminated():
            deadline = kernel.next_time()
            if self.max_time is not None: deadline = min(deadline, self.max_time)
            kernel.advance_to(deadline)
            if self.max_time is not None and kernel.time >= self.max_time: break
        if kernel.external_eliminated():
            return self._frame(index, session.advance()[0], True, False)
        if self.max_time is not None and kernel.time >= self.max_time:
            # End preserves the protocol's client-ended message; RL carries world separately.
            return self._frame(index, session.end()[0], False, True)
        return self._frame(index, session.advance()[0], False, False)

    def step(self, actions):
        if self._closed: raise RuntimeError('BatchEnv is closed')
        batches = self._choices(actions)
        rewards, terminated, truncated, infos = [], [], [], []
        for index, choices in enumerate(batches):
            previous = self._frames[index]
            was_finished = previous['terminated'] or previous['truncated']
            frame = previous if was_finished else self._advance(index, choices)
            self._frames[index] = frame
            values = [0.0] * self.num_agents
            if self.reward is not None and not was_finished:
                context = RewardContext(index, self.controlled, deepcopy(previous['message']),
                                        deepcopy(frame['message']), deepcopy(frame['world']),
                                        frame['terminated'], frame['truncated'])
                result = torch.as_tensor(self.reward(context), dtype=torch.float32, device='cpu').detach()
                if result.shape != (self.num_agents,) or not torch.isfinite(result).all():
                    raise ValueError('reward must return one finite number per controlled slot')
                values = result.tolist()
            rewards.append(values)
            terminated.append(frame['terminated'])
            truncated.append(frame['truncated'])
            info = {'message': None if was_finished else deepcopy(frame['message']),
                    'world': {'events': [], 'state': deepcopy(frame['world']['state'])} if was_finished else deepcopy(frame['world']),
                    'advanced': not was_finished}
            if self.auto_reset and (frame['terminated'] or frame['truncated']):
                info['final_observation'] = self._encode([frame])
                self._reset_one(index)
                info['reset_message'] = deepcopy(self._frames[index]['message'])
            infos.append(info)
        return StepResult(self.observe(), torch.tensor(rewards, dtype=torch.float32, device=self.device),
                          torch.tensor(terminated, dtype=torch.bool, device=self.device),
                          torch.tensor(truncated, dtype=torch.bool, device=self.device), tuple(infos))

    def close(self):
        for session in self._sessions: session.close()
        self._closed = True
