"""Protocol-visible rule outcomes without an installed Godot runtime."""
from test_scene import example, node
from pysim import Scene, Session


def scene(rule, count=2):
    data = example()
    data['grid'].update(columns=8, rows=8)
    data['rule'] = rule
    data['nodes'] = [node('character', f'c{i}', name=f'c{i}', position=[i, 0], faction='red' if i % 2 == 0 else 'blue', action_priority=i + 1, controller='formatInput', vision_angle=360, vision_range=20, independent_occupy=False) for i in range(count)]
    return data


def test_simultaneous_fatal_attacks_terminal_world_and_reset():
    s = Session(Scene(scene({'type': 'fps', 'health': 1, 'attack_quota': 1, 'attack_damage': 1})))
    initial = s.start(True)[0]
    ended = s.actions({'c0': 'attack', 'c1': 'attack'})[0]
    assert ended['reason'] == 'eliminated' and ended['time'] == 60
    assert [e['kind'] for e in ended['world']['events']] == ['action', 'action', 'eliminated', 'eliminated']
    assert all(not a['exists'] and a['health'] == 0 for a in ended['world']['state']['characters'])
    assert s.advance() == [] and s.observe(['c0'])[0]['code'] == 'episode_ended'
    reset = s.reset()[0]
    assert {**reset, 'episode': 1} == initial


def test_dead_observe_error_and_health_field_order():
    s = Session(Scene(scene({'type': 'fps', 'health': 1, 'attack_quota': 1, 'attack_damage': 1}, 3)))
    initial = s.start(True)[0]
    own = initial['agents'][0]['observation']['self']
    assert list(own) == ['id', 'faction', 'position', 'facing', 'quota', 'health', 'carried', 'last_action']
    request = s.actions({'c0': 'attack', 'c1': 'wait', 'c2': 'wait'})[0]
    assert [a['character'] for a in request['agents']] == ['c0', 'c2']
    assert s.observe(['c1']) == [{'type': 'error', 'code': 'eliminated', 'message': 'Character has been eliminated: c1', 'character': 'c1'}]
    observed = s.observe(['c0'])[0]['agents'][0]['observation']
    assert all(e['kind'] in ('action', 'enter', 'exit') for e in observed['events'])
    assert list(request['world']['state']['characters'][1]) == ['id', 'exists', 'position', 'facing', 'carried', 'health']


def test_runner_capture_finishes_other_actions_before_automatic_end():
    data = scene({'type': 'capture', 'catcher': 'blue'})
    for n in data['nodes']:
        n['properties']['independent_occupy'] = True
    data['nodes'][0]['properties']['actions'] = [{'name': 'right', 'quota': 1}, {'name': 'wait', 'quota': 1}]
    data['nodes'][1]['properties']['controller'] = 'directInput'
    s = Session(Scene(data))
    s.start(True)
    ended = s.actions({'c0': 'right'})[0]
    assert ended['reason'] == 'eliminated'
    assert [e['kind'] for e in ended['world']['events']] == ['action', 'eliminated', 'action']
    assert ended['world']['events'][0]['reason'] == 'blocked'
    assert ended['world']['state']['characters'][0]['position'] == [0, 0]


def test_shared_tree_has_per_actor_state_and_reset_rebuilds_it():
    data = scene({'type': 'none'}, 3)
    data['nodes'].append(node('behaviorTree', 'tree', name='tree', root={'type': 'sequence', 'children': [{'type': 'wait', 'ticks': 1}, {'type': 'act', 'action': 'right'}]}))
    for n in data['nodes'][1:3]:
        n['properties'].update(controller='behaviorTree', behavior='tree', quota=2 if n['id'] == 'c1' else 1)
    s = Session(Scene(data))
    initial = s.start()[0]
    baseline = {id: s.kernel.behavior_state(id) for id in ('c1', 'c2')}
    s.actions({'c0': 'wait'})
    s.receive({'type': 'actions', 'actions': {'c0': 'wait'}})
    s.kernel.advance_to(90)
    assert s.kernel.behavior_state('c1')['path'] == ['sequence', 'wait']
    assert s.kernel.behavior_state('c2')['path'] == ['sequence', 'act']
    s.advance()
    assert [s.kernel.properties(id)['position'] for id in ('c1', 'c2')] == [(2, 0), (3, 0)]
    reset = s.reset()[0]
    assert {**reset, 'episode': 1} == initial
    assert {id: s.kernel.behavior_state(id) for id in ('c1', 'c2')} == baseline
