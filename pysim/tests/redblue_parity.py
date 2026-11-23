"""Scripted probes on unmodified generator output, shared by both real transports."""
from collections import deque


def route(scene, start, goal, avoid=()):
    side = scene['grid']['columns']
    blocked = {tuple(cell) for node in scene['nodes'] if node['type'] == 'terrain' and node['properties']['kind'] == 'wall_preset'
               for cell in node['properties']['cells']} | set(avoid)
    blocked.discard(tuple(goal))
    previous = {tuple(start): None}
    queue = deque([tuple(start)])
    while queue and tuple(goal) not in previous:
        cell = queue.popleft()
        for name, (dx, dy) in [('up', (0, -1)), ('down', (0, 1)), ('left', (-1, 0)), ('right', (1, 0))]:
            point = cell[0] + dx, cell[1] + dy
            if 0 <= point[0] < side and 0 <= point[1] < side and point not in blocked and point not in previous:
                previous[point] = cell, name
                queue.append(point)
    if tuple(goal) not in previous:
        return []
    actions, current = [], tuple(goal)
    while previous[current] is not None:
        current, name = previous[current]
        actions.append(name)
    return actions[::-1]


def exercise(peer, case):
    scene = peer.session.hello()['scene']
    nodes = {node['id']: node for node in scene['nodes']}
    roles = case['roles']
    red = roles['red']
    goal = nodes[roles['goal']]['properties']['cells'][0]
    # Each probe resets the original generated project; no fixture edits to actors or rules.
    probes = [('goal', goal)]
    if roles.get('item'):
        probes[0] = ('goal', nodes[roles['item']]['properties']['position'])
    for detector in roles.get('detectors', []):
        probes.append(('alarm', nodes[detector]['properties']['cells'][0]))
    for camera in roles.get('cameras', []):
        probes.append(('alarm', nodes[camera]['properties']['detection_action'][0]['cells'][0]))
    probes.append(('combat', None))
    variant = roles.get('variant')
    if variant:
        probes.insert(0, ('variant', None))
    messages = []
    variant_moves = 0
    for index, (purpose, target) in enumerate(probes):
        control = {'type': 'start', 'world_state': True} if index == 0 else {'type': 'reset'}
        if variant == 'wander':
            control['seed'] = case['seed']
        request = peer.send(control)[0]
        messages.append(request)
        for step in range(12 if purpose == 'variant' else case['limit_ticks'] + 1):
            if request['type'] == 'ended':
                break
            world = request['world']['state']['characters']
            own = next(actor for actor in world if actor['id'] == red)
            observation = request['agents'][0]['observation']
            enabled = {row['name'] for row in observation['actions'] if row['enabled']}
            action = 'wait'
            if purpose == 'combat':
                if 'attack' in enabled:
                    action = 'attack'
                else:
                    alive = [actor for actor in world if actor['id'] in roles['blue'] and actor['exists']]
                    if alive:
                        target = min(alive, key=lambda actor: abs(actor['position'][0] - own['position'][0]) + abs(actor['position'][1] - own['position'][1]))['position']
            elif purpose == 'goal' and roles.get('item') and roles['item'] not in own['carried']:
                target = nodes[roles['item']]['properties']['position']
                if own['position'] == target and 'pick' in enabled:
                    action = 'pick'
            elif purpose == 'goal':
                target = goal
            if action == 'wait' and target is not None:
                avoid = [tuple(actor['position']) for actor in world if actor['id'] in roles['blue'] and actor['exists']] if purpose != 'combat' else []
                if purpose == 'goal':
                    avoid += [tuple(cell) for node in scene['nodes'] if node['type'] == 'detection' for cell in node['properties']['cells']]
                    avoid += [tuple(cell) for node in scene['nodes'] if node['type'] == 'camera' for frame in node['properties']['detection_action'] for cell in frame['cells']]
                path = route(scene, own['position'], target, avoid)
                if path and path[0] in enabled:
                    action = path[0]
            request = peer.send({'type': 'actions', 'actions': {red: action}})[0]
            messages.append(request)
            events = request.get('world', {}).get('events', [])
            if purpose == 'variant':
                variant_moves += sum(event['kind'] == 'action' and event['actor'] in roles['blue']
                                     and event['success'] and event['action'] in ('up', 'down', 'left', 'right')
                                     for event in events)
            if purpose == 'goal' and any(event['kind'] == 'signal' and event['source'] == roles['success'] for event in events):
                break
            if purpose == 'alarm' and any(event['kind'] == 'signal' and event['source'] == roles['alarm'] for event in events):
                break
            if request.get('time', 0) >= case['limit_ticks'] * 60:
                break
        if request['type'] != 'ended':
            messages.extend(peer.send({'type': 'end'}))
    messages.extend(peer.send({'type': 'close'}))
    events = [event for message in messages for event in message.get('world', {}).get('events', [])]
    kinds = set()
    if variant:
        assert variant_moves > 0, case['scenario']
        kinds.add(f'{variant}_move')
    for index, event in enumerate(events):
        if event['kind'] == 'eliminated':
            kinds.add(event['cause'])
        if event['kind'] == 'action' and event['action'] in ('attack', 'pick') and event['success']:
            kinds.add(event['action'])
        if event['kind'] == 'signal':
            if event['source'] == roles['success']:
                kinds.add('evacuation' if roles.get('item') else 'goal')
            if event['source'] == roles.get('alarm'):
                detector = next(e['source'] for e in reversed(events[:index]) if e['kind'] == 'enter' and e['actor'] == event['actor'] and e['time'] == event['time'])
                kinds.add('camera_alarm' if nodes[detector]['type'] == 'camera' else 'detection_alarm')
    return {'scenario': case['scenario'], 'seed': case['seed'], 'features': sorted(kinds), 'matched': True,
            'messages': len(messages) + 1, 'episodes': len(probes)}
