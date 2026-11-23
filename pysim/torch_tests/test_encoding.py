from copy import deepcopy
import pytest
import torch
from pysim import Scene, Session, load_scene
from pysim.rl import ACTIONS, ACTION_INDEX, CHANNELS, FEATURES, ObservationEncoder
from conftest import ROOT, node


def raw_observation(scene, actor='character'):
    return next(a['observation'] for a in Session(scene).start()[0]['agents'] if a['character'] == actor)


def assert_same(a, b):
    assert torch.equal(a.grid.cpu(), b.grid.cpu())
    assert torch.equal(a.features.cpu(), b.features.cpu())
    assert torch.equal(a.action_mask.cpu(), b.action_mask.cpu())


def test_map_area_includes_only_rule_references(device):
    path = ROOT / 'pysim/examples/redblue/pursuit_easy_wander.simscene.json'
    scene = load_scene(path)
    raw = scene.export()
    goal_rule = next(item for item in raw['nodes'] if item['type'] == 'rule'
                     and any(trigger['type'] == 'area_enter' for trigger in item['properties']['when']))
    goal = goal_rule['properties']['when'][0]['area']
    goal_cells = next(item['properties']['cells'] for item in raw['nodes'] if item['id'] == goal)
    guard = next(item for item in raw['nodes'] if item['type'] == 'character' and item['properties']['faction'] == 'blue')
    wander = guard['properties']['wander_area']
    wander_cells = next(item['properties']['cells'] for item in raw['nodes'] if item['id'] == wander)
    channel = CHANNELS.index('map_area')

    def areas(value):
        grid = ObservationEncoder(value, 'character', device=device).encode(raw_observation(value)).grid
        return {(x, y) for y, x in torch.nonzero(grid[channel]).tolist()}

    assert areas(scene) == set(map(tuple, goal_cells))
    goal_rule['properties']['when'] = [{'type': 'area_exit', 'area': wander}]
    assert areas(Scene(raw)) == set(map(tuple, wander_cells))
    raw['nodes'].remove(goal_rule)
    assert areas(Scene(raw)) == set()


def test_patrol_and_key_door_map_area_keeps_previous_cells(device):
    folder = ROOT / 'pysim/examples'
    patrol = [folder / f'redblue/{family}_{tier}.simscene.json'
              for family in ('intrusion', 'pursuit', 'assault') for tier in ('easy', 'medium', 'hard')]
    for path in [*patrol, folder / 'key_door.simscene.json']:
        scene = load_scene(path)
        observation = raw_observation(scene)
        grid = ObservationEncoder(scene, 'character', device=device).encode(observation).grid
        nodes = scene.export()['nodes']
        actor = next(item['properties'] for item in nodes if item['id'] == 'character')
        legacy_cells = {tuple(cell) for item in nodes if item['type'] == 'area'
                        for cell in item['properties']['cells']} if actor['observation_level'] != 'local' else set()
        assert {(x, y) for y, x in torch.nonzero(grid[CHANNELS.index('map_area')]).tolist()} == legacy_cells, path.name


@pytest.mark.parametrize('level', ['local', 'map', 'global'])
def test_hidden_initial_actors_never_enter_static_features(example_scene, device, level):
    raw = example_scene.export()
    own = next(n['properties'] for n in raw['nodes'] if n['id'] == 'character')
    own.update(position=[0, 0], observation_level=level, vision_range=1, awareness_range=0, collision_layer=4294967295, collision_mask=1 << 31)
    enemy = next(n['properties'] for n in raw['nodes'] if n['id'] == 'character_2')
    enemy['position'] = [4, 4]
    first = Scene(raw)
    raw['nodes'].append(node('terrain', 'wall', kind='wall_preset', cells=[[3, 3]], collision_layer=2))
    raw['nodes'].append(node('object', 'item', position=[3, 4]))
    second = Scene(raw)
    a = ObservationEncoder(first, 'character', device=device).encode(raw_observation(first))
    b = ObservationEncoder(second, 'character', device=device).encode(raw_observation(second))
    assert a.grid.shape == (36, 5, 5) and a.features.shape == (108,) and a.grid.dtype == torch.float32
    assert a.grid.device.type == device and b.action_mask.dtype == torch.bool
    if level == 'local': assert_same(a, b)
    else:
        assert b.grid[CHANNELS.index('map_terrain'), 3, 3] == 1
        assert b.grid[CHANNELS.index('map_object'), 4, 3] == 1
    # Same visible observation, different hidden initial character positions / count.
    observation = raw_observation(second)
    changed = deepcopy(raw)
    next(n['properties'] for n in changed['nodes'] if n['id'] == 'character_2')['position'] = [4, 3]
    changed['nodes'].append(node('character', 'extra', name='extra', position=[4, 4], action_priority=3, independent_occupy=False))
    assert_same(b, ObservationEncoder(Scene(changed), 'character', device=device).encode(observation))
    for bit in range(32): assert b.features[FEATURES.index(f'layer_{bit}')] == 1
    assert b.features[FEATURES.index('mask_31')] == 1


@pytest.mark.parametrize('level', ['local', 'map', 'global'])
def test_runtime_changes_respect_level_and_visible_updates(example_scene, device, level):
    raw = example_scene.export()
    own = next(n['properties'] for n in raw['nodes'] if n['id'] == 'character')
    own.update(position=[0, 0], observation_level=level, vision_range=1, awareness_range=0, independent_occupy=True)
    enemy = next(n['properties'] for n in raw['nodes'] if n['id'] == 'character_2')
    enemy.update(position=[4, 4], controller='formatInput', behavior='')
    raw['nodes'] += [node('rule', 'opening', name='opening', when=[{'type': 'picked_up', 'object': 'key'}], actions=[{'type': 'open', 'terrain': 'wall'}]),
                     node('terrain', 'wall', kind='wall_preset', cells=[[3, 3]], collision_layer=2),
                     node('object', 'key', position=[4, 4])]
    scene = Scene(raw)
    peers = [Session(scene), Session(scene)]
    for peer in peers: peer.start(True)
    messages = [peer.actions({'character': 'wait', 'character_2': action})[0] for peer, action in zip(peers, ['wait', 'pick'])]
    assert messages[0]['world'] != messages[1]['world']
    observations = [next(a['observation'] for a in m['agents'] if a['character'] == 'character') for m in messages]
    encoder = ObservationEncoder(scene, 'character', device=device)
    original, updated = map(encoder.encode, observations)
    if level == 'global':
        assert original.grid[CHANNELS.index('global_terrain_blocked'), 3, 3] == 1
        assert updated.grid[CHANNELS.index('global_terrain_blocked'), 3, 3] == 0
        assert updated.grid[CHANNELS.index('global_terrain'), 3, 3] == 1
        changed = deepcopy(observations[1])
        changed['global']['terrain'] = {'destroyed': [{'terrain': 'wall', 'cell': [3, 3]}], 'open': []}
        assert encoder.encode(changed).grid[CHANNELS.index('global_terrain'), 3, 3] == 0
    else:
        assert observations[0] == observations[1]
        assert_same(original, updated)
    changed = deepcopy(observations[0])
    changed['visible_cells'].append([3, 3])
    changed['seen']['terrain'].append({'terrain': 'wall', 'kind': 'wall_preset', 'cell': [3, 3], 'blocked': True})
    assert encoder.encode(changed).grid[CHANNELS.index('seen_terrain_blocked'), 3, 3] == 1
    assert original.grid[CHANNELS.index('seen_terrain_blocked'), 3, 3] == 0


def test_faction_sharing_merges_existing_channels_without_double_counting(example_scene, device):
    raw = example_scene.export()
    own = node('character', 'character', position=[0, 0], facing='right', vision_range=2, vision_angle=1,
               awareness_range=0, controller='formatInput')
    raw['nodes'] = [
        own,
        node('character', 'visible_enemy', name='visible enemy', position=[1, 0], faction='blue', action_priority=2),
        node('character', 'ally', name='ally', position=[4, 4], facing='up', vision_range=1, action_priority=3),
        node('character', 'remote_enemy', name='remote enemy', position=[4, 3], faction='blue', action_priority=4),
        node('camera', 'ally_camera', name='ally camera', position=[0, 4], faction='red',
             detection_action=[{'ticks': 1, 'cells': [[2, 4], [3, 4]]}]),
        node('camera', 'enemy_camera', name='enemy camera', position=[2, 4], independent_occupy=True, collision_layer=2),
        node('object', 'item', position=[2, 4]),
        node('terrain', 'wall', kind='wall_preset', cells=[[3, 4]], collision_layer=2),
    ]
    disabled = Scene(raw)
    before = raw_observation(disabled)
    assert 'faction' not in before
    base = ObservationEncoder(disabled, 'character', device=device).encode(before)

    own['properties']['faction_sharing'] = True
    enabled = Scene(raw)
    observation = raw_observation(enabled)
    encoder = ObservationEncoder(enabled, 'character', device=device)
    shared = encoder.encode(observation)
    assert_same(base, encoder.encode({key: value for key, value in observation.items() if key != 'faction'}))
    assert torch.equal(base.features, shared.features) and torch.equal(base.action_mask, shared.action_mask)
    assert shared.grid.shape == (36, 5, 5) and shared.features.shape == (108,)
    for channel, x, y in [('visible', 3, 4), ('seen_ally', 4, 4), ('seen_enemy', 4, 3),
                          ('seen_actor_blocked', 4, 3), ('seen_health', 4, 3), ('seen_object', 2, 4),
                          ('seen_ally_camera', 0, 4), ('seen_enemy_camera', 2, 4), ('seen_camera_blocked', 2, 4)]:
        index = CHANNELS.index(channel)
        assert base.grid[index, y, x] == 0 and shared.grid[index, y, x] == 1
    assert shared.grid[CHANNELS.index('seen_health'), 0, 1] == base.grid[CHANNELS.index('seen_health'), 0, 1] == 1
    for channel in ('seen_terrain', 'seen_terrain_blocked'):
        assert torch.equal(base.grid[CHANNELS.index(channel)], shared.grid[CHANNELS.index(channel)])


def test_fixed_actions_masks_costs_and_snapshot_independence(example_scene, device):
    assert ACTIONS == ('up', 'down', 'left', 'right', 'wait', 'pick', 'destroy', 'jump', 'attack')
    observation = raw_observation(example_scene)
    encoder = ObservationEncoder(example_scene, 'character', device=device)
    encoded = encoder.encode(observation, elapsed=30)
    assert encoded.action_mask.cpu().tolist() == [next((a['enabled'] for a in observation['actions'] if a['name'] == name), False) for name in ACTIONS]
    assert encoded.features[FEATURES.index('elapsed_ticks')] == 0.5
    for action in observation['actions']:
        assert encoded.features[FEATURES.index('cost_' + action['name'])].item() == pytest.approx(action['cost'] / 100)
    encoded.grid.zero_()
    encoded.features.zero_()
    encoded.action_mask.zero_()
    assert encoder.encode(observation).grid[CHANNELS.index('home')].sum() == 1
    assert encoder.encode(observation).action_mask[ACTION_INDEX['attack']]


def test_global_channel_reblocks_after_rule_close(example_scene, device):
    from pysim.rl import ACTION_INDEX, BatchEnv
    raw = example_scene.export()
    own = next(n['properties'] for n in raw['nodes'] if n['id'] == 'character')
    own.update(position=[0, 0], observation_level='global', vision_range=1, awareness_range=0, independent_occupy=True)
    enemy = next(n['properties'] for n in raw['nodes'] if n['id'] == 'character_2')
    enemy.update(position=[4, 4], controller='directInput', behavior='')
    raw['nodes'] += [node('terrain', 'wall', kind='wall_preset', cells=[[3, 3]], collision_layer=2),
                     node('rule', 'opening', name='opening', when=[{'type': 'every', 'ticks': 1}], max_runs=1, actions=[{'type': 'open', 'terrain': 'wall'}]),
                     node('rule', 'closing', name='closing', when=[{'type': 'every', 'ticks': 2}], actions=[{'type': 'close', 'terrain': 'wall'}])]
    env = BatchEnv(Scene(raw), device=device, auto_reset=False)
    channel = CHANNELS.index('global_terrain_blocked')
    assert env.observe().grid[0, 0, channel, 3, 3] == 1
    actions = torch.tensor([[ACTION_INDEX['wait']]], dtype=torch.int64, device=device)
    assert env.step(actions).observation.grid[0, 0, channel, 3, 3] == 0
    result = env.step(actions)
    assert result.observation.grid[0, 0, channel, 3, 3] == 1
    assert result.infos[0]['world']['state']['terrain']['open'] == []
    env.close()
