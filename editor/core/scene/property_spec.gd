class_name PropertySpec extends RefCounted

const ACTION_NAMES := ["up", "down", "left", "right", "wait", "pick", "destroy", "jump"]
const RUNTIME_TYPES := {&"bool": TYPE_BOOL, &"int": TYPE_INT, &"float": TYPE_FLOAT, &"string": TYPE_STRING,
	&"enum": TYPE_STRING, &"vec2": TYPE_VECTOR2, &"size": TYPE_VECTOR2I, &"cell": TYPE_VECTOR2I, &"color": TYPE_COLOR,
	&"bitmask32": TYPE_INT, &"cells": TYPE_DICTIONARY, &"node_ref": TYPE_STRING,
	&"asset_path": TYPE_STRING, &"cell_frames": TYPE_ARRAY, &"key_values": TYPE_ARRAY, &"action_list": TYPE_ARRAY,
	&"logic_rows": TYPE_ARRAY, &"signal_payload": TYPE_DICTIONARY, &"route": TYPE_ARRAY, &"behavior_tree": TYPE_DICTIONARY}
static var _edge_space := RegEx.create_from_string("(*UCP)(^\\s|\\s$)")
static var _asset_pattern := RegEx.create_from_string("^assets/[0-9a-f]{64}\\.(png|jpg|webp|bmp|avif|heif)$")

class DecodeError extends RefCounted:
	var code: String
	var message: String
	var path := ""

var name: String
var kind: StringName
var default: Variant
var min_value := -INF
var max_value := INF
var exclusive_min := false
var options := PackedStringArray()
var targets := PackedStringArray()
var category := ""
var keys_from := ""
var required := false
var loaded := false
var requires := ""
var rule := ""
var sim := true
## Omit a simulation field at its default to keep older exports byte-stable.
var omit_default := false
var unique := false
var label := ""
var suffix := ""
var option_labels: Dictionary[String, String] = {}
var group := ""
var editor: StringName

func _init(p_name := "", p_kind: StringName = &"", p_default: Variant = null) -> void:
	name = p_name
	kind = p_kind
	default = p_default
	label = p_name

func decode(json_value: Variant) -> Variant:
	var value: Variant = json_value
	match kind:
		&"logic_rows":
			var issue := _logic_error(value, true)
			if issue != null: return issue
			return _logic_ordered(value, false, true)
		&"behavior_tree":
			var issue := BehaviorTreeData.check(value, true)
			if not issue.is_empty(): return _error(issue.code, issue.message, issue.path)
			return BehaviorTreeData.ordered(value, false, true)
		&"route":
			var issue := _route_error(value, true)
			if issue != null: return issue
			var result: Array = []
			for row in value: result.append({"cell": Vector2i(row.cell[0], row.cell[1]), "wait": row.wait})
			return result
		&"float":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]: return _error("PROPERTY_TYPE", "属性值必须为数值")
			value = float(value)
		&"vec2", &"size", &"cell", &"color":
			var count := 3 if kind == &"color" else 2
			if not value is Array or value.size() != count: return _error("PROPERTY_TYPE", "属性值必须包含 %d 个分量" % count)
			for index in count:
				if typeof(value[index]) not in ([TYPE_INT] if kind in [&"size", &"cell"] else [TYPE_INT, TYPE_FLOAT]):
					return _error("PROPERTY_TYPE", "分量类型不正确", "[%d]" % index)
				var message := _range(value[index], 1 if kind == &"size" else (0 if kind in [&"cell", &"color"] else min_value), 2147483647 if kind in [&"size", &"cell"] else (1 if kind == &"color" else max_value))
				if not message.is_empty(): return _error("PROPERTY_RANGE", message, "[%d]" % index)
			match kind:
				&"vec2": value = Vector2(value[0], value[1])
				&"size", &"cell": value = Vector2i(value[0], value[1])
				&"color": value = Color(value[0], value[1], value[2], 1)
		&"cell_frames":
			if not value is Array: return _error("PROPERTY_TYPE", "动画帧必须为数组")
			if value.size() < 1 or value.size() > 100: return _error("PROPERTY_RANGE", "动画必须包含 1～100 帧")
			var frames: Array = []
			var cells_spec := PropertySpec.new("cells", &"cells")
			for index in value.size():
				var frame: Variant = value[index]
				var path := "[%d]" % index
				if not frame is Dictionary: return _error("PROPERTY_TYPE", "每帧必须为对象", path)
				if frame.size() != 2 or not frame.has("ticks") or not frame.has("cells"):
					return _error("PROPERTY_FIELDS", "每帧必须恰好包含 ticks 和 cells", path)
				if typeof(frame.ticks) != TYPE_INT: return _error("PROPERTY_TYPE", "持续 tick 必须为整数", path + ".ticks")
				if frame.ticks < 1 or frame.ticks > 2147483647: return _error("PROPERTY_RANGE", "持续 tick 必须在 1～2147483647 范围内", path + ".ticks")
				var cells: Variant = cells_spec.decode(frame.cells)
				if cells is DecodeError: return _error(cells.code, cells.message, path + ".cells" + cells.path)
				frames.append({"ticks": frame.ticks, "cells": cells})
			return frames
		&"cells":
			if not value is Array: return _error("PROPERTY_TYPE", "格子集合必须为数组")
			if value.size() > 10000: return _error("PROPERTY_RANGE", "格子集合不能超过 10000 个坐标")
			var cells: Dictionary[Vector2i, bool] = {}
			for index in value.size():
				var cell: Variant = value[index]
				if not cell is Array or cell.size() != 2: return _error("PROPERTY_TYPE", "格子坐标必须包含两个分量", "[%d]" % index)
				for axis in 2:
					if typeof(cell[axis]) != TYPE_INT: return _error("PROPERTY_TYPE", "坐标分量必须为整数", "[%d][%d]" % [index, axis])
					if cell[axis] < 0 or cell[axis] > 2147483647: return _error("PROPERTY_RANGE", "坐标分量必须在 0～2147483647 范围内", "[%d][%d]" % [index, axis])
				var point := Vector2i(cell[0], cell[1])
				if cells.has(point): return _error("PROPERTY_RANGE", "格子坐标重复", "[%d]" % index)
				cells[point] = true
			return cells
	var error := _runtime_error(value)
	if error != null: return error
	return encode(value) if kind in [&"action_list", &"signal_payload"] else value

func encode(value: Variant) -> Variant:
	match kind:
		&"logic_rows": return _logic_ordered(value, true)
		&"signal_payload": return _payload_ordered(value)
		&"behavior_tree": return BehaviorTreeData.ordered(value, true)
		&"route":
			var result: Array = []
			for row in value: result.append({"cell": [row.cell.x, row.cell.y], "wait": row.wait})
			return result
		&"action_list":
			var result: Array = []
			for row in value: result.append({"name": row.name} if row.name in ["destroy", "jump"] else {"name": row.name, "quota": row.quota})
			result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ACTION_NAMES.find(a.name) < ACTION_NAMES.find(b.name))
			return result
		&"key_values":
			var result: Array = []
			for row in value: result.append({"key": row.key, "value": row.value})
			return result
		&"vec2": return [_component(value.x), _component(value.y)]
		&"size", &"cell": return [value.x, value.y]
		&"color": return [_component(value.r), _component(value.g), _component(value.b)]
		&"cell_frames":
			var result: Array = []
			var cells_spec := PropertySpec.new("cells", &"cells")
			for frame in value: result.append({"ticks": frame.ticks, "cells": cells_spec.encode(frame.cells)})
			return result
		&"cells":
			var cells: Array = value.keys()
			cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
			var result: Array = []
			for cell in cells: result.append([cell.x, cell.y])
			return result
	return value

static func _component(value: float) -> float:
	if value == 0.0: return value
	var exponent := floori(log(abs(value)) / log(10.0))
	var mantissa := value / pow(10.0, exponent)
	var candidate := value
	# Nine significant digits always round-trip a float32; start at six for readable text.
	for digits in range(6, 10):
		candidate = (String.num(mantissa, digits - 1) + "e%d" % exponent).to_float()
		if Vector2(candidate, 0).x == value: break
	return candidate

func check(value: Variant) -> String:
	var issue := check_error(value)
	return "" if issue == null else issue.message

func check_error(value: Variant) -> DecodeError:
	return _runtime_error(value)

func _runtime_error(value: Variant) -> DecodeError:
	if typeof(value) != RUNTIME_TYPES[kind]: return _error("PROPERTY_TYPE", "属性类型应为：" + String(kind))
	match kind:
		&"logic_rows": return _logic_error(value, false)
		&"behavior_tree":
			var issue := BehaviorTreeData.check(value)
			if not issue.is_empty(): return _error(issue.code, issue.message, issue.path)
		&"route": return _route_error(value, false)
		&"int", &"float", &"bitmask32":
			var message := _range(value, 0 if kind == &"bitmask32" else min_value, 4294967295 if kind == &"bitmask32" else max_value)
			if not message.is_empty(): return _error("PROPERTY_RANGE", message)
		&"string":
			if value.strip_edges().is_empty() or value.length() > 256 or value.contains("\n") or value.contains("\r"):
				return _error("PROPERTY_RANGE", "名称必须为非空白的单行文本，且不能超过 256 个字符")
		&"enum":
			if not value in options: return _error("PROPERTY_RANGE", "未知选项：" + value)
		&"vec2", &"size", &"cell", &"color":
			var components: Array = [value.r, value.g, value.b] if kind == &"color" else [value.x, value.y]
			for index in components.size():
				var message := _range(components[index], 1 if kind == &"size" else (0 if kind in [&"cell", &"color"] else min_value), 2147483647 if kind in [&"size", &"cell"] else (1 if kind == &"color" else max_value))
				if not message.is_empty(): return _error("PROPERTY_RANGE", message, "[%d]" % index)
			if kind == &"color" and value.a != 1.0: return _error("PROPERTY_RANGE", "RGB 颜色的 Alpha 必须为 1，不透明度由独立属性保存")
		&"cells":
			if value.size() > 10000: return _error("PROPERTY_RANGE", "格子集合不能超过 10000 个坐标")
			for cell in value:
				if typeof(cell) != TYPE_VECTOR2I or typeof(value[cell]) != TYPE_BOOL: return _error("PROPERTY_TYPE", "格子集合必须以整数坐标为键、布尔值为值")
				if cell.x < 0 or cell.y < 0 or not value[cell]: return _error("PROPERTY_RANGE", "格子坐标必须非负，且对应值必须为 true")
		&"action_list":
			var seen := {}
			for index in value.size():
				var row: Variant = value[index]
				var path := "[%d]" % index
				if not row is Dictionary: return _error("PROPERTY_TYPE", "动作行必须为对象", path + ".name")
				if not row.has("name"): return _error("MISSING_PROPERTY", "动作缺少 name", path + ".name")
				if typeof(row.name) != TYPE_STRING or row.name not in ACTION_NAMES: return _error("PROPERTY_RANGE", "未知动作", path + ".name")
				if seen.has(row.name): return _error("PROPERTY_RANGE", "动作不能重复：" + row.name, path + ".name")
				seen[row.name] = true
				if row.name in ["destroy", "jump"]:
					if row.size() != 1: return _error("PROPERTY_FIELDS", "%s 只能包含 name，耗时由目标决定" % row.name, path + ".quota")
				else:
					if not row.has("quota"): return _error("MISSING_PROPERTY", "动作缺少 quota", path + ".quota")
					if row.size() != 2: return _error("PROPERTY_FIELDS", "动作只能包含 name 和 quota", path + ".quota")
					if typeof(row.quota) != TYPE_INT: return _error("PROPERTY_TYPE", "动作 Quota 必须为整数", path + ".quota")
					if row.quota < 1 or row.quota > 100: return _error("PROPERTY_RANGE", "动作 Quota 必须在 1～100 范围内", path + ".quota")
			if not seen.has("wait"): return _error("MISSING_PROPERTY", "Action 必须包含 wait", "[%d].name" % value.size())
		&"key_values":
			if value.size() > 100: return _error("PROPERTY_RANGE", "自定义属性不能超过 100 行", "[100].key")
			var seen := {}
			for index in value.size():
				var row: Variant = value[index]
				var path := "[%d]" % index
				if not row is Dictionary: return _error("PROPERTY_TYPE", "自定义属性行必须为对象", path + ".key")
				if not row.has("key"): return _error("MISSING_PROPERTY", "缺少属性名 key", path + ".key")
				if not row.has("value"): return _error("MISSING_PROPERTY", "缺少文本值 value", path + ".value")
				if row.size() != 2: return _error("UNKNOWN_PROPERTY", "属性行只能包含 key 和 value", path + ".key")
				if typeof(row.key) != TYPE_STRING: return _error("PROPERTY_TYPE", "属性名必须为文本", path + ".key")
				if row.key.is_empty() or row.key.length() > 64 or row.key.contains("\n") or row.key.contains("\r") or _edge_space.search(row.key) != null:
					return _error("PROPERTY_RANGE", "属性名须为 1～64 个码位的单行文本，首尾不能有空白", path + ".key")
				if seen.has(row.key): return _error("PROPERTY_RANGE", "属性名不能重复：" + row.key, path + ".key")
				seen[row.key] = true
				if typeof(row.value) != TYPE_STRING: return _error("PROPERTY_TYPE", "自定义属性值必须为文本", path + ".value")
				if row.value.length() > 256 or row.value.contains("\n") or row.value.contains("\r"):
					return _error("PROPERTY_RANGE", "属性值必须为不超过 256 个码位的单行文本，可以为空", path + ".value")
		&"cell_frames":
			if value.size() < 1 or value.size() > 100: return _error("PROPERTY_RANGE", "动画必须包含 1～100 帧")
			var cells_spec := PropertySpec.new("cells", &"cells")
			for index in value.size():
				var frame: Variant = value[index]
				var path := "[%d]" % index
				if not frame is Dictionary: return _error("PROPERTY_TYPE", "每帧必须为对象", path)
				if frame.size() != 2 or not frame.has("ticks") or not frame.has("cells"):
					return _error("PROPERTY_FIELDS", "每帧必须恰好包含 ticks 和 cells", path)
				if typeof(frame.ticks) != TYPE_INT: return _error("PROPERTY_TYPE", "持续 tick 必须为整数", path + ".ticks")
				if frame.ticks < 1 or frame.ticks > 2147483647: return _error("PROPERTY_RANGE", "持续 tick 必须在 1～2147483647 范围内", path + ".ticks")
				var issue := cells_spec.check_error(frame.cells)
				if issue != null: return _error(issue.code, issue.message, path + ".cells" + issue.path)
		&"node_ref":
			if not value.is_empty() and not NodeTypes.is_valid_id(value): return _error("PROPERTY_RANGE", "节点 id 格式无效")
		&"asset_path":
			if _asset_pattern.search(value) == null:
				return _error("PROPERTY_RANGE", "资产路径必须为项目内按内容哈希命名的相对路径")
	return null

func canonical(value: Variant) -> Variant:
	if kind == &"behavior_tree": return BehaviorTreeData.ordered(value, false)
	if kind == &"logic_rows": return _logic_ordered(value)
	if kind in [&"action_list", &"signal_payload"]: return encode(value)
	return value.duplicate(true) if value is Array or value is Dictionary else value

func _route_error(value: Variant, json: bool) -> DecodeError:
	if not value is Array: return _error("PROPERTY_TYPE", "路线必须为数组")
	if value.size() > 100: return _error("PROPERTY_RANGE", "路线最多 100 个点", "[100]")
	var cell_spec := PropertySpec.new("cell", &"cell")
	for index in value.size():
		var row: Variant = value[index]
		var path := "[%d]" % index
		if not row is Dictionary: return _error("PROPERTY_TYPE", "路线点必须为对象", path)
		for field in ["cell", "wait"]:
			if not row.has(field): return _error("MISSING_PROPERTY", "路线点缺少 " + field, path + "." + field)
		for field in row:
			if field not in ["cell", "wait"]: return _error("UNKNOWN_PROPERTY", "路线点含未知字段", path + "." + str(field))
		var issue: DecodeError
		if json:
			var decoded: Variant = cell_spec.decode(row.cell)
			if decoded is DecodeError: issue = decoded
		else: issue = cell_spec.check_error(row.cell)
		if issue != null: return _error(issue.code, issue.message, path + ".cell" + issue.path)
		if typeof(row.wait) != TYPE_INT: return _error("PROPERTY_TYPE", "停留 tick 必须为整数", path + ".wait")
		if row.wait < 0 or row.wait > 10000: return _error("PROPERTY_RANGE", "停留 tick 必须在 0～10000 范围内", path + ".wait")
	return null

func _range(value: Variant, lower: float, upper: float) -> String:
	if not is_finite(value) or abs(value) > 1e15: return "数值必须为有限数，且绝对值不能超过 1e15"
	if value < lower or (exclusive_min and value == lower) or value > upper: return "数值超出允许范围"
	return ""

func _error(code: String, message: String, path := "") -> DecodeError:
	var result := DecodeError.new()
	result.code = code
	result.message = message
	result.path = path
	return result

func _logic_error(value: Variant, json: bool) -> DecodeError:
	if not value is Array: return _error("PROPERTY_TYPE", "规则列表必须为数组")
	if value.size() > 100: return _error("PROPERTY_RANGE", "规则列表最多 100 行", "[100]")
	for index in value.size():
		var row: Variant = value[index]
		var path := "[%d]" % index
		if not row is Dictionary: return _error("PROPERTY_TYPE", "规则行必须为对象", path)
		if not row.has("type"): return _error("MISSING_PROPERTY", "规则行缺少 type", path + ".type")
		if typeof(row.type) != TYPE_STRING: return _error("PROPERTY_TYPE", "规则类型必须为文本", path + ".type")
		var entry := LogicTypes.find(category, row.type)
		if entry == null: return _error("PROPERTY_RANGE", "未知的规则类型：" + row.type, path + ".type")
		var names := ["type"]
		for parameter in entry.parameters():
			names.append(parameter.name)
			if not row.has(parameter.name): return _error("MISSING_PROPERTY", "规则行缺少 " + parameter.name, path + "." + parameter.name)
			var issue: DecodeError
			if json:
				var decoded: Variant = parameter.decode(row[parameter.name])
				if decoded is DecodeError: issue = decoded
			else: issue = parameter.check_error(row[parameter.name])
			if issue != null: return _error(issue.code, issue.message, path + "." + parameter.name + issue.path)
		for field in row:
			if field not in names: return _error("UNKNOWN_PROPERTY", "规则行含未知字段：" + str(field), path + "." + str(field))
	return null

func _logic_ordered(value: Array, encoding := false, json := false) -> Array:
	var result: Array = []
	for row in value:
		var ordered := {"type": row.type}
		for parameter in LogicTypes.find(category, row.type).parameters():
			ordered[parameter.name] = parameter.encode(row[parameter.name]) if encoding else (parameter.decode(row[parameter.name]) if json else parameter.canonical(row[parameter.name]))
		result.append(ordered)
	return result

static func _payload_ordered(value: Variant) -> Variant:
	if value is Array: return value.map(_payload_ordered)
	if value is Dictionary:
		var result := {}
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		for key in keys: result[key] = _payload_ordered(value[key])
		return result
	return value
