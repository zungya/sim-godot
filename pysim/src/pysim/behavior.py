"""Per-actor behavior execution and deterministic navigation over permitted observations."""
from collections import deque
from copy import deepcopy
from dataclasses import dataclass
from .cells import MOVES, add, bits, contains
from .splitmix64 import SplitMix64


class Navigation:
    def __init__(self, size, origin, actions, terrain, occupants):
        self.size, self.origin, self.terrain = size, origin, terrain
        self.blocked = terrain | occupants
        names = {row['name'] for row in actions}
        self.directions = [name for name in MOVES if name in names]

    def path(self, target):
        targets = {target}
        result = self._search(targets, self.blocked, allow_blocked_target=True)
        return self._search(targets, self.terrain, allow_blocked_target=True) if result['distance'] < 0 else result

    def first_into(self, area):
        if not area:
            return 'wait'
        result = self._search(area, self.blocked)
        return result['action'] if result['distance'] >= 0 else 'wait'

    def legal_moves_in(self, area):
        result = []
        for name in self.directions:
            cell = add(self.origin, MOVES[name])
            if cell in area and cell not in self.blocked:
                result.append(name)
        return result

    def _search(self, targets, blocked, *, allow_blocked_target=False):
        if self.origin in targets:
            return {'distance': 0, 'action': 'wait'}
        queue = deque([self.origin])
        distances, first = {self.origin: 0}, {}
        while queue:
            current = queue.popleft()
            for name in self.directions:
                cell = add(current, MOVES[name])
                goal = cell in targets
                if not contains(self.size, cell) or cell in distances or (cell in blocked and not (goal and allow_blocked_target)):
                    continue
                distances[cell] = distances[current] + 1
                first[cell] = name if current == self.origin else first[current]
                if goal:
                    return {'distance': distances[cell], 'action': first[cell]}
                queue.append(cell)
        return {'distance': -1, 'action': ''}

    def flee(self, enemies):
        distances = {cell: 0 for cell in enemies}
        queue = deque(distances)
        while queue:
            current = queue.popleft()
            for name in self.directions:
                dx, dy = MOVES[name]
                previous = current[0] - dx, current[1] - dy
                if not contains(self.size, previous) or previous in self.terrain or previous in distances:
                    continue
                distances[previous] = distances[current] + 1
                queue.append(previous)
        best, action = -1, 'wait'
        for name in [*self.directions, 'wait']:
            cell = self.origin if name == 'wait' else add(self.origin, MOVES[name])
            if not contains(self.size, cell) or (name != 'wait' and cell in self.blocked):
                continue
            score = distances.get(cell, self.size[0] * self.size[1] + 1)
            if score > best:
                best, action = score, name
        return action


@dataclass
class NodeState:
    cursor: int = 0
    started: int = -1
    deadline: int = -1
    pending: bool = False
    route_index: int = 0
    direction: int = 1
    cooldown_until: int = -1


class Behavior:
    FAILURE, SUCCESS, RUNNING = range(3)

    def __init__(self, size, properties, tree, terrain, wander_area=frozenset(), seed=0):
        self.memory, self.running_path = {}, []
        self._size, self._props = size, deepcopy(properties)
        self._home = tuple(properties['position'])
        self._wander_area = wander_area
        self._wander_inertia = properties.get('wander_inertia', 0)
        self._wanders = bool(properties.get('wander_area', ''))
        self._random = SplitMix64(seed)
        self._tree, self._children, self._states = [], [], []
        self._compile(deepcopy(tree))
        self._route = [{'cell': tuple(p['cell']), 'wait': p['wait']} for p in properties['route']]
        self._initial, self._map = {}, set()
        if properties['observation_level'] != 'local':
            for node in terrain:
                p = node['properties']
                cells = set(map(tuple, p['cells'])) if bits(properties) & bits(p) else set()
                self._initial[node['id']] = cells
                self._map.update(cells)

    def _compile(self, node):
        index = len(self._tree)
        self._tree.append(node)
        self._children.append([])
        self._states.append(NodeState())
        if 'children' in node:
            for child in node['children']:
                self._children[index].append(self._compile(child))
        return index

    def choose(self, observation):
        self._observation = observation
        self._position = tuple(observation['self']['position'])
        sensed = observation['global'] if self._props['observation_level'] == 'global' else observation['seen']
        self._enemies = [a for a in sensed['characters'] if a['faction'] != self._props['faction']]
        occupants = {tuple(a['position']) for a in [*sensed['characters'], *sensed['cameras']] if a['blocked']}
        if self._props['observation_level'] != 'global' and 'faction' in observation:
            known = {actor['id'] for actor in self._enemies}
            self._enemies.extend(actor for actor in observation['faction']['characters']
                                 if actor['faction'] != self._props['faction'] and actor['id'] not in known)
        self._update_map(observation)
        if self._enemies:
            nearest = min(self._enemies, key=lambda a: self._manhattan(tuple(a['position'])))
            self.memory['last_enemy'] = tuple(nearest['position'])
        self._navigation = Navigation(self._size, self._position, self._props['actions'], self._map, occupants)
        self._action, self._next_path = '', []
        for _ in range(2):
            if self._evaluate(0) == self.RUNNING:
                break
        for index in self.running_path:
            if index not in self._next_path:
                self._reset(index)
        self.running_path = self._next_path
        return self._action or 'wait'

    def snapshot(self):
        return {'path': [self._tree[i]['type'] for i in self.running_path], 'memory': {key: list(cell) for key, cell in self.memory.items()}}

    def _update_map(self, observation):
        if self._props['observation_level'] == 'global':
            self._map.clear()
            changes, removed = observation['global']['terrain'], {}
            for row in [*changes['destroyed'], *changes['open']]:
                removed.setdefault(row['terrain'], set()).add(tuple(row['cell']))
            for id, cells in self._initial.items():
                self._map.update(cells - removed.get(id, set()))
        else:
            self._map.difference_update(map(tuple, observation['visible_cells']))
            self._map.update(tuple(row['cell']) for row in observation['seen']['terrain'] if row['blocked'])

    def _evaluate(self, index):
        result = self._visit(index)
        if result == self.RUNNING:
            self._next_path.insert(0, index)
        else:
            self._reset_branch(index)
        return result

    def _visit(self, index):
        node, state, children = self._tree[index], self._states[index], self._children[index]
        kind = node['type']
        if kind == 'selector':
            for child in children:
                result = self._evaluate(child)
                if result != self.FAILURE:
                    return result
        elif kind == 'sequence':
            while state.cursor < len(children):
                result = self._evaluate(children[state.cursor])
                if result != self.SUCCESS:
                    return result
                state.cursor += 1
            return self.SUCCESS
        elif kind in ('invert', 'force_success', 'timeout', 'cooldown'):
            if not children:
                return self.FAILURE
            time = self._observation['time']
            if kind == 'timeout' and state.started >= 0 and time - state.started >= node['ticks'] * 60:
                return self.FAILURE
            if kind == 'cooldown' and time < state.cooldown_until:
                return self.FAILURE
            result = self._evaluate(children[0])
            if result == self.RUNNING:
                if kind == 'timeout' and state.started < 0:
                    state.started = time
                return result
            if kind == 'invert':
                return self.SUCCESS if result == self.FAILURE else self.FAILURE
            if kind == 'force_success':
                return self.SUCCESS
            if kind == 'cooldown' and result == self.SUCCESS:
                state.cooldown_until = time + node['ticks'] * 60
            return result
        elif kind == 'see_enemy':
            if any(node['max_distance'] == 0 or self._manhattan(tuple(a['position'])) <= node['max_distance'] for a in self._enemies):
                return self.SUCCESS
        elif kind == 'has_memory':
            if node['key'] in self.memory:
                return self.SUCCESS
        elif kind in ('at', 'move_to'):
            if node['target'] == 'last_enemy' and 'last_enemy' not in self.memory:
                return self.FAILURE
            target = tuple(node['cell']) if node['target'] == 'cell' else self._home if node['target'] == 'home' else self.memory['last_enemy']
            if self._position == target:
                return self.SUCCESS
            if kind == 'move_to':
                path = self._navigation.path(target)
                return self.FAILURE if path['distance'] < 0 else self._select(path['action'])
        elif kind == 'carrying':
            if self._observation['self']['carried']:
                return self.SUCCESS
        elif kind == 'patrol':
            return self._patrol(state)
        elif kind == 'wander':
            return self._wander()
        elif kind == 'chase':
            best = {'distance': -1, 'action': ''}
            for enemy in self._enemies:
                path = self._navigation.path(tuple(enemy['position']))
                if path['distance'] >= 0 and (best['distance'] < 0 or path['distance'] < best['distance']):
                    best = path
            if best['distance'] >= 0:
                return self._select(best['action'])
        elif kind == 'flee':
            if self._enemies:
                return self._select(self._navigation.flee([tuple(a['position']) for a in self._enemies]))
        elif kind == 'wait':
            if state.deadline < 0:
                state.deadline = self._observation['time'] + node['ticks'] * 60
            return self._select('wait') if self._observation['time'] < state.deadline else self.SUCCESS
        elif kind == 'act':
            if state.pending:
                return self.SUCCESS if self._observation['self']['last_action']['success'] else self.FAILURE
            if any(a['name'] == node['action'] and a['enabled'] for a in self._observation['actions']):
                state.pending = True
                return self._select(node['action'])
        elif kind == 'forget':
            self.memory.pop(node['key'], None)
            return self.SUCCESS
        return self.FAILURE

    def _patrol(self, state):
        reached = False
        for _ in self._route:
            point = self._route[state.route_index]
            if self._position == point['cell']:
                reached = True
                if point['wait'] > 0:
                    if state.deadline < 0:
                        state.deadline = self._observation['time'] + point['wait'] * 60
                    if self._observation['time'] < state.deadline:
                        return self._select('wait')
            else:
                path = self._navigation.path(point['cell'])
                if path['distance'] >= 0:
                    return self._select(path['action'])
            state.deadline = -1
            if len(self._route) > 1:
                if self._props['route_mode'] == 'pingpong':
                    if not 0 <= state.route_index + state.direction < len(self._route):
                        state.direction *= -1
                    state.route_index += state.direction
                else:
                    state.route_index = (state.route_index + 1) % len(self._route)
        return self._select('wait') if reached else self.FAILURE

    def _wander(self):
        if not self._wanders:
            return self.FAILURE
        if self._position not in self._wander_area:
            return self._select(self._navigation.first_into(self._wander_area))
        moves = self._navigation.legal_moves_in(self._wander_area)
        if not moves:
            return self._select('wait')
        previous = self._observation['self']['last_action'].get('action', '')
        if previous in moves and self._random.index(100) < self._wander_inertia:
            return self._select(previous)
        return self._select(moves[self._random.index(len(moves))])

    def _select(self, action):
        self._action = action
        return self.RUNNING

    def _reset_branch(self, index):
        self._reset(index)
        for child in self._children[index]:
            self._reset_branch(child)

    def _reset(self, index):
        state = self._states[index]
        state.cursor, state.started, state.deadline, state.pending = 0, -1, -1, False

    def _manhattan(self, cell):
        return abs(cell[0] - self._position[0]) + abs(cell[1] - self._position[1])
