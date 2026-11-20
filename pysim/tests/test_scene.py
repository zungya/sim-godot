from copy import deepcopy
import json
from pathlib import Path
import re
import pytest
from conftest import ROOT
from pysim import Scene, SceneError, Session, load_scene, parse_scene
from pysim.scene import SCHEMA
from pysim.json_text import dumps


def example():
    section = (ROOT / 'docs/sim_protocol.md').read_text().split('<!-- protocol-example -->')[1]
    return json.loads(re.findall(r'^\{"type":"hello".*$', section, re.M)[0])['scene']


def node(type_name, id=None, **overrides):
    specs = SCHEMA['types'][type_name]
    raw = {s['name']: deepcopy(s['default']) for s in specs['properties'] if s['sim']}
    raw.update(overrides)
    props = {s['name']: raw[s['name']] for s in specs['properties'] if s['sim'] and ('requires' not in s or raw[s['requires']] != '')
             and (not s.get('omit_default') or raw[s['name']] != s['default'])}
    return {'id': id or type_name, 'type': type_name, 'parent': specs['parent'], 'properties': props}


@pytest.fixture
def scene():
    return example()


def reject(scene, code, path):
    before = deepcopy(scene)
    with pytest.raises(SceneError) as issue:
        Scene(scene)
    assert issue.value.code == code
    assert issue.value.path == path
    assert scene == before
    if code == 'UPDATE_REQUIRED':
        assert 'pysim 需要更新' in issue.value.message


@pytest.mark.parametrize('key,value,code,path', [
    ('version', 7, 'UPDATE_REQUIRED', 'version'), ('version', True, 'UPDATE_REQUIRED', 'version'),
    ('format', 'other', 'UPDATE_REQUIRED', 'format'), ('uid', '11111111-1111-1111-8111-111111111111', 'SCENE_UID', 'uid'),
    ('uid', 'FFFFFFFF-FFFF-4FFF-8FFF-FFFFFFFFFFFF', 'SCENE_UID', 'uid'), ('name', '\x01\t ', 'PROPERTY_RANGE', 'name'),
    ('name', 'a\nb', 'PROPERTY_RANGE', 'name'), ('name', 'a\rb', 'PROPERTY_RANGE', 'name'),
    ('name', '😀' * 257, 'PROPERTY_RANGE', 'name'), ('nodes', {}, 'PROPERTY_TYPE', 'nodes')])
def test_top_level_boundaries(scene, key, value, code, path):
    scene[key] = value
    reject(scene, code, path)


@pytest.mark.parametrize('name', ['\u00a0', '\u3000', '😀' * 256, 'a\x01\x07\x0b\x1fb'])
def test_name_codepoints_and_exact_ascii_trim(scene, name):
    scene['name'] = name
    assert Scene(scene).export()['name'] == name


@pytest.mark.parametrize('key,value,code', [('columns', True, 'PROPERTY_TYPE'), ('columns', 1.0, 'PROPERTY_TYPE'), ('rows', 0, 'PROPERTY_RANGE'), ('rows', 10001, 'PROPERTY_RANGE'), ('cell_m', 0, 'PROPERTY_RANGE'), ('cell_m', True, 'PROPERTY_TYPE'), ('cell_m', 1e15 + 1, 'PROPERTY_RANGE'), ('cell_m', float('nan'), 'PROPERTY_RANGE')])
def test_grid_scalar_boundaries(scene, key, value, code):
    scene['grid'][key] = value
    reject(scene, code, 'grid.' + key)


def test_export_faction_sharing_is_optional_and_strictly_boolean(scene):
    index, character = next((i, node) for i, node in enumerate(scene['nodes']) if node['type'] == 'character')
    properties = character['properties']
    assert 'faction_sharing' not in Scene(scene).export()['nodes'][index]['properties']
    properties['faction_sharing'] = True
    assert Scene(scene).export()['nodes'][index]['properties']['faction_sharing'] is True
    properties['faction_sharing'] = 1
    reject(scene, 'PROPERTY_TYPE', f'nodes[{index}].properties.faction_sharing')


def test_grid_limit_and_missing_unknown(scene):
    scene['grid'].update(columns=10000, rows=2)
    reject(scene, 'GRID_LIMIT', 'grid.columns')
    scene = example()
    scene['future'] = 1
    reject(scene, 'UPDATE_REQUIRED', 'future')
    scene = example()
    del scene['grid']['cell_m']
    reject(scene, 'MISSING_PROPERTY', 'grid.cell_m')


@pytest.mark.parametrize('field,value,code', [('id', '.', 'NODE_IDENTITY'), ('id', 'a' * 129, 'NODE_IDENTITY'), ('id', 'MAP', 'RESERVED_ID'), ('id', 'a/b', 'NODE_IDENTITY'), ('type', 'future', 'UPDATE_REQUIRED'), ('type', 'Map', 'UPDATE_REQUIRED'), ('parent', 'staticEntity', 'NODE_PARENT')])
def test_node_identity(scene, field, value, code):
    scene['nodes'][0][field] = value
    reject(scene, code, 'nodes[0].' + field)


def test_names_ids_unique_and_count(scene):
    second = node('character', 'CHARACTER', name='other', position=[1, 0], action_priority=2)
    scene['nodes'].append(second)
    reject(scene, 'DUPLICATE_ID', 'nodes[1].id')
    second['id'] = 'second'
    second['properties']['name'] = 'character'
    reject(scene, 'DUPLICATE_NAME', 'nodes[1].properties.name')
    second['properties']['name'] = 'other'
    second['properties']['action_priority'] = 1
    reject(scene, 'UNIQUE_VALUE', 'nodes[1].properties.action_priority')
    scene = example()
    scene['nodes'] += [node('signalFormatOut', 'a', name='one'), node('signalFormatOut', 'b', name='two')]
    assert Scene(scene)


@pytest.mark.parametrize('field,value,code', [('quota', True, 'PROPERTY_TYPE'), ('quota', 1.0, 'PROPERTY_TYPE'), ('quota', 6, 'PROPERTY_RANGE'), ('faction', 'future', 'PROPERTY_RANGE'), ('faction', None, 'PROPERTY_TYPE'), ('collision_layer', -1, 'PROPERTY_RANGE'), ('collision_layer', 4294967296, 'PROPERTY_RANGE'), ('independent_occupy', 1, 'PROPERTY_TYPE'), ('name', None, 'PROPERTY_TYPE'), ('position', [0, True], 'PROPERTY_TYPE'), ('position', [0], 'PROPERTY_RANGE'), ('position', [2, 0], 'CELL_RANGE')])
def test_character_properties(scene, field, value, code):
    scene['nodes'][0]['properties'][field] = value
    path = 'nodes[0].properties.' + field
    if field == 'position' and value == [0, True]:
        path += '[1]'
    reject(scene, code, path)


def test_unknown_missing_and_all_standard_action_rules(scene):
    scene['nodes'][0]['properties']['visible'] = False
    reject(scene, 'UPDATE_REQUIRED', 'nodes[0].properties.visible')
    del scene['nodes'][0]['properties']['visible']
    del scene['nodes'][0]['properties']['behavior']
    reject(scene, 'MISSING_PROPERTY', 'nodes[0].properties.behavior')


@pytest.mark.parametrize('actions,code,path', [
    ([], 'PROPERTY_RANGE', ''), ([{'name': 'right', 'quota': 1}], 'MISSING_PROPERTY', ''),
    ([{'name': 'wait', 'quota': 1}, {'name': 'wait', 'quota': 1}], 'PROPERTY_RANGE', '[1].name'),
    ([{'name': 'wait', 'quota': 1.0}], 'PROPERTY_TYPE', '[0].quota'),
    ([{'name': 'wait', 'quota': 101}], 'PROPERTY_RANGE', '[0].quota'),
    ([{'name': 'wait', 'quota': 1}, {'name': 'attack'}], 'PROPERTY_RANGE', '[1].name'),
    ([{'name': 'wait', 'quota': 1}, {'name': 'destroy', 'quota': 1}], 'UPDATE_REQUIRED', '[1].quota'),
    ([{'name': 'wait'}], 'MISSING_PROPERTY', '[0].quota')])
def test_actions(scene, actions, code, path):
    scene['nodes'][0]['properties']['actions'] = actions
    reject(scene, code, 'nodes[0].properties.actions' + path)


def test_action_canonical_order_full_mask_and_owned_snapshot(scene):
    p = scene['nodes'][0]['properties']
    p['actions'] = [{'name': 'jump'}, {'name': 'wait', 'quota': 100}, {'name': 'up', 'quota': 1}]
    p['collision_layer'] = 4294967295
    validated = Scene(scene)
    assert [row['name'] for row in validated.export()['nodes'][0]['properties']['actions']] == ['up', 'wait', 'jump']
    original = validated.export()
    scene['nodes'].clear()
    snapshot = validated.export()
    snapshot['nodes'][0]['properties']['actions'].clear()
    assert validated.export() == original


def test_requires_and_no_default_filling(scene):
    terrain = node('terrain', cells=[[1, 0]])
    scene['nodes'].append(terrain)
    assert set(Scene(scene).export()['nodes'][1]['properties']) == {'name', 'kind', 'cells'}
    terrain['properties']['collision_layer'] = 0
    reject(scene, 'UPDATE_REQUIRED', 'nodes[1].properties.collision_layer')
    terrain.update(node('terrain', kind='wall_preset', cells=[[1, 0]], collision_layer=0))
    del terrain['properties']['destroy_quota_cost']
    reject(scene, 'MISSING_PROPERTY', 'nodes[1].properties.destroy_quota_cost')


@pytest.mark.parametrize('cells,code,path', [([[1, 0], [0, 0]], 'CELLS_ORDER', '[1]'), ([[0, 0], [0, 0]], 'PROPERTY_RANGE', '[1]'), ([[2, 0]], 'CELL_RANGE', '[0]'), ([[0, -1]], 'PROPERTY_RANGE', '[0][1]'), ([[0.0, 0]], 'PROPERTY_TYPE', '[0][0]'), ([[0, 0, 0]], 'PROPERTY_RANGE', '[0]')])
def test_cells(scene, cells, code, path):
    scene['nodes'].append(node('area', cells=cells))
    reject(scene, code, 'nodes[1].properties.cells' + path)


def test_cells_maximum_and_oversize(scene):
    scene['grid'].update(columns=100, rows=100)
    scene['nodes'].append(node('area', cells=[[x, y] for y in range(100) for x in range(100)]))
    assert len(Scene(scene).export()['nodes'][1]['properties']['cells']) == 10000
    scene['nodes'][1]['properties']['cells'].append([0, 0])
    reject(scene, 'PROPERTY_RANGE', 'nodes[1].properties.cells')


@pytest.mark.parametrize('frames,code,path', [([], 'PROPERTY_RANGE', ''), ([{'ticks': 0, 'cells': []}], 'PROPERTY_RANGE', '[0].ticks'), ([{'ticks': 1.0, 'cells': []}], 'PROPERTY_TYPE', '[0].ticks'), ([{'ticks': 2147483648, 'cells': []}], 'PROPERTY_RANGE', '[0].ticks'), ([{'ticks': 1}], 'MISSING_PROPERTY', '[0].cells'), ([{'ticks': 1, 'cells': [[2, 0]]}], 'CELL_RANGE', '[0].cells[0]')])
def test_camera_frames(scene, frames, code, path):
    scene['nodes'].append(node('camera', position=[1, 0], detection_action=frames))
    reject(scene, code, 'nodes[1].properties.detection_action' + path)


def test_references_count_unique_exact_targets(scene):
    p = scene['nodes'][0]['properties']
    p['behavior'] = 'tree'
    scene['nodes'].append(node('behaviorTree', 'Tree'))
    reject(scene, 'NODE_REFERENCE', 'nodes[0].properties.behavior')
    p['behavior'] = 'Tree'
    assert Scene(scene)
    p['controller'], p['behavior'] = 'behaviorTree', ''
    reject(scene, 'REQUIRED_REFERENCE', 'nodes[0].properties.behavior')


def test_signal_payloads(scene):
    scene['nodes'] += [node('signalFormatOut', fields=[{'key': 'text', 'value': ''}]), node('rule', 'rule_1', actions=[{'type': 'signal', 'target': 'signalFormatOut', 'payload': {'fields': [{'key': 'text', 'value': '告警😀\x01'}]}}])]
    assert Scene(scene)
    p = scene['nodes'][2]['properties']['actions'][0]['payload']
    p['future'] = 1
    reject(scene, 'UPDATE_REQUIRED', 'nodes[2].properties.actions[0].payload.future')
    del p['future']
    p['fields'][0]['value'] = 'a\nb'
    reject(scene, 'PROPERTY_RANGE', 'nodes[2].properties.actions[0].payload.fields[0].value')


@pytest.mark.parametrize('key,value,code,path', [('\u3000a', '', 'PROPERTY_RANGE', 'key'), ('a\u00a0', '', 'PROPERTY_RANGE', 'key'), ('a', 'a\nb', 'PROPERTY_RANGE', 'value'), ('a', None, 'PROPERTY_TYPE', 'value'), ('', '', 'PROPERTY_RANGE', 'key')])
def test_custom_properties(scene, key, value, code, path):
    scene['nodes'].append(node('object', custom_properties=[{'key': key, 'value': value}]))
    reject(scene, code, 'nodes[1].properties.custom_properties[0].' + path)


def test_occupancy_uses_layers_not_masks_frames_or_object(scene):
    scene['nodes'].append(node('terrain', kind='wall_preset', cells=[[0, 0]], collision_layer=2))
    reject(scene, 'OCCUPANCY_OVERLAP', 'nodes[1].properties.cells')
    scene['nodes'][1]['properties']['collision_layer'] = 1 << 31
    assert Scene(scene)
    scene['nodes'] += [node('object'), node('camera', position=[1, 0], detection_action=[{'ticks': 1, 'cells': [[0, 0]]}])]
    assert Scene(scene)


@pytest.mark.parametrize('root,code,path', [
    ({'type': 'future'}, 'UPDATE_REQUIRED', '.type'),
    ({'type': 'wait', 'ticks': 0}, 'PROPERTY_RANGE', '.ticks'),
    ({'type': 'act', 'action': 'future'}, 'PROPERTY_RANGE', '.action'),
    ({'type': 'move_to', 'target': 'cell', 'cell': [2, 0]}, 'CELL_RANGE', '.cell'),
    ({'type': 'chase', 'children': []}, 'UPDATE_REQUIRED', '.children'),
    ({'type': 'invert', 'children': [{'type': 'patrol'}, {'type': 'patrol'}]}, 'PROPERTY_RANGE', '.children')])
def test_behavior_tree_structure_even_when_unused(scene, root, code, path):
    scene['nodes'].append(node('behaviorTree', root=root))
    reject(scene, code, 'nodes[1].properties.root' + path)


def test_tree_depth_count_route_bounds_and_behavior_session(scene):
    tree = {'type': 'patrol'}
    for _ in range(16):
        tree = {'type': 'invert', 'children': [tree]}
    scene['nodes'].append(node('behaviorTree', root=tree))
    with pytest.raises(SceneError, match='16'):
        Scene(scene)
    scene['nodes'][1]['properties']['root'] = {'type': 'selector', 'children': [{'type': 'patrol'}] * 200}
    with pytest.raises(SceneError, match='200'):
        Scene(scene)
    scene['nodes'][1]['properties']['root'] = {'type': 'act', 'action': 'attack'}
    assert Session(Scene(scene))
    scene['nodes'][0]['properties']['controller'] = 'behaviorTree'
    scene['nodes'][0]['properties']['behavior'] = 'behaviorTree'
    scene['nodes'].append(node('character', 'external', name='external', position=[1, 0], action_priority=2, controller='formatInput'))
    assert Session(Scene(scene)).start()[0]['agents'][0]['character'] == 'external'
    scene = example()
    scene['nodes'][0]['properties']['route'] = [{'cell': [2, 0], 'wait': 0}]
    reject(scene, 'CELL_RANGE', 'nodes[0].properties.route[0].cell')


@pytest.mark.parametrize('rule', [{'type': 'capture', 'catcher': 'blue'}, {'type': 'fps', 'health': 100, 'attack_quota': 1, 'attack_damage': 2}])
def test_rule_load_and_session(scene, rule):
    scene['rule'] = rule
    loaded = Scene(scene)
    assert Session(loaded).start()[0]['type'] == 'request'


def test_no_external_character_and_invalid_rule(scene):
    scene['nodes'][0]['properties']['controller'] = 'directInput'
    with pytest.raises(SceneError, match='formatInput'):
        Session(Scene(scene))
    scene['rule'] = {'type': 'future'}
    reject(scene, 'UPDATE_REQUIRED', 'rule.type')


def test_file_and_json_diagnostics(tmp_path):
    path = tmp_path / 'export.json'
    path.write_text(dumps(example()))
    assert load_scene(path).export()['format'] == 'sim-scene'
    path.write_bytes(b'\xff')
    with pytest.raises(SceneError) as issue:
        load_scene(path)
    assert issue.value.code == 'JSON_SYNTAX'
    with pytest.raises(SceneError) as issue:
        load_scene(tmp_path / 'missing.json')
    assert issue.value.code == 'SCENE_IO' and 'missing.json' in issue.value.path


def test_nul_follows_existing_godot_string_decode(scene):
    scene['name'] = 'a\x00b'
    assert Scene(scene).export()['name'] == 'a\ufffdb'
    assert parse_scene(dumps(scene)).export()['name'] == 'a\ufffdb'


@pytest.mark.parametrize('edge', [chr(code) for code in [*range(9, 14), 0x20, 0x85, 0xa0, 0x1680, 0x180e, *range(0x2000, 0x200b), 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]])
@pytest.mark.parametrize('side', ['first', 'last'])
def test_custom_key_godot_edge_whitespace(scene, edge, side):
    key = edge + 'key' if side == 'first' else 'key' + edge
    scene['nodes'].append(node('object', custom_properties=[{'key': key, 'value': ''}]))
    reject(scene, 'PROPERTY_RANGE', 'nodes[1].properties.custom_properties[0].key')


@pytest.mark.parametrize('edge', ['\x01', '\x1c', '\x1f', '\u200b', '\ufeff'])
def test_custom_key_non_whitespace_is_preserved(scene, edge):
    rows = [{'key': edge + 'key' + edge, 'value': ''}, {'key': 'in\u180eside', 'value': ''}]
    scene['nodes'].append(node('object', custom_properties=rows))
    assert Scene(scene).export()['nodes'][1]['properties']['custom_properties'] == rows


@pytest.mark.parametrize('prefix,suffix', [('\ufeff', ''), ('', '\0ignored')])
def test_scene_json_does_not_use_transport_decoding(prefix, suffix):
    with pytest.raises(SceneError) as issue:
        parse_scene(prefix + dumps(example()) + suffix)
    assert issue.value.code == 'JSON_SYNTAX'


def test_numeric_dictionary_boundary_does_not_overflow(scene):
    scene['grid']['cell_m'] = 10**400
    reject(scene, 'PROPERTY_RANGE', 'grid.cell_m')


def test_character_count_limit_even_without_occupancy(scene):
    scene['nodes'][0]['properties']['independent_occupy'] = False
    for index in range(2, 12):
        scene['nodes'].append(node('character', f'c{index}', name=f'c{index}', independent_occupy=False, action_priority=(index - 1) % 10 + 1))
    # The eleventh node is rejected by count before its repeated Priority is considered.
    reject(scene, 'NODE_COUNT', 'nodes[10].type')


@pytest.mark.parametrize('kind,field', [('rule', 'when'), ('rule', 'conditions'), ('rule', 'actions'), ('object', 'custom_properties'), ('character', 'route'), ('camera', 'detection_action')])
def test_compound_count_limits(scene, kind, field):
    target = node(kind, 'large', name='large', **({field: []} if field != 'detection_action' else {field: [{'ticks': 1, 'cells': []}]}))
    if kind == 'character':
        target['properties'].update(position=[1, 0], action_priority=2)
    row = {'when': {'type': 'every', 'ticks': 1}, 'conditions': {'type': 'actor_faction', 'faction': 'red'}, 'actions': {'type': 'open', 'terrain': 'gate'}, 'custom_properties': {'key': 'a', 'value': ''}, 'route': {'cell': [0, 0], 'wait': 0}, 'detection_action': {'ticks': 1, 'cells': []}}[field]
    target['properties'][field] = [deepcopy(row) for _ in range(101)]
    scene['nodes'].append(target)
    reject(scene, 'PROPERTY_RANGE', 'nodes[1].properties.' + field)
