"""Complete sim-scene validation at the file/dictionary boundary. No defaults."""
from copy import deepcopy
from importlib.resources import files
from pathlib import Path
import json
import math
import re
from . import EXPORT_VERSION
from .json_text import JsonError, loads
from .logic import IMPLEMENTED_TYPES

SCHEMA = json.loads(files(__package__).joinpath('schema.json').read_text(encoding='utf-8'))
ACTIONS = ('up', 'down', 'left', 'right', 'wait', 'pick', 'destroy', 'jump')
_ID = re.compile(r'[A-Za-z0-9_.-]{1,128}\Z')
_UID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\Z')
_RESERVED = {node['id'].lower() for node in SCHEMA['fixed_nodes']}
_TREE_PARAMS = {'selector': (), 'sequence': (), 'invert': (), 'force_success': (),
                'timeout': ('ticks',), 'cooldown': ('ticks',), 'see_enemy': ('max_distance',),
                'has_memory': ('key',), 'at': ('target',), 'carrying': (), 'move_to': ('target',),
                'patrol': (), 'chase': (), 'flee': (), 'wait': ('ticks',), 'act': ('action',), 'forget': ('key',), 'wander': ()}
_BRANCHES = ('selector', 'sequence', 'invert', 'force_success', 'timeout', 'cooldown')
_ASCII_EDGES = ''.join(map(chr, range(33)))
_KEY_EDGE_SPACE = frozenset(map(chr, [*range(9, 14), 0x20, 0x85, 0xa0, 0x1680, 0x180e,
                                     *range(0x2000, 0x200b), 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]))


class SceneError(ValueError):
    def __init__(self, code: str, path: str, message: str):
        self.code, self.path, self.message = code, path, message
        super().__init__(f'{code} at {path or "$"}: {message}')


def _fail(code, path, message):
    raise SceneError(code, path, message)


def _fields(value, expected, path):
    if type(value) is not dict:
        _fail('PROPERTY_TYPE', path, '必须为对象')
    for field in expected:
        if field not in value:
            _fail('MISSING_PROPERTY', f'{path}.{field}'.lstrip('.'), '缺少必需字段')
    for field in value:
        if field not in expected:
            _fail('UPDATE_REQUIRED', f'{path}.{field}'.lstrip('.'), '未知字段，pysim 需要更新')


def _integer(value, low, high, path):
    if type(value) is not int:
        _fail('PROPERTY_TYPE', path, '必须为整数记号，不能使用布尔值或浮点')
    if not low <= value <= high:
        _fail('PROPERTY_RANGE', path, f'整数必须在 {low}–{high} 范围内')
    return value


def _text(value, path):
    if type(value) is not str:
        _fail('PROPERTY_TYPE', path, '必须为文本')
    if any(0xd800 <= ord(c) <= 0xdfff for c in value):
        _fail('PROPERTY_RANGE', path, '文本含无效 Unicode 代理项')
    return value.replace('\x00', '\ufffd')


def _name(value, path):
    value = _text(value, path)
    if not value.strip(_ASCII_EDGES) or len(value) > 256 or '\r' in value or '\n' in value:
        _fail('PROPERTY_RANGE', path, '名称须为非空白的单行文本，最多 256 个码位')
    return value


def _id(value, path, empty=False):
    _text(value, path)
    if empty and value == '':
        return value
    if not _ID.fullmatch(value) or value in ('.', '..'):
        _fail('NODE_IDENTITY', path, '节点 id 格式无效')
    return value


def _array(value, path, low=0, high=100):
    if type(value) is not list:
        _fail('PROPERTY_TYPE', path, '必须为数组')
    if not low <= len(value) <= high:
        _fail('PROPERTY_RANGE', path, f'数组须包含 {low}–{high} 项')
    return value


class _Validator:
    def __init__(self):
        self.size = (0, 0)

    def cell(self, value, path):
        _array(value, path, 2, 2)
        for axis in range(2):
            _integer(value[axis], 0, 2147483647, f'{path}[{axis}]')
        if value[0] >= self.size[0] or value[1] >= self.size[1]:
            _fail('CELL_RANGE', path, '格子超出当前网格范围')
        return value.copy()

    def cells(self, value, path):
        _array(value, path, 0, 10000)
        result, seen, previous = [], set(), None
        for i, cell in enumerate(value):
            here = f'{path}[{i}]'
            point = self.cell(cell, here)
            key = point[1], point[0]
            if tuple(point) in seen:
                _fail('PROPERTY_RANGE', here, '格子坐标重复')
            if previous is not None and key < previous:
                _fail('CELLS_ORDER', here, '格子必须按 y、x 排序')
            seen.add(tuple(point))
            previous = key
            result.append(point)
        return result

    def tree(self, value, path, depth=1, count=None):
        if count is None:
            count = [0]
        count[0] += 1
        if count[0] > 200 or depth > 16:
            _fail('PROPERTY_RANGE', path, '行为树最多 200 节点、16 层')
        if type(value) is not dict:
            _fail('PROPERTY_TYPE', path, '行为树节点必须为对象')
        if 'type' not in value:
            _fail('MISSING_PROPERTY', path + '.type', '行为树节点缺少 type')
        kind = value['type']
        if type(kind) is not str or kind not in _TREE_PARAMS:
            _fail('UPDATE_REQUIRED', path + '.type', '未知行为树节点类型，pysim 需要更新')
        expected = ['type', *_TREE_PARAMS[kind]]
        if kind in ('at', 'move_to') and value.get('target') == 'cell':
            expected.append('cell')
        if kind in _BRANCHES:
            expected.append('children')
        _fields(value, expected, path)
        result = {'type': kind}
        for field in _TREE_PARAMS[kind]:
            param, here = value[field], path + '.' + field
            if field in ('ticks', 'max_distance'):
                _integer(param, 1 if field == 'ticks' else 0, 10000, here)
            elif field == 'key' and param != 'last_enemy':
                _fail('PROPERTY_RANGE', here, '记忆项必须为 last_enemy')
            elif field == 'target' and param not in ('cell', 'home', 'last_enemy'):
                _fail('PROPERTY_RANGE', here, '目标必须为 cell、home 或 last_enemy')
            elif field == 'action' and param not in (*ACTIONS, 'attack'):
                _fail('PROPERTY_RANGE', here, '未知动作')
            result[field] = param
        if 'cell' in expected:
            result['cell'] = self.cell(value['cell'], path + '.cell')
        if kind in _BRANCHES:
            children = _array(value['children'], path + '.children', 0, 200 if kind in ('selector', 'sequence') else 1)
            result['children'] = [self.tree(child, f'{path}.children[{i}]', depth + 1, count) for i, child in enumerate(children)]
        return result

    def property(self, spec, value, path):
        kind = spec['kind']
        if kind in ('int', 'bitmask32', 'float'):
            if kind == 'float':
                if type(value) not in (int, float):
                    _fail('PROPERTY_TYPE', path, '必须为数值')
                if abs(value) > 1e15:
                    _fail('PROPERTY_RANGE', path, '数值绝对值不能超过 1e15')
                value = float(value)
            elif type(value) is not int:
                _fail('PROPERTY_TYPE', path, '必须为整数记号')
            if abs(value) > 1e15 or not math.isfinite(value):
                _fail('PROPERTY_RANGE', path, '数值必须有限且绝对值不超过 1e15')
            low = 0 if kind == 'bitmask32' else spec.get('min', -math.inf)
            high = 4294967295 if kind == 'bitmask32' else spec.get('max', math.inf)
            if value < low or value > high or (spec.get('exclusive_min', False) and value == low):
                _fail('PROPERTY_RANGE', path, '数值超出允许范围')
            return value
        if kind == 'bool':
            if type(value) is not bool:
                _fail('PROPERTY_TYPE', path, '必须为布尔值')
            return value
        if kind == 'string':
            return _name(value, path)
        if kind == 'enum':
            _text(value, path)
            if value not in spec['options']:
                _fail('PROPERTY_RANGE', path, '未知选项')
            return value
        if kind == 'cell':
            return self.cell(value, path)
        if kind == 'cells':
            return self.cells(value, path)
        if kind == 'node_ref':
            return _id(value, path, empty=True)
        if kind == 'logic_rows':
            _array(value, path)
            registry = {r['type']: r for r in SCHEMA['logic'][spec['category']]}
            result = []
            for i, row in enumerate(value):
                here = f'{path}[{i}]'
                if type(row) is not dict or 'type' not in row:
                    _fail('MISSING_PROPERTY', here + '.type', '规则行缺少 type')
                if type(row['type']) is not str or row['type'] not in registry or row['type'] not in IMPLEMENTED_TYPES[spec['category']]:
                    _fail('UPDATE_REQUIRED', here + '.type', '未知或尚未实现的规则类型，pysim 需要更新')
                params = registry[row['type']]['parameters']
                _fields(row, ['type', *(p['name'] for p in params)], here)
                result.append({'type': row['type'], **{p['name']: self.property(p, row[p['name']], here + '.' + p['name']) for p in params}})
            return result
        if kind == 'signal_payload':
            if type(value) is not dict:
                _fail('PROPERTY_TYPE', path, '信号 payload 必须为对象')
            return deepcopy(value)
        if kind == 'action_list':
            _array(value, path, 1, 8)
            by_name = {}
            for i, row in enumerate(value):
                here = f'{path}[{i}]'
                if type(row) is not dict or 'name' not in row:
                    _fail('MISSING_PROPERTY', here + '.name', '动作缺少 name')
                name = row['name']
                if type(name) is not str or name not in ACTIONS or name in by_name:
                    _fail('PROPERTY_RANGE', here + '.name', '动作名未知或重复')
                _fields(row, ['name'] if name in ('destroy', 'jump') else ['name', 'quota'], here)
                if 'quota' in row:
                    _integer(row['quota'], 1, 100, here + '.quota')
                by_name[name] = dict(row)
            if 'wait' not in by_name:
                _fail('MISSING_PROPERTY', path, 'Action 必须包含 wait')
            return [by_name[name] for name in ACTIONS if name in by_name]
        if kind == 'route':
            _array(value, path)
            result = []
            for i, row in enumerate(value):
                here = f'{path}[{i}]'
                _fields(row, ['cell', 'wait'], here)
                result.append({'cell': self.cell(row['cell'], here + '.cell'), 'wait': _integer(row['wait'], 0, 10000, here + '.wait')})
            return result
        if kind == 'cell_frames':
            _array(value, path, 1, 100)
            result = []
            for i, row in enumerate(value):
                here = f'{path}[{i}]'
                _fields(row, ['ticks', 'cells'], here)
                result.append({'ticks': _integer(row['ticks'], 1, 2147483647, here + '.ticks'), 'cells': self.cells(row['cells'], here + '.cells')})
            return result
        if kind == 'key_values':
            _array(value, path)
            result, seen = [], set()
            for i, row in enumerate(value):
                here = f'{path}[{i}]'
                _fields(row, ['key', 'value'], here)
                key, text = _text(row['key'], here + '.key'), _text(row['value'], here + '.value')
                if not key or len(key) > 64 or '\r' in key or '\n' in key or key[0] in _KEY_EDGE_SPACE or key[-1] in _KEY_EDGE_SPACE or key in seen:
                    _fail('PROPERTY_RANGE', here + '.key', '属性名格式无效或重复')
                if len(text) > 256 or '\r' in text or '\n' in text:
                    _fail('PROPERTY_RANGE', here + '.value', '属性值须为最多 256 码位的单行文本')
                seen.add(key)
                result.append({'key': key, 'value': text})
            return result
        if kind == 'behavior_tree':
            return self.tree(value, path)
        _fail('UPDATE_REQUIRED', path, '未知属性 kind，pysim 需要更新')

    def properties(self, kind, raw, path):
        if type(raw) is not dict:
            _fail('PROPERTY_TYPE', path, 'properties 必须为对象')
        specs = SCHEMA['types'][kind]['properties']
        expected, result = [], {}
        for spec in specs:
            if not spec['sim']:
                continue
            if spec.get('omit_default') and spec['name'] not in raw:
                continue
            if 'requires' in spec:
                condition = spec['requires']
                if condition not in raw:
                    _fail('MISSING_PROPERTY', path + '.' + condition, '缺少 requires 所指字段')
                if raw[condition] == '':
                    continue
            expected.append(spec['name'])
        _fields(raw, expected, path)
        for spec in specs:
            if spec['name'] in expected:
                result[spec['name']] = self.property(spec, raw[spec['name']], path + '.' + spec['name'])
        return result

    def validate(self, raw):
        _fields(raw, ['format', 'version', 'uid', 'name', 'grid', 'rule', 'nodes'], '')
        if raw['format'] != 'sim-scene':
            _fail('UPDATE_REQUIRED', 'format', '仅支持 sim-scene；pysim 需要更新')
        if type(raw['version']) is not int or raw['version'] != EXPORT_VERSION:
            _fail('UPDATE_REQUIRED', 'version', '仅支持 sim-scene 8；pysim 需要更新')
        if type(raw['uid']) is not str or not _UID.fullmatch(raw['uid']):
            _fail('SCENE_UID', 'uid', '场景 uid 必须为小写 UUID v4')
        scene_name = _name(raw['name'], 'name')
        _fields(raw['grid'], ['columns', 'rows', 'cell_m'], 'grid')
        self.size = (_integer(raw['grid']['columns'], 1, 10000, 'grid.columns'), _integer(raw['grid']['rows'], 1, 10000, 'grid.rows'))
        if self.size[0] * self.size[1] > 10000:
            _fail('GRID_LIMIT', 'grid.columns', '网格总单元格数不能超过 10000')
        grid = self.properties('Grid', raw['grid'], 'grid')
        rule = raw['rule']
        if type(rule) is not dict or 'type' not in rule:
            _fail('MISSING_PROPERTY', 'rule.type', '缺少规则类型')
        if rule['type'] not in ('none', 'capture', 'fps'):
            _fail('UPDATE_REQUIRED', 'rule.type', '未知规则类型，pysim 需要更新')
        rule_specs = [s for s in SCHEMA['types']['Map']['properties'] if s.get('rule') == rule['type']]
        names = [s['name'].removeprefix(rule['type'] + '_') for s in rule_specs]
        _fields(rule, ['type', *names], 'rule')
        ordered_rule = {'type': rule['type']}
        for s, name in zip(rule_specs, names):
            ordered_rule[name] = self.property(s, rule[name], 'rule.' + name)
        nodes, ids, names, counts, unique = [], {}, set(), {}, set()
        if type(raw['nodes']) is not list:
            _fail('PROPERTY_TYPE', 'nodes', 'nodes 必须为数组')
        for i, node in enumerate(raw['nodes']):
            path = f'nodes[{i}]'
            _fields(node, ['id', 'type', 'parent', 'properties'], path)
            kind = node['type']
            if type(kind) is not str or kind not in SCHEMA['types'] or not SCHEMA['types'][kind]['parent']:
                _fail('UPDATE_REQUIRED', path + '.type', '未知对象类型，pysim 需要更新')
            _id(node['id'], path + '.id')
            if node['id'].lower() in _RESERVED:
                _fail('RESERVED_ID', path + '.id', '对象不能使用固定节点保留 id')
            if node['id'].lower() in ids:
                _fail('DUPLICATE_ID', path + '.id', '节点 id 不区分大小写唯一')
            ids[node['id'].lower()] = node['id']
            if node['parent'] != SCHEMA['types'][kind]['parent']:
                _fail('NODE_PARENT', path + '.parent', '父节点不符合类型登记')
            props = self.properties(kind, node['properties'], path + '.properties')
            if props['name'] in names:
                _fail('DUPLICATE_NAME', path + '.properties.name', '对象名称重复')
            names.add(props['name'])
            counts[kind] = counts.get(kind, 0) + 1
            limit = SCHEMA['types'][kind].get('max_count')
            if limit is not None and counts[kind] > limit:
                _fail('NODE_COUNT', path + '.type', '同类型节点超过数量上限')
            for spec in SCHEMA['types'][kind]['properties']:
                if spec.get('unique'):
                    key = kind, spec['name'], props[spec['name']]
                    if key in unique:
                        _fail('UNIQUE_VALUE', path + '.properties.' + spec['name'], '同类型属性值不能重复')
                    unique.add(key)
            if kind == 'character' and props['controller'] == 'behaviorTree' and not props['behavior']:
                _fail('REQUIRED_REFERENCE', path + '.properties.behavior', '行为树角色必须引用行为树')
            nodes.append({'id': node['id'], 'type': kind, 'parent': node['parent'], 'properties': props})
        self.references(nodes)
        self.occupancy(nodes)
        return {'format': raw['format'], 'version': raw['version'], 'uid': raw['uid'], 'name': scene_name, 'grid': grid, 'rule': ordered_rule, 'nodes': nodes}

    def references(self, nodes):
        by_id = {node['id']: node for node in nodes}
        def reference(target, targets, path):
            if target not in by_id or by_id[target]['type'] not in targets:
                _fail('NODE_REFERENCE', path, '引用必须精确指向已存在且类型符合 targets 的对象')
        for i, node in enumerate(nodes):
            for spec in SCHEMA['types'][node['type']]['properties']:
                if spec['name'] not in node['properties']:
                    continue
                path = f"nodes[{i}].properties.{spec['name']}"
                value = node['properties'][spec['name']]
                if spec['kind'] == 'node_ref' and value:
                    reference(value, spec['targets'], path)
                elif spec['kind'] == 'logic_rows':
                    registry = {r['type']: r for r in SCHEMA['logic'][spec['category']]}
                    for j, row in enumerate(value):
                        here = f'{path}[{j}]'
                        for param in registry[row['type']]['parameters']:
                            name = param['name']
                            if param['kind'] != 'node_ref':
                                continue
                            target = row[name]
                            if not target:
                                if param.get('required'):
                                    _fail('REQUIRED_REFERENCE', here + '.' + name, '规则参数引用不能为空')
                                continue
                            reference(target, param['targets'], here + '.' + name)
                            if param.get('loaded') and not by_id[target]['properties']['kind']:
                                _fail('NODE_REFERENCE', here + '.' + name, '引用的地形必须已加载')
                            if name == 'target' and 'payload' in row:
                                payload_specs = SCHEMA['types'][by_id[target]['type']]['signal_payload']
                                _fields(row['payload'], [s['name'] for s in payload_specs], here + '.payload')
                                row['payload'] = {s['name']: self.property(s, row['payload'][s['name']], here + '.payload.' + s['name']) for s in sorted(payload_specs, key=lambda s: s['name'])}
                                channel = by_id[target]['properties']
                                for field in payload_specs:
                                    if 'keys_from' not in field:
                                        continue
                                    expected, actual = channel[field['keys_from']], row['payload'][field['name']]
                                    for index in range(max(len(expected), len(actual))):
                                        if index >= len(actual) or index >= len(expected) or expected[index]['key'] != actual[index]['key']:
                                            _fail('SIGNAL_FIELDS', f"{here}.payload.{field['name']}[{index}].key", f"通道「{channel['name']}」的字段缺少、多出或顺序不一致")

    def occupancy(self, nodes):
        occupied = {}
        for i, node in enumerate(nodes):
            p, kind = node['properties'], node['type']
            if kind not in ('terrain', 'camera', 'character') or (kind == 'terrain' and not p['kind']) or not p['independent_occupy']:
                continue
            bits = p['collision_layer']
            field = 'cells' if kind == 'terrain' else 'position'
            points = p[field] if kind == 'terrain' else [p[field]]
            for point in points:
                cell = tuple(point)
                if bits & occupied.get(cell, 0):
                    _fail('OCCUPANCY_OVERLAP', f'nodes[{i}].properties.{field}', '对象占位的 collision_layer 位交集非零')
                occupied[cell] = occupied.get(cell, 0) | bits


class Scene:
    """An owned, validated export. export() returns an independent JSON snapshot."""
    def __init__(self, data: dict):
        self._data = _Validator().validate(deepcopy(data))

    def export(self) -> dict:
        return deepcopy(self._data)


def parse_scene(source: str | bytes) -> Scene:
    try:
        return Scene(loads(source))
    except JsonError as error:
        raise SceneError(error.code, error.path, f'{error.message}（line {error.line}）') from error


def load_scene(path: str | Path) -> Scene:
    try:
        source = Path(path).read_bytes()
    except OSError as error:
        raise SceneError('SCENE_IO', str(path), str(error)) from error
    return parse_scene(source)
