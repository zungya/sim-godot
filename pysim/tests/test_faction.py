import pytest
from pysim import Scene, Session
from pysim.kernel import Kernel
from pysim.observation import encode
from test_scene import example, node


def test_faction_projection_is_current_and_opt_in():
    raw = example()
    raw['grid'].update(columns=16, rows=16)
    raw['nodes'] = [
        node('character', 'observer', name='observer', position=[1, 1], facing='right', vision_range=1,
             vision_angle=1, awareness_range=0, faction_sharing=True),
        node('character', 'ally', name='ally', position=[6, 1], action_priority=2, facing='down',
             vision_range=1, vision_angle=1, awareness_range=0),
        *(node('character', f'enemy_{i}', name=f'enemy {i}', position=position, action_priority=i, faction='blue')
          for i, position in enumerate([[6, 2], [8, 6], [4, 7], [13, 12]], start=3)),
        node('camera', 'ally_camera', name='ally camera', faction='red', position=[10, 10],
             detection_action=[{'ticks': 1, 'cells': [[8, 6], [4, 7]]}, {'ticks': 2, 'cells': [[8, 7]]}]),
        node('detection', 'ally_detection', name='ally detection', faction='red', cells=[[3, 7], [4, 7]]),
        node('detection', 'enemy_detection', name='enemy detection', cells=[[13, 12]]),
        *(node('camera', f'camera_{i}', name=f'camera {i}', position=position,
               detection_action=[{'ticks': 1, 'cells': [[13, 12]]}])
          for i, position in enumerate([[3, 7], [12, 9]])),
        *(node('object', f'item_{i}', name=f'item {i}', position=position)
          for i, position in enumerate([[8, 6], [4, 7], [12, 12]])),
    ]
    kernel = Kernel(Scene(raw).export())
    observation = encode(kernel, 'observer')
    assert observation['visible_cells'] == [[1, 1], [2, 1]]
    assert not observation['seen']['characters'] and not observation['seen']['cameras']
    faction = observation['faction']
    assert list(faction) == ['visible_cells', 'characters', 'objects', 'cameras']
    assert faction['visible_cells'] == [[1, 1], [2, 1], [6, 1], [6, 2], [8, 6], [3, 7], [4, 7]]
    assert [row['id'] for row in faction['characters']] == ['ally', 'enemy_3', 'enemy_4', 'enemy_5']
    assert faction['characters'][0]['blocked']
    assert [row['id'] for row in faction['objects']] == ['item_0', 'item_1']
    assert [row['id'] for row in faction['cameras']] == ['ally_camera', 'camera_0']
    assert faction['cameras'][0]['frame'] == 0
    for id in ('ally', 'enemy_3'):
        assert 'faction' not in encode(kernel, id)

    for id in kernel.actors:
        kernel.submit(id, 'wait')
    kernel.advance_to(60)
    faction = encode(kernel, 'observer')['faction']
    assert faction['visible_cells'] == [[1, 1], [2, 1], [6, 1], [6, 2], [3, 7], [4, 7], [8, 7]]
    assert faction['cameras'][0]['frame'] == 1
    kernel.eliminate('ally', 'enemy_3', 'attack', '')
    faction = encode(kernel, 'observer')['faction']
    assert [6, 2] not in faction['visible_cells']
    assert [row['id'] for row in faction['characters']] == ['enemy_5']


@pytest.mark.parametrize('source', ['camera', 'detection', 'character'])
@pytest.mark.parametrize('sharing', [False, True])
@pytest.mark.parametrize('decision, expected', [('chase', 'right'), ('flee', 'up')])
def test_guard_uses_and_remembers_a_shared_enemy(source, sharing, decision, expected):
    raw = example()
    raw['grid'].update(columns=12, rows=12)
    tree = {'type': 'sequence', 'children': [{'type': 'see_enemy', 'max_distance': 0}, {'type': decision}]}
    raw['nodes'] = [
        node('character', 'guard', name='guard', position=[1, 1], vision_range=1, awareness_range=0,
             faction_sharing=sharing, controller='behaviorTree', behavior='tree'),
        node('character', 'intruder', name='intruder', position=[6, 1], faction='blue', action_priority=2,
             controller='formatInput'),
        node('behaviorTree', 'tree', root=tree),
    ]
    if source == 'character':
        raw['nodes'].append(node('character', 'spotter', name='spotter', position=[6, 0], facing='down',
                                 action_priority=3, controller='formatInput'))
    elif source == 'camera':
        raw['nodes'].append(node('camera', 'spotter', position=[10, 10], faction='red',
                                 detection_action=[{'ticks': 1, 'cells': [[6, 1]]}, {'ticks': 2, 'cells': []}]))
    else:
        raw['nodes'].append(node('detection', 'spotter', faction='red', cells=[[6, 1]]))
    session = Session(Scene(raw))
    request = session.start()[0]
    assert encode(session.kernel, 'guard')['seen']['characters'] == []
    session.actions({agent['character']: 'wait' for agent in request['agents']})
    assert session.kernel.last_action('guard')['action'] == (expected if sharing else 'wait')
    assert session.kernel.behavior_state('guard')['memory'] == ({'last_enemy': [6, 1]} if sharing else {})
