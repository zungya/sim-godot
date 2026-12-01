"""Stateful node traces from the real Godot evaluator, plus navigation contracts."""
from copy import deepcopy
import json
import pytest
from pysim.behavior import Behavior, Navigation
from pysim.json_text import dumps


def test_godot_behavior_traces(generated):
    cases = json.loads((generated[0] / 'behavior_oracles.json').read_text())
    kinds = {'selector', 'sequence', 'invert', 'force_success', 'timeout', 'cooldown', 'see_enemy', 'has_memory', 'at', 'carrying', 'move_to', 'patrol', 'chase', 'flee', 'wait', 'act', 'forget'}
    assert {c['name'].split('/')[0] for c in cases} >= kinds | {'timeout_boundary', 'interruption', 'forget_retry', 'Patrol', 'Patrol guard', 'Stationary guard', 'Fleeing actor'}
    assert len(cases) == 115
    for case in cases:
        if case['name'].startswith('timeout_boundary/'):
            boundary = {step['observation']['time']: step['expected']['action'] for step in case['steps']}
            assert boundary[119] == 'wait' and boundary[120] == 'right'
        runtime = Behavior(tuple(case['size']), case['properties'], case['tree'], case['terrain'])
        for index, step in enumerate(case['steps']):
            action = runtime.choose(deepcopy(step['observation']))
            actual = {'action': action, 'state': runtime.snapshot()}
            assert dumps(actual) == dumps(step['expected']), (case['name'], index, actual, step['expected'])
            snapshot = runtime.snapshot()
            snapshot['memory'].clear()
            assert runtime.snapshot() == actual['state']


@pytest.mark.parametrize('directions,target,terrain,occupants,expected', [
    (['up', 'down', 'left', 'right'], (3, 1), set(), set(), {'distance': 2, 'action': 'up'}),
    (['right'], (0, 2), set(), set(), {'distance': -1, 'action': ''}),
    (['right'], (3, 2), {(3, 2)}, set(), {'distance': 1, 'action': 'right'}),
    (['right'], (4, 2), set(), {(3, 2)}, {'distance': 2, 'action': 'right'}),
    (['right'], (4, 2), {(3, 2)}, set(), {'distance': -1, 'action': ''}),
])
def test_navigation_permissions_and_ties(directions, target, terrain, occupants, expected):
    nav = Navigation((7, 7), (2, 2), [{'name': n} for n in directions], terrain, occupants)
    assert nav.path(target) == expected


def test_reverse_flee_search_respects_directed_actions_and_unreachable_terrain():
    nav = Navigation((7, 7), (2, 2), [{'name': n} for n in ('down', 'left', 'right', 'wait')], set(), set())
    assert nav.flee([(2, 3)]) == 'left'
    barrier = {(x, 1) for x in range(7)}
    nav = Navigation((7, 7), (2, 2), [{'name': n} for n in ('up', 'down', 'left', 'right')], barrier, set())
    assert nav.flee([(2, 0)]) == 'down'
