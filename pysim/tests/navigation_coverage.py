"""End-to-end assertions shared by the CLI and panel navigation fixture."""

def check_navigation_case(messages, events):
    scene = messages[0]['scene']
    props = {n['id']: n['properties'] for n in scene['nodes'] if n['type'] == 'character'}
    route = [p['cell'] for p in props['character_4']['route']]
    assert route == [[14, 14], [1, 14], [1, 2], [14, 1]]
    assert any(e['kind'] == 'open' for e in events)
    assert any(e['kind'] == 'close' and e['success'] for e in events)
    for actor in ('character_2', 'character_3'):
        assert any(e['kind'] == 'action' and e['actor'] == actor and e.get('reason') == 'blocked' for e in events)
    first = [e for e in events if e['kind'] == 'action' and e['time'] <= 60]
    # At time zero both reactive guards perceive the stationary red actor. Chase approaches
    # its occupied cell; flee increases distance. This also exercises occupant-set changes.
    assert any(e['actor'] == 'character_5' and e['action'] == 'right' for e in first)
    assert any(e['actor'] == 'character_6' and e['action'] == 'up' and e['success'] for e in first)
    assert {'up', 'down', 'left', 'right'} <= {e['action'] for e in events if e['kind'] == 'action' and e['actor'] == 'character_4'}
