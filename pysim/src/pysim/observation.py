"""Ordered projections; only the protocol owns event cursors."""
from .cells import bits, sorted_cells


def action_result(record):
    if not record:
        return {}
    result = {'action': record['action'], 'success': record['success']}
    if not record['success']:
        result['reason'] = record['reason']
        if 'by' in record:
            result['by'] = record['by']
        if record['reason'] == 'target_missing':
            result['target'] = record['target']
    return result


def _terrain_changes(kernel):
    result = {'destroyed': [], 'open': []}
    for node in kernel.nodes.values():
        if node['type'] != 'terrain' or not node['properties']['kind']:
            continue
        for cell in sorted_cells(kernel.initial_cells(node['id'])):
            row = {'terrain': node['id'], 'cell': list(cell)}
            if cell not in node['properties']['cells']:
                result['destroyed'].append(row)
            elif kernel.terrain_was_opened(node['id']):
                result['open'].append(row)
    return result


def encode(kernel, id, since=0):
    p, visible = kernel.properties(id), kernel.vision_cells(id)
    positions = sorted_cells(visible)
    is_global = p['observation_level'] == 'global'
    seen = {k: [] for k in ('characters', 'objects', 'cameras', 'terrain')}
    globally = {'characters': [], 'objects': [], 'cameras': [], 'terrain': _terrain_changes(kernel) if is_global else {}}
    terrain_cells = {}
    def blocked(target):
        return bool(bits(p) & bits(target))
    for node in kernel.nodes.values():
        if not kernel.exists(node['id']):
            continue
        kind, item, target_id = node['type'], node['properties'], node['id']
        if kind == 'terrain':
            if not item['kind']:
                continue
            for cell in visible & item['cells']:
                terrain_cells.setdefault(cell, []).append({'terrain': target_id, 'kind': item['kind'], 'cell': list(cell), 'blocked': blocked(item)})
        elif kind == 'character':
            if target_id == id or (not is_global and item['position'] not in visible):
                continue
            entry = {'id': target_id, 'faction': item['faction'], 'position': list(item['position']), 'facing': item['facing']}
            if item['position'] in visible:
                seen['characters'].append({**entry, **kernel.rule.character_fields(target_id, 'seen'), 'blocked': blocked(item)})
            if is_global:
                globally['characters'].append({**entry, 'carried': kernel.carried(target_id), **kernel.rule.character_fields(target_id, 'global'), 'blocked': blocked(item)})
        elif kind == 'object':
            entry = {'id': target_id, 'position': list(item['position'])}
            if is_global:
                globally['objects'].append(entry)
            if item['position'] in visible:
                seen['objects'].append(entry)
        elif kind == 'camera':
            if not is_global and item['position'] not in visible:
                continue
            entry = {'id': target_id, 'faction': item['faction'], 'position': list(item['position']), 'frame': kernel.camera_frame(target_id), 'blocked': blocked(item)}
            if is_global:
                globally['cameras'].append(entry)
            if item['position'] in visible:
                seen['cameras'].append(entry)
    for cell in positions:
        seen['terrain'].extend(terrain_cells.get(cell, []))
    actions = []
    for action in kernel.available_actions(id):
        row = {'name': action['name'], 'cost': action['cost'], 'enabled': action['enabled']}
        if not action['enabled']:
            row['reason'] = action['reason_code']
        actions.append(row)
    events = []
    for record in kernel.events(id, since):
        if record['kind'] not in ('action', 'enter', 'exit'):
            continue
        row = {'time': record['time'], 'kind': record['kind']}
        row.update(action_result(record) if record['kind'] == 'action' else {'source': record['source_id']})
        events.append(row)
    own = {'id': id, 'faction': p['faction'], 'position': list(p['position']), 'facing': p['facing'], 'quota': p['quota'], **kernel.rule.character_fields(id, 'self'), 'carried': kernel.carried(id), 'last_action': action_result(kernel.last_action(id))}
    result = {'time': kernel.time, 'self': own, 'visible_cells': list(map(list, positions)), 'seen': seen}
    if is_global:
        result['global'] = globally
    result['actions'], result['events'] = actions, events
    return result


def world_events(kernel, since):
    result = []
    for record in kernel.world_events[since:]:
        row = {'time': record['time'], 'kind': record['kind']}
        if record['kind'] == 'action':
            row['actor'] = record['actor_id']
            row.update(action_result(record))
            if 'target' in record and 'target' not in row:
                row['target'] = record['target']
            if 'cell' in record:
                row['cell'] = list(record['cell'])
        elif 'rule_fields' in record:
            row.update(record['rule_fields'])
        else:
            if record['kind'] != 'timer':
                row['actor'] = record['actor_id']
            row['source'] = record['source_id']
            if record['kind'] == 'notice':
                row['event'], row['message'] = record['event'], record['text']
        result.append(row)
    return result


def world_state(kernel):
    result = {'characters': [], 'objects': [], 'cameras': [], 'terrain': _terrain_changes(kernel)}
    for node in kernel.nodes.values():
        p, id = node['properties'], node['id']
        if node['type'] == 'character':
            result['characters'].append({'id': id, 'exists': kernel.exists(id), 'position': list(p['position']), 'facing': p['facing'], 'carried': kernel.carried(id), **kernel.rule.character_fields(id, 'world')})
        elif node['type'] == 'object':
            result['objects'].append({'id': id, 'exists': kernel.exists(id), 'position': list(p['position'])})
        elif node['type'] == 'camera':
            result['cameras'].append({'id': id, 'exists': kernel.exists(id), 'frame': kernel.camera_frame(id)})
    return result
