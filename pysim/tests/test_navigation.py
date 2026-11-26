"""Frozen 8fc1f06 navigation/runtime algorithms independently check K1–K4."""
from copy import deepcopy
from random import Random
import json
import os

import pytest

from pysim.behavior import Behavior, Navigation
from navigation_reference import Behavior as OldBehavior, Navigation as OldNavigation
from test_gateway import hosts


def test_110000_old_new_queries():
    rng = Random(20261126)
    differences, paths, escapes = [], 0, 0
    for map_index in range(1000):
        size = rng.randint(3, 12), rng.randint(3, 12)

        def cell():
            return rng.randrange(size[0]), rng.randrange(size[1])

        terrain = {(x, y) for y in range(size[1]) for x in range(size[0]) if rng.random() < .13}
        occupants = {cell() for _ in range(rng.randrange(5))}
        actions = [{'name': name, 'quota': rng.randint(1, 10)}
                   for direction, name in enumerate(('up', 'down', 'left', 'right')) if (map_index % 16) & (1 << direction)]
        nav = Navigation(size, (0, 0), actions, terrain, occupants)
        version, targets = 0, [cell() for _ in range(24)]
        for query in range(100):
            if query % 17 == 0:
                terrain.symmetric_difference_update({cell()})
                version += 1
            if query % 13 == 0:
                occupants = {cell() for _ in range(rng.randrange(5))}
            origin = cell()
            nav.update(origin, version, occupants)
            old = OldNavigation(size, origin, actions, terrain, occupants)
            actual, expected = nav.path(targets[(query // 8) % 24]), old.path(targets[(query // 8) % 24])
            paths += 1
            if actual != expected and len(differences) < 8:
                differences.append((map_index, query, actual, expected))
            if query % 10 == 0:
                enemies = [cell(), cell()]
                actual, expected = nav.flee(enemies), old.flee(enemies)
                escapes += 1
                if actual != expected and len(differences) < 8:
                    differences.append((map_index, query, actual, expected))
    assert (paths, escapes) == (100000, 10000)
    assert differences == []


def test_runtime_knowledge_and_overlapping_terrain(generated):
    import json
    cases = json.loads((generated[0] / 'behavior_oracles.json').read_text())
    props = deepcopy(cases[0]['properties'])
    props.update(position=[2, 2], independent_occupy=True, collision_layer=2,
                 route=[{'cell': [5, 2], 'wait': 0}, {'cell': [1, 5], 'wait': 0}])
    tree = {'type': 'selector', 'children': [
        {'type': 'sequence', 'children': [{'type': 'see_enemy', 'max_distance': 0}, {'type': 'chase'}]},
        {'type': 'patrol'}]}
    terrain = [{'id': name, 'properties': {'independent_occupy': True, 'collision_layer': 2,
                'cells': [[3, 2], [3, y]]}} for name, y in [('a', 3), ('b', 4)]]
    for level in ('local', 'map', 'global'):
        props['observation_level'] = level
        runtime, old = Behavior((7, 7), props, tree, terrain), OldBehavior((7, 7), props, tree, terrain)
        for tick in range(60):
            seen = {'characters': [], 'cameras': [], 'terrain': []}
            observation = {'time': tick * 60, 'self': {'position': [2 + tick % 3, 2], 'carried': [],
                'last_action': {'action': 'wait', 'success': tick % 4 != 0}},
                'visible_cells': [], 'seen': seen,
                'actions': [{'name': a['name'], 'enabled': True} for a in props['actions']]}
            if tick % 4 != 3:
                observation['visible_cells'] = [[3, 2], [3, 3], [3, 4]]
                if tick % 4 != 1:
                    seen['terrain'].append({'terrain': 'a', 'cell': [3, 2], 'blocked': True})
            if tick % 5 < 3:
                seen['characters'].append({'id': 'enemy', 'faction': 'blue', 'position': [5, 2], 'blocked': True})
            if level == 'global':
                removed = [[{'terrain': 'a', 'cell': [3, 2]}], [{'terrain': 'b', 'cell': [3, 2]}],
                           [{'terrain': 'a', 'cell': [3, 2]}, {'terrain': 'b', 'cell': [3, 2]}], []][tick % 4]
                observation['global'] = {'characters': seen['characters'], 'cameras': [],
                                         'terrain': {'destroyed': [], 'open': removed}}
            assert runtime.choose(observation) == old.choose(observation), (level, tick)
            assert runtime.snapshot() == old.snapshot(), (level, tick)


def test_target_eviction_and_resuming():
    actions = [{'name': n} for n in ('up', 'down', 'left', 'right')]
    nav = Navigation((10, 10), (1, 1), actions, set(), set())
    for repeat in range(2):
        for index in range(Navigation.MAX_TARGETS + 8):
            target, origin = (index % 10, index // 10), ((index + repeat) % 10, 9)
            nav.update(origin, 0, set())
            assert nav.path(target) == OldNavigation((10, 10), origin, actions, set(), set()).path(target)


def test_layer_vision_cache_against_fresh_obstacles(generated):
    from pysim import load_scene
    from pysim.cells import bits, vision
    from pysim.kernel import Kernel
    folder, cases = generated
    case = next(c for c in cases if c['scenario'] == 'logic_close')
    kernel = Kernel(load_scene(case['export']).export())
    for stage in range(8):
        if stage == 1:
            kernel.open_terrain('terrain', '', 'rule_1')
        elif stage == 2:
            kernel.properties('character')['position'] = (2, 1)
            kernel.close_terrain('terrain', '', 'rule_2')
        elif stage == 3:
            kernel.properties('character')['position'] = (1, 1)
            kernel.close_terrain('terrain', '', 'rule_2')
        elif stage == 4:
            kernel.properties('character_2')['collision_layer'] = 1 << 31
        elif stage == 5:
            kernel.properties('character')['facing'] = 'down'
        elif stage in (6, 7):
            kernel.open_terrain('terrain', '', 'rule_1')
        for actor in kernel.actors:
            p = kernel.properties(actor)
            blocked = {cell for n in kernel.nodes.values() if n['type'] == 'terrain'
                       and n['properties']['kind'] and p['collision_layer'] & bits(n['properties'])
                       for cell in n['properties']['cells']}
            expected = vision(kernel.size, p['position'], p['facing'], p['vision_range'],
                              p['vision_angle'], p['awareness_range'], blocked)
            assert kernel.vision_cells(actor) == expected, (stage, actor)
            assert kernel.vision_cells(actor) == expected, (stage, actor, 'repeat')


@pytest.fixture(scope='session')
def navigation_results(generated):
    """A separately registered fixture preserves all legacy case-count assertions."""
    from conftest import ROOT
    folder, _ = generated
    internal = folder / (folder.name + '-navigation')
    internal.mkdir()
    (internal / 'templates.json').write_bytes((folder / 'templates.json').read_bytes())
    output = ROOT / '.godot/navigation-perf/parity' / folder.name
    panel = output / 'panel'
    panel.mkdir(parents=True)
    yield internal, panel
    internal_result = ROOT / '.godot/pysim-parity/results' / internal.name / 'case-40000.json'
    rows = [json.loads(path.read_text()) for path in panel.glob('*.json')]
    summary = {'scenario': 'behavior_navigation', 'internal': internal_result.exists(),
               'panel_sources': sorted(row['source'] for row in rows),
               'complete': internal_result.exists() and {r['source'] for r in rows} == {'godot', 'python'}}
    if internal_result.exists():
        record = json.loads(internal_result.read_text())
        summary['navigation_features'] = record['navigation_features']
        summary['internal_messages'] = record['messages']
        summary['matched'] = record['matched'] and all(row['matched'] for row in rows)
    summary['panel_messages'] = {row['source']: row['messages'] for row in rows}
    (output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    (ROOT / '.godot/navigation-perf/parity-summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    if os.environ.get('PYSIM_REQUIRE_GODOT') == '1':
        assert summary['complete'] and summary['matched']
        assert summary['navigation_features'] == ['blocked_guards', 'chase', 'flee', 'scattered_routes', 'timed_close', 'timed_open']


def test_navigation_internal_parity(godot, generated, navigation_results, logic_coverage):
    from test_parity import test_phase_two_fixed
    case = json.loads((generated[0] / 'navigation-case.json').read_text())
    test_phase_two_fixed(godot, (navigation_results[0], [case]), case['scenario'], logic_coverage)


@pytest.mark.parametrize('kind', ['godot', 'python'])
def test_navigation_panel_parity(godot, generated, navigation_results, hosts, kind):
    from test_gateway_parity import test_both_simulation_processes_through_the_panel
    case = json.loads((generated[0] / 'navigation-case.json').read_text())
    test_both_simulation_processes_through_the_panel(godot, (generated[0], [case]), hosts,
                                                  navigation_results[1], kind, 0)
