"""Seeded wander behavior and wire validation without a Godot process."""
from copy import deepcopy
import json

import pytest
from pysim import Scene, Session
from pysim.behavior import Behavior
from pysim.protocol import encode
from pysim.splitmix64 import SplitMix64

from conftest import ROOT
from protocol_contract import validate
from test_scene import example, node, reject


def test_shared_splitmix64_words():
    vectors = json.loads((ROOT / 'tests/fixtures/splitmix64.json').read_text())
    for sample in vectors:
        state = sample['seed']
        if 'action_priority' in sample:
            state = SplitMix64.actor_state(sample['seed'], sample['action_priority'])
            assert state == sample['state']
        stream = SplitMix64(state)
        indexed = SplitMix64(state)
        for high, low in sample['words']:
            assert stream.next_word() == high << 32 | low
            assert indexed.index(7) == high % 7


def test_actor_seed_pairs_select_distinct_states_and_streams():
    states = {SplitMix64.actor_state(seed, priority) for seed in range(21) for priority in range(1, 11)}
    assert len(states) == 210
    first = SplitMix64(SplitMix64.actor_state(5, 2))
    second = SplitMix64(SplitMix64.actor_state(6, 1))
    for _ in range(5):
        assert first.next_word() != second.next_word()


def test_wander_filters_candidates_and_consumes_words_in_order():
    area = {(2, 2), (2, 1), (2, 3), (3, 2)}
    props = node('character', position=[2, 2], wander_area='area')['properties']
    tree = {'type': 'wander'}
    observation = {'time': 0, 'self': {'position': [1, 1], 'last_action': {}},
                   'seen': {'characters': [], 'cameras': [], 'terrain': []}, 'visible_cells': [], 'actions': []}
    runtime = Behavior((7, 7), props, tree, [], area, 0)
    assert runtime.choose(observation) == 'right'
    observation['self']['position'] = [2, 2]
    # Outside-area recovery does not draw; no previous direction skips inertia.
    stream = SplitMix64(0)
    moves = ['up', 'down', 'right']
    assert runtime.choose(observation) == moves[stream.index(3)]
    observation['self']['last_action'] = {'action': 'right', 'success': True}
    stream.index(100)
    assert runtime.choose(observation) == moves[stream.index(3)]  # Default inertia is zero.
    keep = Behavior((7, 7), {**props, 'wander_inertia': 100}, tree, [], area, 0)
    assert keep.choose(observation) == 'right'
    assert keep.snapshot()['path'] == ['wander']
    observation['seen']['cameras'] = [{'blocked': True, 'position': [3, 2]}]
    observation['seen']['terrain'] = [{'blocked': True, 'cell': [2, 1]}]
    assert keep.choose(observation) == 'down'
    observation['seen']['terrain'].append({'blocked': True, 'cell': [2, 3]})
    assert keep.choose(observation) == 'wait'
    observation['seen'] = {'characters': [], 'cameras': [], 'terrain': []}
    observation['visible_cells'] = [[2, 1], [2, 3]]
    restricted = Behavior((7, 7), {**props, 'actions': [{'name': 'wait', 'quota': 1}]}, tree, [], area, 0)
    assert restricted.choose(observation) == 'wait'
    selector = {'type': 'selector', 'children': [tree, {'type': 'act', 'action': 'left'}]}
    no_reference = Behavior((7, 7), {**props, 'wander_area': ''}, selector, [])
    observation['actions'] = [{'name': 'left', 'enabled': True}]
    assert no_reference.choose(observation) == 'left'


def wander_scene(second=False):
    scene = example()
    scene['grid'].update(rows=8, columns=8)
    scene['nodes'].extend([
        node('behaviorTree', root={'type': 'wander'}),
        node('area', cells=[[x, y] for y in range(1, 5) for x in range(1, 5)]),
        node('character', 'walker', name='walker', position=[2, 2], action_priority=2,
             controller='behaviorTree', behavior='behaviorTree', wander_area='area', wander_inertia=65),
    ])
    if second:
        scene['nodes'].extend([
            node('area', 'other_area', name='other area', cells=[[x, y] for y in range(5, 8) for x in range(5, 8)]),
            node('character', 'other', name='other', position=[6, 6], action_priority=3,
                 controller='behaviorTree', behavior='behaviorTree', wander_area='other_area'),
        ])
    return scene


def trajectory(session, actor='walker', steps=20):
    return [row for _ in range(steps) for row in session.actions({'character': 'wait'})[0]['world']['events']
            if row['kind'] == 'action' and row['actor'] == actor]


def test_session_seed_reset_and_actor_stream_independence():
    session = Session(Scene(wander_scene()))
    session.start(True, seed=2147483647)
    original = trajectory(session)
    session.reset(seed=2147483647)
    assert trajectory(session) == original
    session.reset(seed=0)
    assert trajectory(session) != original
    episode = session.reset()[0]['episode']
    fallback = trajectory(session)
    session.reset(seed=episode)
    assert trajectory(session) == fallback
    extra = Session(Scene(wander_scene(second=True)))
    extra.start(True, seed=2147483647)
    assert trajectory(extra) == original
    assert any(row['action'] != 'wait' for row in original)


def test_default_episode_seeds_do_not_repeat_another_guards_wander_trace():
    scene = example()
    scene['grid'].update(rows=12, columns=12)
    scene['nodes'].append(node('behaviorTree', root={'type': 'wander'}))
    for suffix, center, priority in [('a', 2, 2), ('b', 8, 3)]:
        area = f'area_{suffix}'
        cells = [[x, y] for y in range(center - 1, center + 2) for x in range(center - 1, center + 2)]
        scene['nodes'].extend([
            node('area', area, name=area, cells=cells),
            node('character', f'guard_{suffix}', name=f'guard {suffix}', position=[center, center],
                 action_priority=priority, controller='behaviorTree', behavior='behaviorTree',
                 wander_area=area, wander_inertia=65),
        ])
    session = Session(Scene(scene))
    assert session.start(True)[0]['episode'] == 1
    first = [row['action'] for row in trajectory(session, 'guard_b', steps=30)]
    assert session.reset()[0]['episode'] == 2
    second = [row['action'] for row in trajectory(session, 'guard_a', steps=30)]
    assert len(first) == len(second) == 30
    assert first != second


@pytest.mark.parametrize('bad', [-1, 2147483648, False, None, 1.0, '1'])
def test_wire_seed_diagnostics_do_not_change_session(bad):
    session = Session(Scene(wander_scene()))
    message = {'type': 'start', 'world_state': True, 'seed': bad}
    expected = {'type': 'error', 'code': 'invalid_message', 'message': 'seed 必须为 0–2147483647 的整数。', 'field': 'seed'}
    assert session.exchange_line(encode(message)) == [encode(expected)]
    assert session.episode == 0
    validate(expected, 'serverMessage')
    session.start(seed=0)
    assert session.receive({'type': 'reset', 'seed': bad}) == [expected]
    assert session.episode == 1 and session.pending == ['character']


def test_scene_wander_export_validation():
    raw = wander_scene()
    assert Scene(raw).export() == raw
    changed = deepcopy(raw)
    changed['nodes'][-1]['properties']['wander_area'] = 'character'
    reject(changed, 'NODE_REFERENCE', 'nodes[3].properties.wander_area')
    changed = deepcopy(raw)
    changed['nodes'][-1]['properties']['wander_inertia'] = 101
    reject(changed, 'PROPERTY_RANGE', 'nodes[3].properties.wander_inertia')
