"""Deterministic runtime; input is an owned, validated Scene export."""
from copy import deepcopy
from .cells import MOVES, add, bits, contains, vision
from .behavior import Behavior
from .rules import create_rule
from .logic import dispatch


class Kernel:
    UNITS_PER_TICK = 60

    def __init__(self, scene):
        self.time = 0
        self.size = scene['grid']['columns'], scene['grid']['rows']
        self.nodes = {n['id']: deepcopy(n) for n in scene['nodes']}
        self.actors = sorted((n['id'] for n in self.nodes.values() if n['type'] == 'character'), key=lambda id: self.properties(id)['action_priority'])
        self.waiting, self.world_events = [], []
        self._turns = {id: {'due': 0, 'action': '', 'events': [], 'carried': [], 'target': {}, 'last_action': {}, 'elimination': {}} for id in self.actors}
        self._removed, self._opened = set(), set()
        self._terrain_version, self._vision_obstacles = 0, {}
        self.logic_runs = {id: 0 for id, n in self.nodes.items() if n['type'] == 'rule'}
        self._initial_terrain, self._camera_frames, self._detected, self._vision_cache = {}, {}, {}, {}
        for node in self.nodes.values():
            p, kind, id = node['properties'], node['type'], node['id']
            if kind in ('character', 'camera', 'object'):
                p['position'] = tuple(p['position'])
            if kind in ('terrain', 'detection', 'area'):
                p['cells'] = set(map(tuple, p['cells']))
            if kind == 'terrain':
                self._initial_terrain[id] = frozenset(p['cells'])
            if kind == 'camera':
                for frame in p['detection_action']:
                    frame['cells'] = set(map(tuple, frame['cells']))
                self._camera_frames[id] = 0
            if kind in ('camera', 'detection', 'area'):
                self._detected[id] = set()
            if kind == 'jump':
                p['start'], p['end'] = tuple(p['start']), tuple(p['end'])
        terrain = [n for n in scene['nodes'] if n['type'] == 'terrain' and n['properties']['kind']]
        source_props = {n['id']: n['properties'] for n in scene['nodes'] if n['type'] == 'character'}
        self._behaviors = {id: Behavior(self.size, source_props[id], self.properties(self.properties(id)['behavior'])['root'], terrain) for id in self.actors if self.properties(id)['controller'] == 'behaviorTree'}
        self._behavior_cursors = {id: 0 for id in self._behaviors}
        self.rule = create_rule(scene['rule'])
        self.rule.setup(self)
        self._update_detection()
        self._request_actions()

    def properties(self, id):
        return self.nodes[id]['properties']

    def exists(self, id):
        return id in self.nodes and id not in self._removed

    def events(self, id, since=0):
        return deepcopy(self._turns[id]['events'][since:])

    def event_count(self, id):
        return len(self._turns[id]['events'])

    def carried(self, id):
        return self._turns[id]['carried'].copy()

    def last_action(self, id):
        return self._turns[id]['last_action'].copy()

    def behavior_state(self, id):
        return self._behaviors[id].snapshot()

    def elimination(self, id):
        return self._turns[id]['elimination'].copy()

    def external_eliminated(self):
        external = [id for id in self.actors if self.properties(id)['controller'] == 'formatInput']
        return bool(external) and not any(self.exists(id) for id in external)

    def record_rule_event(self, kind, actor, fields, message):
        self.world_events.append({'time': self.time, 'kind': kind, 'actor_id': actor, 'rule_fields': deepcopy(fields), 'message': message})

    def eliminate(self, actor, by, cause, message, detect=True):
        self._removed.add(actor)
        turn = self._turns[actor]
        turn['elimination'] = {'time': self.time, 'by': by, 'cause': cause, 'message': message}
        if actor in self.waiting:
            self.waiting.remove(actor)
        turn['action'] = ''
        if actor in self._behaviors:
            self._behaviors[actor].running_path.clear()
        self.record_rule_event('eliminated', actor, {'actor': actor, 'by': by, 'cause': cause}, message)
        dispatch(self, 'eliminated', actor, actor)
        for item in turn['carried']:
            self._removed.remove(item)
            self.properties(item)['position'] = self.properties(actor)['position']
            self.record_rule_event('drop', actor, {'actor': actor, 'source': item}, f"\"{self.properties(actor)['name']}\" dropped \"{self.properties(item)['name']}\"")
        turn['carried'].clear()
        if detect:
            self._update_detection()

    def initial_cells(self, id):
        return self._initial_terrain[id]

    def camera_frame(self, id):
        return self._camera_frames[id]

    def terrain_is_opened(self, id):
        return id in self._opened

    def display_cells(self, id):
        p = self.properties(id)
        return p['detection_action'][self.camera_frame(id)]['cells'] if self.nodes[id]['type'] == 'camera' else p['cells']

    def available_actions(self, id):
        result = []
        if not self.exists(id):
            return result
        for action in self.properties(id)['actions']:
            name, target, reason = action['name'], {}, ''
            cost = action['quota'] if name not in ('destroy', 'jump') else 0
            if name == 'pick':
                target = self._pick_target(id)
                if not target:
                    reason = 'no_target'
            elif name == 'destroy':
                target = self._destroy_target(id)
                if not target:
                    reason = 'no_target'
                else:
                    cost = self.properties(target['id'])['destroy_quota_cost']
            elif name == 'jump':
                target = self._jump_target(id)
                if not target:
                    reason = 'not_on_jump'
                else:
                    cost = self.properties(target['id'])['quota_cost']
            result.append({'name': name, 'cost': cost, 'enabled': not reason, 'reason_code': reason, 'target': target})
        return result + self.rule.actions(self, id)

    def _pick_target(self, id):
        for node in self.nodes.values():
            p = node['properties']
            if node['type'] == 'object' and self.exists(node['id']) and p['can_be_picked'] and p['position'] == self.properties(id)['position']:
                return {'id': node['id']}
        return {}

    def _destroy_target(self, id):
        p = self.properties(id)
        cell = add(p['position'], MOVES[p['facing']])
        for kind in ('camera', 'object', 'terrain'):
            for node in self.nodes.values():
                if node['type'] != kind or not self.exists(node['id']):
                    continue
                target = node['properties']
                if kind == 'terrain':
                    if not target['kind'] or cell not in target['cells']:
                        continue
                elif target['position'] != cell:
                    continue
                if target['can_be_destroyed']:
                    return {'id': node['id'], 'cell': cell}
        return {}

    def _jump_target(self, id):
        for node in self.nodes.values():
            if node['type'] == 'jump' and node['properties']['start'] == self.properties(id)['position']:
                return {'id': node['id'], 'end': node['properties']['end']}
        return {}

    def submit(self, id, action_name):
        if id not in self.waiting:
            return False
        for action in self.available_actions(id):
            if action['name'] == action_name and action['enabled']:
                turn = self._turns[id]
                turn['target'], turn['action'] = action['target'].copy(), action_name
                turn['due'] = self.time + action['cost'] * (60 // self.properties(id)['quota'])
                self.waiting.remove(id)
                return True
        return False

    def next_time(self):
        return min([(self.time // 60 + 1) * 60, *(self._turns[id]['due'] for id in self.actors if self.exists(id))])

    def advance_to(self, deadline):
        if self.waiting or self.external_eliminated():
            return
        while self.next_time() <= deadline:
            self.time = self.next_time()
            if self.time % 60 == 0:
                self._switch_camera_frames()
                self._update_detection()
                dispatch(self, 'every')
            for id in self.actors:
                if self.exists(id) and self._turns[id]['due'] == self.time:
                    self._complete(id)
                    self._update_detection()
            self.rule.after_time(self)
            self._update_detection()
            if self.external_eliminated():
                return
            self._request_actions()
            if self.waiting:
                return
        self.time = deadline

    def _request_actions(self):
        from .observation import encode
        automatic = {}
        for id in self.actors:
            if not self.exists(id) or self._turns[id]['due'] != self.time:
                continue
            self.waiting.append(id)
            if self.properties(id)['controller'] == 'behaviorTree':
                automatic[id] = self._behaviors[id].choose(encode(self, id, self._behavior_cursors[id]))
                self._behavior_cursors[id] = self.event_count(id)
            elif self.properties(id)['controller'] != 'formatInput':
                automatic[id] = 'wait'
        for id, action in automatic.items():
            accepted = self.submit(id, action)
            assert accepted

    def _complete(self, id):
        turn, p = self._turns[id], self.properties(id)
        action, target = turn['action'], turn['target']
        success, details, timing = True, {}, ''
        destination = p['position']
        if action in MOVES:
            p['facing'] = action
            destination = add(p['position'], MOVES[action])
            if not contains(self.size, destination):
                success, details = False, {'reason': 'out_of_grid'}
            else:
                blocker = self.occupant(id, destination)
                if blocker:
                    success, details = False, {'reason': 'blocked', 'by': blocker}
                else:
                    p['position'] = destination
        elif action == 'jump':
            destination = target['end']
            blocker = self.occupant(id, target['end'])
            if blocker:
                success, details = False, {'reason': 'destination_blocked', 'by': blocker}
            else:
                p['position'] = target['end']
        elif action in ('pick', 'destroy'):
            present = self.exists(target['id'])
            obj = self.properties(target['id'])
            kind = self.nodes[target['id']]['type']
            if action == 'destroy' and kind == 'terrain':
                present = target['cell'] in obj['cells']
            if not present:
                success, details = False, {'reason': 'target_missing'}
            elif action == 'pick':
                self._removed.add(target['id'])
                turn['carried'].append(target['id'])
                timing = 'picked_up'
            else:
                if kind == 'terrain':
                    obj['cells'].remove(target['cell'])
                    self._terrain_changed()
                else:
                    self._removed.add(target['id'])
                    self._detected.pop(target['id'], None)
                timing = 'destroyed'
        elif action != 'wait':
            details = self.rule.complete_action(self, id, action, target)
            success = details.pop('success')
        record = {'time': self.time, 'kind': 'action', 'actor_id': id, 'action': action, 'success': success, **details}
        if target:
            record['target'] = target['id']
            if action == 'destroy' and self.nodes[target['id']]['type'] == 'terrain':
                record['cell'] = target['cell']
        turn['events'].append(record)
        turn['last_action'] = record
        self.world_events.append(record.copy())
        turn['action'] = ''
        if timing:
            dispatch(self, timing, target['id'], id)
        self.rule.after_action(self, id, action, destination)

    def _switch_camera_frames(self):
        tick = self.time // 60
        for id in self._camera_frames:
            if not self.exists(id):
                continue
            frames = self.properties(id)['detection_action']
            elapsed = tick % sum(frame['ticks'] for frame in frames)
            for i, frame in enumerate(frames):
                if elapsed < frame['ticks']:
                    self._camera_frames[id] = i
                    break
                elapsed -= frame['ticks']

    def _update_detection(self):
        for node in self.nodes.values():
            kind, source, p = node['type'], node['id'], node['properties']
            if kind not in ('camera', 'detection', 'area') or not self.exists(source):
                continue
            cells = self.display_cells(source)
            for actor in self.actors:
                if kind != 'area' and self.properties(actor)['faction'] == p['faction']:
                    continue
                inside = self.exists(actor) and self.properties(actor)['position'] in cells
                if inside == (actor in self._detected[source]):
                    continue
                if inside:
                    self._detected[source].add(actor)
                else:
                    self._detected[source].remove(actor)
                event = ('area_enter' if inside else 'area_exit') if kind == 'area' else ('enemy_enter' if inside else 'enemy_exit')
                if kind == 'area':
                    self.record_rule_event(event, actor, {'actor': actor, 'source': source}, '')
                else:
                    self._log('enter' if inside else 'exit', actor, source)
                dispatch(self, event, source, actor)

    def open_terrain(self, id, actor, rule_id):
        p = self.properties(id)
        if not p['independent_occupy']:
            return
        p['independent_occupy'] = False
        self._terrain_changed()
        self._opened.add(id)
        self.record_rule_event('open', actor, {'actor': actor, 'source': id, 'rule': rule_id}, '')

    def close_terrain(self, id, actor, rule_id):
        if id not in self._opened:
            return
        p = self.properties(id)
        for node in self.nodes.values():
            q = node['properties']
            if node['type'] not in ('character', 'camera') or not self.exists(node['id']) or q['position'] not in p['cells']:
                continue
            if not p['collision_layer'] & bits(q):
                continue
            self.record_rule_event('close', actor, {'actor': actor, 'source': id, 'rule': rule_id, 'success': False, 'by': node['id']}, '')
            return
        p['independent_occupy'] = True
        self._terrain_changed()
        self._opened.remove(id)
        self.record_rule_event('close', actor, {'actor': actor, 'source': id, 'rule': rule_id, 'success': True}, '')

    def send_signal(self, target, payload, actor, rule_id):
        fields = {'actor': actor, 'source': target, 'rule': rule_id}
        self.record_rule_event('signal', actor, {**fields, 'name': self.nodes[target]['properties']['name'], 'fields': payload['fields']}, '')

    def _log(self, kind, actor='', source='', fields=None):
        record = {'time': self.time, 'kind': kind, 'actor_id': actor, 'source_id': source, **(fields or {})}
        self.world_events.append(record)
        if actor:
            self._turns[actor]['events'].append(record.copy())

    def occupant(self, actor, cell):
        layer = bits(self.properties(actor))
        if not layer:
            return ''
        for id, node in self.nodes.items():
            if id == actor or not self.exists(id):
                continue
            p = node['properties']
            if node['type'] == 'terrain':
                if not p['kind'] or cell not in p['cells']:
                    continue
            elif node['type'] in ('character', 'camera'):
                if p['position'] != cell:
                    continue
            else:
                continue
            if layer & bits(p):
                return id
        return ''

    def _terrain_changed(self):
        self._terrain_version += 1
        self._vision_obstacles.clear()

    def vision_cells(self, id):
        if not self.exists(id):
            return set()
        p = self.properties(id)
        layer = p['collision_layer']
        if layer not in self._vision_obstacles:
            blocked = set()
            for node in self.nodes.values():
                if node['type'] == 'terrain':
                    terrain = node['properties']
                    if terrain['kind'] and layer & bits(terrain):
                        blocked.update(terrain['cells'])
            self._vision_obstacles[layer] = frozenset(blocked)
        key = (p['position'], p['facing'], p['vision_range'], p['vision_angle'], p['awareness_range'], layer, self._terrain_version)
        if id not in self._vision_cache or self._vision_cache[id][0] != key:
            self._vision_cache[id] = key, vision(self.size, p['position'], p['facing'], p['vision_range'],
                                                 p['vision_angle'], p['awareness_range'], self._vision_obstacles[layer])
        return self._vision_cache[id][1]
