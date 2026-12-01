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
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]: return _error("PROPERTY_TYPE", "Property value must be numeric")
			value = float(value)
		&"vec2", &"size", &"cell", &"color":
			var count := 3 if kind == &"color" else 2
			if not value is Array or value.size() != count: return _error("PROPERTY_TYPE", "Property value must contain %d components" % count)
			for index in count:
				if typeof(value[index]) not in ([TYPE_INT] if kind in [&"size", &"cell"] else [TYPE_INT, TYPE_FLOAT]):
					return _error("PROPERTY_TYPE", "Incorrect component type", "[%d]" % index)
				var message := _range(value[index], 1 if kind == &"size" else (0 if kind in [&"cell", &"color"] else min_value), 2147483647 if kind in [&"size", &"cell"] else (1 if kind == &"color" else max_value))
				if not message.is_empty(): return _error("PROPERTY_RANGE", message, "[%d]" % index)
			match kind:
				&"vec2": value = Vector2(value[0], value[1])
				&"size", &"cell": value = Vector2i(value[0], value[1])
				&"color": value = Color(value[0], value[1], value[2], 1)
		&"cell_frames":
			if not value is Array: return _error("PROPERTY_TYPE", "Animation frames must be an array")
			if value.size() < 1 or value.size() > 100: return _error("PROPERTY_RANGE", "Animation must contain 1 to 100 frames")
			var frames: Array = []
			var cells_spec := PropertySpec.new("cells", &"cells")
			for index in value.size():
				var frame: Variant = value[index]
				var path := "[%d]" % index
				if not frame is Dictionary: return _error("PROPERTY_TYPE", "Each frame must be an object", path)
				if frame.size() != 2 or not frame.has("ticks") or not frame.has("cells"):
					return _error("PROPERTY_FIELDS", "Each frame must contain exactly ticks and cells", path)
				if typeof(frame.ticks) != TYPE_INT: return _error("PROPERTY_TYPE", "Duration in tick must be an integer", path + ".ticks")
				if frame.ticks < 1 or frame.ticks > 2147483647: return _error("PROPERTY_RANGE", "Duration in tick must be from 1 to 2147483647", path + ".ticks")
				var cells: Variant = cells_spec.decode(frame.cells)
				if cells is DecodeError: return _error(cells.code, cells.message, path + ".cells" + cells.path)
				frames.append({"ticks": frame.ticks, "cells": cells})
			return frames
		&"cells":
			if not value is Array: return _error("PROPERTY_TYPE", "Cells must be an array")
			if value.size() > 10000: return _error("PROPERTY_RANGE", "Cells must not contain more than 10000 coordinates")
			var cells: Dictionary[Vector2i, bool] = {}
			for index in value.size():
				var cell: Variant = value[index]
				if not cell is Array or cell.size() != 2: return _error("PROPERTY_TYPE", "Cell coordinates must contain two components", "[%d]" % index)
				for axis in 2:
					if typeof(cell[axis]) != TYPE_INT: return _error("PROPERTY_TYPE", "Coordinate components must be integers", "[%d][%d]" % [index, axis])
					if cell[axis] < 0 or cell[axis] > 2147483647: return _error("PROPERTY_RANGE", "Coordinate components must be from 0 to 2147483647", "[%d][%d]" % [index, axis])
				var point := Vector2i(cell[0], cell[1])
				if cells.has(point): return _error("PROPERTY_RANGE", "Duplicate cell coordinates", "[%d]" % index)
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
	if typeof(value) != RUNTIME_TYPES[kind]: return _error("PROPERTY_TYPE", "Expected property type: " + String(kind))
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
				return _error("PROPERTY_RANGE", "Name must be nonblank single-line text of at most 256 code points")
		&"enum":
			if not value in options: return _error("PROPERTY_RANGE", "Unknown option: " + value)
		&"vec2", &"size", &"cell", &"color":
			var components: Array = [value.r, value.g, value.b] if kind == &"color" else [value.x, value.y]
			for index in components.size():
				var message := _range(components[index], 1 if kind == &"size" else (0 if kind in [&"cell", &"color"] else min_value), 2147483647 if kind in [&"size", &"cell"] else (1 if kind == &"color" else max_value))
				if not message.is_empty(): return _error("PROPERTY_RANGE", message, "[%d]" % index)
			if kind == &"color" and value.a != 1.0: return _error("PROPERTY_RANGE", "RGB color alpha must be 1; opacity is stored separately")
		&"cells":
			if value.size() > 10000: return _error("PROPERTY_RANGE", "Cells must not contain more than 10000 coordinates")
			for cell in value:
				if typeof(cell) != TYPE_VECTOR2I or typeof(value[cell]) != TYPE_BOOL: return _error("PROPERTY_TYPE", "Cells must map integer coordinates to boolean values")
				if cell.x < 0 or cell.y < 0 or not value[cell]: return _error("PROPERTY_RANGE", "Cell coordinates must be nonnegative and their values must be true")
		&"action_list":
			var seen := {}
			for index in value.size():
				var row: Variant = value[index]
				var path := "[%d]" % index
				if not row is Dictionary: return _error("PROPERTY_TYPE", "Action row must be an object", path + ".name")
				if not row.has("name"): return _error("MISSING_PROPERTY", "Action is missing name", path + ".name")
				if typeof(row.name) != TYPE_STRING or row.name not in ACTION_NAMES: return _error("PROPERTY_RANGE", "Unknown action", path + ".name")
				if seen.has(row.name): return _error("PROPERTY_RANGE", "Duplicate action: " + row.name, path + ".name")
				seen[row.name] = true
				if row.name in ["destroy", "jump"]:
					if row.size() != 1: return _error("PROPERTY_FIELDS", "%s may contain only name; its duration is determined by the target" % row.name, path + ".quota")
				else:
					if not row.has("quota"): return _error("MISSING_PROPERTY", "Action is missing quota", path + ".quota")
					if row.size() != 2: return _error("PROPERTY_FIELDS", "Action may contain only name and quota", path + ".quota")
					if typeof(row.quota) != TYPE_INT: return _error("PROPERTY_TYPE", "Action Quota must be an integer", path + ".quota")
					if row.quota < 1 or row.quota > 100: return _error("PROPERTY_RANGE", "Action Quota must be from 1 to 100", path + ".quota")
			if not seen.has("wait"): return _error("MISSING_PROPERTY", "Action must include wait", "[%d].name" % value.size())
		&"key_values":
			if value.size() > 100: return _error("PROPERTY_RANGE", "Custom properties must not exceed 100 rows", "[100].key")
			var seen := {}
			for index in value.size():
				var row: Variant = value[index]
				var path := "[%d]" % index
				if not row is Dictionary: return _error("PROPERTY_TYPE", "Custom property row must be an object", path + ".key")
				if not row.has("key"): return _error("MISSING_PROPERTY", "Missing property key", path + ".key")
				if not row.has("value"): return _error("MISSING_PROPERTY", "Missing text value", path + ".value")
				if row.size() != 2: return _error("UNKNOWN_PROPERTY", "Property row may contain only key and value", path + ".key")
				if typeof(row.key) != TYPE_STRING: return _error("PROPERTY_TYPE", "Property key must be text", path + ".key")
				if row.key.is_empty() or row.key.length() > 64 or row.key.contains("\n") or row.key.contains("\r") or _edge_space.search(row.key) != null:
					return _error("PROPERTY_RANGE", "Property key must be single-line text of 1 to 64 code points without surrounding whitespace", path + ".key")
				if seen.has(row.key): return _error("PROPERTY_RANGE", "Duplicate property key: " + row.key, path + ".key")
				seen[row.key] = true
				if typeof(row.value) != TYPE_STRING: return _error("PROPERTY_TYPE", "Custom property value must be text", path + ".value")
				if row.value.length() > 256 or row.value.contains("\n") or row.value.contains("\r"):
					return _error("PROPERTY_RANGE", "Property value must be single-line text of at most 256 code points and may be empty", path + ".value")
		&"cell_frames":
			if value.size() < 1 or value.size() > 100: return _error("PROPERTY_RANGE", "Animation must contain 1 to 100 frames")
			var cells_spec := PropertySpec.new("cells", &"cells")
			for index in value.size():
				var frame: Variant = value[index]
				var path := "[%d]" % index
				if not frame is Dictionary: return _error("PROPERTY_TYPE", "Each frame must be an object", path)
				if frame.size() != 2 or not frame.has("ticks") or not frame.has("cells"):
					return _error("PROPERTY_FIELDS", "Each frame must contain exactly ticks and cells", path)
				if typeof(frame.ticks) != TYPE_INT: return _error("PROPERTY_TYPE", "Duration in tick must be an integer", path + ".ticks")
				if frame.ticks < 1 or frame.ticks > 2147483647: return _error("PROPERTY_RANGE", "Duration in tick must be from 1 to 2147483647", path + ".ticks")
				var issue := cells_spec.check_error(frame.cells)
				if issue != null: return _error(issue.code, issue.message, path + ".cells" + issue.path)
		&"node_ref":
			if not value.is_empty() and not NodeTypes.is_valid_id(value): return _error("PROPERTY_RANGE", "Invalid node id")
		&"asset_path":
			if _asset_pattern.search(value) == null:
				return _error("PROPERTY_RANGE", "Asset path must be project-relative and named by its content hash")
	return null

func canonical(value: Variant) -> Variant:
	if kind == &"behavior_tree": return BehaviorTreeData.ordered(value, false)
	if kind == &"logic_rows": return _logic_ordered(value)
	if kind in [&"action_list", &"signal_payload"]: return encode(value)
	return value.duplicate(true) if value is Array or value is Dictionary else value

func _route_error(value: Variant, json: bool) -> DecodeError:
	if not value is Array: return _error("PROPERTY_TYPE", "Route must be an array")
	if value.size() > 100: return _error("PROPERTY_RANGE", "Route must not exceed 100 points", "[100]")
	var cell_spec := PropertySpec.new("cell", &"cell")
	for index in value.size():
		var row: Variant = value[index]
		var path := "[%d]" % index
		if not row is Dictionary: return _error("PROPERTY_TYPE", "Route point must be an object", path)
		for field in ["cell", "wait"]:
			if not row.has(field): return _error("MISSING_PROPERTY", "Route point is missing " + field, path + "." + field)
		for field in row:
			if field not in ["cell", "wait"]: return _error("UNKNOWN_PROPERTY", "Route point contains an unknown field", path + "." + str(field))
		var issue: DecodeError
		if json:
			var decoded: Variant = cell_spec.decode(row.cell)
			if decoded is DecodeError: issue = decoded
		else: issue = cell_spec.check_error(row.cell)
		if issue != null: return _error(issue.code, issue.message, path + ".cell" + issue.path)
		if typeof(row.wait) != TYPE_INT: return _error("PROPERTY_TYPE", "Wait duration in tick must be an integer", path + ".wait")
		if row.wait < 0 or row.wait > 10000: return _error("PROPERTY_RANGE", "Wait duration in tick must be from 0 to 10000", path + ".wait")
	return null

func _range(value: Variant, lower: float, upper: float) -> String:
	if not is_finite(value) or abs(value) > 1e15: return "Value must be finite with an absolute value of at most 1e15"
	if value < lower or (exclusive_min and value == lower) or value > upper: return "Value is outside the allowed range"
	return ""

func _error(code: String, message: String, path := "") -> DecodeError:
	var result := DecodeError.new()
	result.code = code
	result.message = message
	result.path = path
	return result

func _logic_error(value: Variant, json: bool) -> DecodeError:
	if not value is Array: return _error("PROPERTY_TYPE", "Rule list must be an array")
	if value.size() > 100: return _error("PROPERTY_RANGE", "Rule list must not exceed 100 rows", "[100]")
	for index in value.size():
		var row: Variant = value[index]
		var path := "[%d]" % index
		if not row is Dictionary: return _error("PROPERTY_TYPE", "Rule row must be an object", path)
		if not row.has("type"): return _error("MISSING_PROPERTY", "Rule row is missing type", path + ".type")
		if typeof(row.type) != TYPE_STRING: return _error("PROPERTY_TYPE", "Rule type must be text", path + ".type")
		var entry := LogicTypes.find(category, row.type)
		if entry == null: return _error("PROPERTY_RANGE", "Unknown rule type: " + row.type, path + ".type")
		var names := ["type"]
		for parameter in entry.parameters():
			names.append(parameter.name)
			if not row.has(parameter.name): return _error("MISSING_PROPERTY", "Rule row is missing " + parameter.name, path + "." + parameter.name)
			var issue: DecodeError
			if json:
				var decoded: Variant = parameter.decode(row[parameter.name])
				if decoded is DecodeError: issue = decoded
			else: issue = parameter.check_error(row[parameter.name])
			if issue != null: return _error(issue.code, issue.message, path + "." + parameter.name + issue.path)
		for field in row:
			if field not in names: return _error("UNKNOWN_PROPERTY", "Rule row contains an unknown field: " + str(field), path + "." + str(field))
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
