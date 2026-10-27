"""Trusted rule hooks; CPU ordering mirrors core/logic and Simulation."""
_WHEN_SOURCE = {'picked_up': 'object', 'destroyed': 'target', 'enemy_enter': 'detector', 'enemy_exit': 'detector',
                'area_enter': 'area', 'area_exit': 'area', 'eliminated': 'character'}
IMPLEMENTED_TYPES = {
    'when': frozenset((*_WHEN_SOURCE, 'every')),
    'conditions': frozenset(('actor_faction', 'actor_is', 'actor_carries')),
    'actions': frozenset(('open', 'close', 'signal')),
}


def matches(row, kind, source, time):
    if row['type'] != kind:
        return False
    if kind == 'every':
        return (time // 60) % row['ticks'] == 0
    value = row[_WHEN_SOURCE[kind]]
    return value == source or (kind == 'eliminated' and not value)


def accepts(sim, row, actor):
    if not actor:
        return False
    kind = row['type']
    if kind == 'actor_faction': return sim.properties(actor)['faction'] == row['faction']
    if kind == 'actor_is': return actor == row['character']
    if kind == 'actor_carries': return row['object'] in sim.carried(actor)
    raise AssertionError(kind)


def execute(sim, row, actor, rule_id):
    action = row['type']
    if action == 'open': sim.open_terrain(row['terrain'], actor, rule_id)
    elif action == 'close': sim.close_terrain(row['terrain'], actor, rule_id)
    elif action == 'signal': sim.send_signal(row['target'], row['payload'], actor, rule_id)
    else: raise AssertionError(action)


def dispatch(sim, kind, source='', actor=''):
    for node in sim.nodes.values():
        if node['type'] != 'rule': continue
        p, id = node['properties'], node['id']
        if p['max_runs'] and sim.logic_runs[id] >= p['max_runs']: continue
        if not any(matches(row, kind, source, sim.time) for row in p['when']): continue
        if not all(accepts(sim, row, actor) for row in p['conditions']): continue
        sim.logic_runs[id] += 1
        sim.record_rule_event('rule', actor, {'actor': actor, 'source': id, 'cause': kind}, '')
        for row in p['actions']:
            execute(sim, row, actor, id)
