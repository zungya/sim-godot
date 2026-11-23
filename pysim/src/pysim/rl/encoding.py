"""Fixed, lossy policy features drawn only from each actor's permitted inputs."""
from dataclasses import dataclass
import torch
from ..cells import bits
from ..scene import ACTIONS as STANDARD_ACTIONS, SCHEMA

ACTIONS = (*STANDARD_ACTIONS, 'attack')
ACTION_INDEX = {name: index for index, name in enumerate(ACTIONS)}
CHANNELS = (
    'visible', 'self', 'seen_ally', 'seen_enemy', 'seen_actor_blocked', 'seen_health',
    'seen_object', 'seen_ally_camera', 'seen_enemy_camera', 'seen_camera_blocked',
    'seen_terrain', 'seen_terrain_blocked', 'home', 'route', 'route_wait',
    'map_terrain', 'map_terrain_blocked', 'map_object', 'map_ally_camera',
    'map_enemy_camera', 'map_camera_blocked', 'map_ally_detection', 'map_enemy_detection',
    'map_jump_start', 'map_jump_end', 'map_area',
    'global_ally', 'global_enemy', 'global_actor_blocked', 'global_health', 'global_object',
    'global_ally_camera', 'global_enemy_camera', 'global_camera_blocked',
    'global_terrain', 'global_terrain_blocked',
)
FEATURES = (
    'time_ticks', 'elapsed_ticks', 'x', 'y', 'quota', 'health', 'has_health', 'carried',
    'faction_red', 'facing_up', 'facing_down', 'facing_left', 'facing_right',
    'level_local', 'level_map', 'level_global', 'vision_range', 'vision_angle',
    'awareness_range', 'independent_occupy', 'has_last_action', 'last_success',
    'event_action_success', 'event_action_failure', 'event_enter', 'event_exit',
    *(f'layer_{bit}' for bit in range(32)), *(f'mask_{bit}' for bit in range(32)),
    *(f'cost_{name}' for name in ACTIONS), *(f'last_{name}' for name in ACTIONS),
)
_CHANNEL = {name: i for i, name in enumerate(CHANNELS)}
_FEATURE = {name: i for i, name in enumerate(FEATURES)}
_AREA_PARAMETERS = {
    spec['type']: tuple(param['name'] for param in spec['parameters']
                        if param['kind'] == 'node_ref' and 'area' in param['targets'])
    for category in SCHEMA['logic'].values() for spec in category
}


@dataclass(frozen=True)
class EncodedObservation:
    grid: torch.Tensor
    features: torch.Tensor
    action_mask: torch.Tensor


class ObservationEncoder:
    """One actor, one initial scene. World/reward messages are never accepted here."""
    def __init__(self, scene, actor_id, *, device='cpu'):
        exported = scene.export()
        actors = {n['id']: n['properties'] for n in exported['nodes'] if n['type'] == 'character'}
        if actor_id not in actors:
            raise ValueError(f'Unknown character: {actor_id}')
        self.actor_id, self.device = actor_id, torch.device(device)
        self.columns, self.rows = exported['grid']['columns'], exported['grid']['rows']
        self._props = actors[actor_id]
        self._level = self._props['observation_level']
        self._health = exported['rule']['health'] if exported['rule']['type'] == 'fps' else None
        self._static = torch.zeros((len(CHANNELS), self.rows, self.columns), dtype=torch.float32)
        self._put(self._static, 'home', self._props['position'])
        for point in self._props['route']:
            self._put(self._static, 'route', point['cell'])
            x, y = point['cell']
            self._static[_CHANNEL['route_wait'], y, x] += point['wait']
        self._terrain = []
        # Other characters never enter initial map features, even for global actors.
        if self._level != 'local':
            rule_areas = {row[name] for node in exported['nodes'] if node['type'] == 'rule'
                          for group in ('when', 'conditions', 'actions') for row in node['properties'][group]
                          for name in _AREA_PARAMETERS[row['type']]}
            for node in exported['nodes']:
                kind, p = node['type'], node['properties']
                if kind == 'terrain' and p['kind']:
                    blocked = bool(bits(self._props) & bits(p))
                    self._terrain.append((node['id'], p['cells'], blocked))
                    for cell in p['cells']:
                        self._put(self._static, 'map_terrain', cell)
                        if blocked: self._put(self._static, 'map_terrain_blocked', cell)
                elif kind == 'object':
                    self._put(self._static, 'map_object', p['position'])
                elif kind == 'camera':
                    side = 'ally' if p['faction'] == self._props['faction'] else 'enemy'
                    self._put(self._static, f'map_{side}_camera', p['position'])
                    if bits(self._props) & bits(p): self._put(self._static, 'map_camera_blocked', p['position'])
                elif kind == 'detection':
                    side = 'ally' if p['faction'] == self._props['faction'] else 'enemy'
                    for cell in p['cells']: self._put(self._static, f'map_{side}_detection', cell)
                elif kind == 'jump':
                    self._put(self._static, 'map_jump_start', p['start'])
                    self._put(self._static, 'map_jump_end', p['end'])
                elif kind == 'area' and node['id'] in rule_areas:
                    for cell in p['cells']: self._put(self._static, 'map_area', cell)

    @staticmethod
    def _put(grid, channel, cell, value=1.0):
        x, y = cell
        grid[_CHANNEL[channel], y, x] = value

    def _entities(self, grid, prefix, sensed):
        for actor in sensed['characters']:
            side = 'ally' if actor['faction'] == self._props['faction'] else 'enemy'
            self._put(grid, f'{prefix}_{side}', actor['position'])
            if actor['blocked']: self._put(grid, f'{prefix}_actor_blocked', actor['position'])
            if self._health is not None:
                x, y = actor['position']
                grid[_CHANNEL[f'{prefix}_health'], y, x] += actor['health'] / self._health
        for item in sensed['objects']: self._put(grid, f'{prefix}_object', item['position'])
        for camera in sensed['cameras']:
            side = 'ally' if camera['faction'] == self._props['faction'] else 'enemy'
            self._put(grid, f'{prefix}_{side}_camera', camera['position'])
            if camera['blocked']: self._put(grid, f'{prefix}_camera_blocked', camera['position'])

    def encode(self, observation, *, elapsed=0):
        grid = self._static.clone()
        own, p = observation['self'], self._props
        for cell in observation['visible_cells']: self._put(grid, 'visible', cell)
        self._put(grid, 'self', own['position'])
        seen = observation['seen']
        entities = seen
        if 'faction' in observation:
            faction = observation['faction']
            for cell in faction['visible_cells']: self._put(grid, 'visible', cell)
            entities = {}
            for kind in ('characters', 'objects', 'cameras'):
                known = {row['id'] for row in seen[kind]}
                entities[kind] = [*seen[kind], *(row for row in faction[kind] if row['id'] not in known)]
        self._entities(grid, 'seen', entities)
        for row in seen['terrain']:
            self._put(grid, 'seen_terrain', row['cell'])
            if row['blocked']: self._put(grid, 'seen_terrain_blocked', row['cell'])
        if self._level == 'global':
            sensed = observation['global']
            self._entities(grid, 'global', sensed)
            destroyed = {(r['terrain'], tuple(r['cell'])) for r in sensed['terrain']['destroyed']}
            opened = {(r['terrain'], tuple(r['cell'])) for r in sensed['terrain']['open']}
            for id, cells, blocked in self._terrain:
                for cell in cells:
                    key = id, tuple(cell)
                    if key in destroyed: continue
                    self._put(grid, 'global_terrain', cell)
                    if blocked and key not in opened: self._put(grid, 'global_terrain_blocked', cell)
        values = [0.0] * len(FEATURES)
        def set_value(name, value): values[_FEATURE[name]] = float(value)
        side = max(self.columns, self.rows)
        for name, value in (
            ('time_ticks', observation['time'] / 60), ('elapsed_ticks', elapsed / 60),
            ('x', own['position'][0] / max(1, self.columns - 1)),
            ('y', own['position'][1] / max(1, self.rows - 1)), ('quota', own['quota'] / 5),
            ('has_health', self._health is not None), ('carried', len(own['carried'])),
            ('faction_red', own['faction'] == 'red'), (f"facing_{own['facing']}", 1),
            (f'level_{self._level}', 1), ('vision_range', p['vision_range'] / side),
            ('vision_angle', p['vision_angle'] / 360), ('awareness_range', p['awareness_range'] / side),
            ('independent_occupy', p['independent_occupy']), ('has_last_action', bool(own['last_action'])),
        ): set_value(name, value)
        if self._health is not None: set_value('health', own['health'] / self._health)
        if own['last_action']:
            set_value('last_success', own['last_action']['success'])
            set_value('last_' + own['last_action']['action'], 1)
        for row in observation['events']:
            name = 'event_action_' + ('success' if row['success'] else 'failure') if row['kind'] == 'action' else 'event_' + row['kind']
            values[_FEATURE[name]] += 1
        for index in range(32):
            set_value(f'layer_{index}', bool(p['collision_layer'] & (1 << index)))
            set_value(f'mask_{index}', bool(p['collision_mask'] & (1 << index)))
        mask = torch.zeros(len(ACTIONS), dtype=torch.bool)
        for row in observation['actions']:
            mask[ACTION_INDEX[row['name']]] = row['enabled']
            set_value('cost_' + row['name'], row['cost'] / 100)
        return EncodedObservation(grid.to(self.device), torch.tensor(values, dtype=torch.float32, device=self.device), mask.to(self.device))
