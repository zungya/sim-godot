"""Per-actor behavior execution and deterministic navigation over permitted observations."""
from array import array
from collections import deque
from copy import deepcopy
from dataclasses import dataclass
from .cells import MOVES, add, bits, contains


class RouteTable:
    __slots__ = ('distances', 'queue')

    def __init__(self, count, target):
        self.distances = array('i', [-1]) * count
        self.distances[target] = 0
        self.queue = deque([target])


class Navigation:
    MAX_TARGETS = 16

    def __init__(self, size, origin, actions, terrain, occupants):
        self.size, self.terrain = size, terrain
        names = {row['name'] for row in actions}
        self.directions = [name for name in MOVES if name in names]
        self.steps = [MOVES[name] for name in self.directions]
        self._version, self._occupants, self._routes = -1, set(), {}
        self.update(origin, 0, occupants)

    def update(self, origin, version, occupants):
        self.origin = origin
        if version != self._version or occupants != self._occupants:
            self._version = version
            self._occupants = occupants.copy()
            self._routes.clear()

    def path(self, target):
        if target == self.origin:
            return {'distance': 0, 'action': 'wait'}
        if not contains(self.size, target):
            return {'distance': -1, 'action': ''}
        if self._is_blocked(self.origin, True):
            original = self._search(target, True)
            return self._search(target, False) if original['distance'] < 0 else original
        if target not in self._routes:
            if len(self._routes) >= self.MAX_TARGETS:
                self._routes.clear()
            self._routes[target] = {}
        result = self._cached(target, True)
        return self._cached(target, False) if result['distance'] < 0 else result

    def _cached(self, target, occupants):
        width, height = self.size
        routes = self._routes[target]
        if occupants not in routes:
            routes[occupants] = RouteTable(width * height, target[1] * width + target[0])
        table = routes[occupants]
        distances, queue = table.distances, table.queue
        start = self.origin[1] * width + self.origin[0]
        terrain, occupied = self.terrain, self._occupants
        while distances[start] < 0 and queue:
            current = queue.popleft()
            x, y = current % width, current // width
            for dx, dy in self.steps:
                px, py = x - dx, y - dy
                if not (0 <= px < width and 0 <= py < height):
                    continue
                cell = px, py
                if cell in terrain or (occupants and cell in occupied):
                    continue
                index = py * width + px
                if distances[index] >= 0:
                    continue
                distances[index] = distances[current] + 1
                queue.append(index)
        distance = distances[start]
        if distance > 0:
            for name in self.directions:
                cell = add(self.origin, MOVES[name])
                if (contains(self.size, cell) and not (cell != target and self._is_blocked(cell, occupants))
                        and distances[cell[1] * width + cell[0]] == distance - 1):
                    return {'distance': distance, 'action': name}
        return {'distance': -1, 'action': ''}

    def _is_blocked(self, cell, occupants):
        return cell in self.terrain or (occupants and cell in self._occupants)

    def _search(self, target, occupants):
        if target == self.origin:
            return {'distance': 0, 'action': 'wait'}
        queue = deque([self.origin])
        distances, first = {self.origin: 0}, {}
        while queue:
            current = queue.popleft()
            for name in self.directions:
                cell = add(current, MOVES[name])
                if not contains(self.size, cell) or cell in distances or (cell != target and self._is_blocked(cell, occupants)):
                    continue
                distances[cell] = distances[current] + 1
                first[cell] = name if current == self.origin else first[current]
                if cell == target:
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
            if not contains(self.size, cell) or (name != 'wait' and self._is_blocked(cell, True)):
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

    def __init__(self, size, properties, tree, terrain):
        self.memory, self.running_path = {}, []
        self._size, self._props = size, deepcopy(properties)
        self._home = tuple(properties['position'])
        self._tree, self._children, self._states = [], [], []
        self._compile(deepcopy(tree))
        self._route = [{'cell': tuple(p['cell']), 'wait': p['wait']} for p in properties['route']]
        self._initial, self._map = {}, set()
        self._map_version, self._global_removed = 0, {}
        self._known_counts = array('i', [0]) * (size[0] * size[1]) if properties['observation_level'] == 'global' else None
        if properties['observation_level'] != 'local':
            for node in terrain:
                p = node['properties']
                cells = set(map(tuple, p['cells'])) if bits(properties) & bits(p) else set()
                self._initial[node['id']] = cells
                self._map.update(cells)
                if self._known_counts is not None:
                    for x, y in cells:
                        self._known_counts[y * size[0] + x] += 1
        self._navigation = Navigation(self._size, self._home, self._props['actions'], self._map, set())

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
        self._update_map(observation)
        if self._enemies:
            nearest = min(self._enemies, key=lambda a: self._manhattan(tuple(a['position'])))
            self.memory['last_enemy'] = tuple(nearest['position'])
        self._navigation.update(self._position, self._map_version, occupants)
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
        changed = False
        if self._props['observation_level'] == 'global':
            changes, removed = observation['global']['terrain'], {}
            for row in [*changes['destroyed'], *changes['open']]:
                removed.setdefault(row['terrain'], set()).add(tuple(row['cell']))
            deltas = {}
            for id in self._global_removed.keys() | removed.keys():
                if id not in self._initial:
                    continue
                previous, current = self._global_removed.get(id, set()), removed.get(id, set())
                for cell in previous - current:
                    if cell in self._initial[id]:
                        deltas[cell] = deltas.get(cell, 0) + 1
                for cell in current - previous:
                    if cell in self._initial[id]:
                        deltas[cell] = deltas.get(cell, 0) - 1
            for (x, y), delta in deltas.items():
                index = y * self._size[0] + x
                before = self._known_counts[index]
                self._known_counts[index] += delta
                if (before > 0) == (self._known_counts[index] > 0):
                    continue
                changed = True
                if self._known_counts[index] > 0:
                    self._map.add((x, y))
                else:
                    self._map.remove((x, y))
            self._global_removed = removed
        else:
            blocked = {tuple(row['cell']) for row in observation['seen']['terrain'] if row['blocked']}
            for point in observation['visible_cells']:
                cell = tuple(point)
                if cell not in blocked and cell in self._map:
                    self._map.remove(cell)
                    changed = True
            for cell in blocked:
                if cell not in self._map:
                    self._map.add(cell)
                    changed = True
        if changed:
            self._map_version += 1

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
