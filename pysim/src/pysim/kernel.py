"""Deterministic runtime; input is an owned, validated Scene export."""
from copy import deepcopy
from .cells import MOVES, add, bits, contains, vision


class Kernel:
    UNITS_PER_TICK = 60

    def __init__(self, scene):
        self.time = 0
        self.size = scene['grid']['columns'], scene['grid']['rows']
        self.nodes = {n['id']: deepcopy(n) for n in scene['nodes']}
        self.actors = sorted((n['id'] for n in self.nodes.values() if n['type'] == 'character'), key=lambda id: self.properties(id)['action_priority'])
        self.waiting, self.world_events = [], []
        self._turns = {id: {'due': 0, 'action': '', 'events': [], 'carried': [], 'target': {}, 'last_action': {}} for id in self.actors}
        self._removed, self._opened = set(), set()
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
            if kind in ('camera', 'detection'):
                self._detected[id] = set()
            if kind == 'jump':
                p['start'], p['end'] = tuple(p['start']), tuple(p['end'])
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

    def initial_cells(self, id):
        return self._initial_terrain[id]

    def camera_frame(self, id):
        return self._camera_frames[id]

    def terrain_was_opened(self, id):
        return id in self._opened

    def display_cells(self, id):
        p = self.properties(id)
        return p['detection_action'][self.camera_frame(id)]['cells'] if self.nodes[id]['type'] == 'camera' else p['cells']

    def available_actions(self, id):
        result = []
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
        return result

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
        return min((self.time // 60 + 1) * 60, *(self._turns[id]['due'] for id in self.actors))

    def advance_to(self, deadline):
        if self.waiting:
            return
        while self.next_time() <= deadline:
            self.time = self.next_time()
            if self.time % 60 == 0:
                self._switch_camera_frames()
                self._update_detection()
                self._run_timers()
            for id in self.actors:
                if self._turns[id]['due'] == self.time:
                    self._complete(id)
                    self._update_detection()
            self._update_detection()
            self._request_actions()
            if self.waiting:
                return
        self.time = deadline

    def _request_actions(self):
        automatic = []
        for id in self.actors:
            if self._turns[id]['due'] != self.time:
                continue
            self.waiting.append(id)
            if self.properties(id)['controller'] != 'formatInput':
                automatic.append(id)
        for id in automatic:
            accepted = self.submit(id, 'wait')
            assert accepted

    def _complete(self, id):
        turn, p = self._turns[id], self.properties(id)
        action, target = turn['action'], turn['target']
        success, details, trigger = True, {}, ''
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
                trigger = obj['pickup_event_trigger']
            else:
                if kind == 'terrain':
                    obj['cells'].remove(target['cell'])
                else:
                    self._removed.add(target['id'])
                    self._detected.pop(target['id'], None)
                trigger = obj['destroy_event_trigger']
        record = {'time': self.time, 'kind': 'action', 'actor_id': id, 'action': action, 'success': success, **details}
        if target:
            record['target'] = target['id']
            if action == 'destroy' and self.nodes[target['id']]['type'] == 'terrain':
                record['cell'] = target['cell']
        turn['events'].append(record)
        turn['last_action'] = record
        self.world_events.append(record.copy())
        turn['action'] = ''
        if trigger:
            self._execute_trigger(trigger, id)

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
            if node['type'] not in ('camera', 'detection') or not self.exists(node['id']):
                continue
            p, id = node['properties'], node['id']
            cells = self.display_cells(id)
            for actor in self.actors:
                if self.properties(actor)['faction'] == p['faction']:
                    continue
                inside = self.properties(actor)['position'] in cells
                if inside == (actor in self._detected[id]):
                    continue
                if inside:
                    self._detected[id].add(actor)
                else:
                    self._detected[id].remove(actor)
                self._log('enter' if inside else 'exit', actor, id)
                self._execute_trigger(p['enemy_enter_event_trigger' if inside else 'enemy_exit_event_trigger'], actor)

    def _run_timers(self):
        tick = self.time // 60
        for node in self.nodes.values():
            if node['type'] != 'timer' or tick % node['properties']['interval'] != 0:
                continue
            self._log('timer', '', node['id'])
            for event in node['properties']['events']:
                self._execute_event(event)

    def _execute_trigger(self, id, actor=''):
        if not id:
            return
        self._log('event_trigger', actor, id)
        for event in self.properties(id)['events']:
            self._execute_event(event, actor)

    def _execute_event(self, id, actor=''):
        node = self.nodes[id]
        self._log('event', actor, id)
        if node['type'] == 'passEvent':
            for terrain in self.nodes.values():
                if terrain['type'] != 'terrain' or not terrain['properties']['kind']:
                    continue
                p = terrain['properties']
                if p['pass_event'] == id and p['independent_occupy']:
                    p['independent_occupy'] = False
                    self._opened.add(terrain['id'])
                    self._log('open', actor, terrain['id'])
        else:
            for row in node['properties']['signals']:
                self._log('notice', actor, row['target'], {'event': id, 'text': row['payload']['message']})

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

    def vision_cells(self, id):
        p, blocked = self.properties(id), set()
        for node in self.nodes.values():
            if node['type'] == 'terrain':
                terrain = node['properties']
                if terrain['kind'] and p['collision_layer'] & bits(terrain):
                    blocked.update(terrain['cells'])
        args = (self.size, p['position'], p['facing'], p['vision_range'], p['vision_angle'], p['awareness_range'], frozenset(blocked))
        if id not in self._vision_cache or self._vision_cache[id][0] != args:
            self._vision_cache[id] = args, vision(*args)
        return self._vision_cache[id][1]
