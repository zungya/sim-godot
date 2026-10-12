class_name PropertySpec extends RefCounted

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
var fields: Array[PropertySpec] = []
var active_key := ""
var label := ""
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
		&"float":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]: return _error("PROPERTY_TYPE", "Expected number")
			value = float(value)
		&"vec2", &"size", &"color":
			var count := 3 if kind == &"color" else 2
			if not value is Array or value.size() != count: return _error("PROPERTY_TYPE", "Expected %d components" % count)
			for index in count:
				if typeof(value[index]) not in ([TYPE_INT] if kind == &"size" else [TYPE_INT, TYPE_FLOAT]):
					return _error("PROPERTY_TYPE", "Invalid component type", "[%d]" % index)
				var message := _range(value[index], 1 if kind == &"size" else (0 if kind == &"color" else min_value), 2147483647 if kind == &"size" else (1 if kind == &"color" else max_value))
				if not message.is_empty(): return _error("PROPERTY_RANGE", message, "[%d]" % index)
			match kind:
				&"vec2": value = Vector2(value[0], value[1])
				&"size": value = Vector2i(value[0], value[1])
				&"color": value = Color(value[0], value[1], value[2], 1)
		&"cells":
			if not value is Array: return _error("PROPERTY_TYPE", "Expected cell array")
			if value.size() > 10000: return _error("PROPERTY_RANGE", "At most 10000 cells")
			var cells: Dictionary[Vector2i, bool] = {}
			for index in value.size():
				var cell: Variant = value[index]
				if not cell is Array or cell.size() != 2: return _error("PROPERTY_TYPE", "Expected cell coordinate", "[%d]" % index)
				for axis in 2:
					if typeof(cell[axis]) != TYPE_INT: return _error("PROPERTY_TYPE", "Expected integer coordinate", "[%d][%d]" % [index, axis])
					if cell[axis] < 0 or cell[axis] > 2147483647: return _error("PROPERTY_RANGE", "Coordinate outside range", "[%d][%d]" % [index, axis])
				var point := Vector2i(cell[0], cell[1])
				if cells.has(point): return _error("PROPERTY_RANGE", "Duplicate cell", "[%d]" % index)
				cells[point] = true
			return cells
		&"struct_map":
			if not value is Dictionary: return _error("PROPERTY_TYPE", "Expected attribute map")
			var attributes: Dictionary[String, Dictionary] = {}
			for key in value:
				if typeof(key) != TYPE_STRING: return _error("PROPERTY_TYPE", "Expected string kind key")
				if not key in options: return _error("UNKNOWN_PROPERTY", "Unknown kind: " + key, "." + key)
				if not value[key] is Dictionary: return _error("PROPERTY_TYPE", "Expected kind attributes", "." + key)
				var decoded := {}
				for field in value[key]:
					if typeof(field) != TYPE_STRING: return _error("PROPERTY_TYPE", "Expected string attribute key", "." + key)
					if _field(field) == null: return _error("UNKNOWN_PROPERTY", "Unknown attribute: " + field, "." + key + "." + field)
				for spec in fields:
					if not value[key].has(spec.name): return _error("MISSING_PROPERTY", "Missing attribute: " + spec.name, "." + key + "." + spec.name)
					var item: Variant = spec.decode(value[key][spec.name])
					if item is DecodeError:
						item.path = "." + key + "." + spec.name + item.path
						return item
					decoded[spec.name] = item
				attributes[key] = decoded
			return attributes
	var error := _runtime_error(value)
	return value if error == null else error

func encode(value: Variant) -> Variant:
	match kind:
		&"vec2", &"size": return [value.x, value.y]
		&"color": return [value.r, value.g, value.b]
		&"cells":
			var cells: Array = value.keys()
			cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
			var result: Array = []
			for cell in cells: result.append([cell.x, cell.y])
			return result
		&"struct_map":
			var result := {}
			for key in options:
				if not value.has(key): continue
				var attributes := {}
				for spec in fields: attributes[spec.name] = spec.encode(value[key][spec.name])
				result[key] = attributes
			return result
	return value

func check(value: Variant) -> String:
	var issue := check_error(value)
	return "" if issue == null else issue.message

func check_error(value: Variant) -> DecodeError:
	return _runtime_error(value)

func _runtime_error(value: Variant) -> DecodeError:
	var expected := {&"bool": TYPE_BOOL, &"int": TYPE_INT, &"float": TYPE_FLOAT, &"string": TYPE_STRING,
		&"enum": TYPE_STRING, &"vec2": TYPE_VECTOR2, &"size": TYPE_VECTOR2I, &"color": TYPE_COLOR,
		&"bitmask32": TYPE_INT, &"cells": TYPE_DICTIONARY, &"node_ref": TYPE_STRING,
		&"asset_path": TYPE_STRING, &"struct_map": TYPE_DICTIONARY}
	if typeof(value) != expected[kind]: return _error("PROPERTY_TYPE", "Expected " + String(kind))
	match kind:
		&"int", &"float", &"bitmask32":
			var message := _range(value, 0 if kind == &"bitmask32" else min_value, 4294967295 if kind == &"bitmask32" else max_value)
			if not message.is_empty(): return _error("PROPERTY_RANGE", message)
		&"string":
			if value.strip_edges().is_empty() or value.length() > 256 or value.contains("\n") or value.contains("\r"):
				return _error("PROPERTY_RANGE", "Name must be a nonblank single line, at most 256 characters")
		&"enum":
			if not value in options: return _error("PROPERTY_RANGE", "Unknown option: " + value)
		&"vec2", &"size", &"color":
			var components: Array = [value.r, value.g, value.b] if kind == &"color" else [value.x, value.y]
			for index in components.size():
				var message := _range(components[index], 1 if kind == &"size" else (0 if kind == &"color" else min_value), 2147483647 if kind == &"size" else (1 if kind == &"color" else max_value))
				if not message.is_empty(): return _error("PROPERTY_RANGE", message, "[%d]" % index)
			if kind == &"color" and value.a != 1.0: return _error("PROPERTY_RANGE", "Color alpha must be 1")
		&"cells":
			if value.size() > 10000: return _error("PROPERTY_RANGE", "At most 10000 cells")
			for cell in value:
				if typeof(cell) != TYPE_VECTOR2I or typeof(value[cell]) != TYPE_BOOL: return _error("PROPERTY_TYPE", "Expected Vector2i to bool cell set")
				if cell.x < 0 or cell.y < 0 or not value[cell]: return _error("PROPERTY_RANGE", "Expected nonnegative occupied cell")
		&"node_ref":
			if not value.is_empty() and not _valid_id(value): return _error("PROPERTY_RANGE", "Invalid node id")
		&"asset_path":
			if RegEx.create_from_string("^assets/[0-9a-f]{64}\\.(png|jpg|webp|bmp|avif|heif)$").search(value) == null:
				return _error("PROPERTY_RANGE", "Expected content-addressed project asset path")
		&"struct_map":
			for key in value:
				if typeof(key) != TYPE_STRING or not key in options: return _error("UNKNOWN_PROPERTY", "Unknown kind")
				if typeof(value[key]) != TYPE_DICTIONARY: return _error("PROPERTY_TYPE", "Expected kind attributes", "." + key)
				for field in value[key]:
					if typeof(field) != TYPE_STRING: return _error("PROPERTY_TYPE", "Expected string attribute key", "." + key)
					if _field(field) == null: return _error("UNKNOWN_PROPERTY", "Unknown attribute", "." + key + "." + field)
				for spec in fields:
					if not value[key].has(spec.name): return _error("MISSING_PROPERTY", "Missing attribute", "." + key + "." + spec.name)
					var error := spec._runtime_error(value[key][spec.name])
					if error != null:
						error.path = "." + key + "." + spec.name + error.path
						return error
	return null

func _field(field_name: String) -> PropertySpec:
	for spec in fields:
		if spec.name == field_name: return spec
	return null

func _range(value: Variant, lower: float, upper: float) -> String:
	if not is_finite(value) or abs(value) > 1e15: return "Number must be finite with magnitude at most 1e15"
	if value < lower or (exclusive_min and value == lower) or value > upper: return "Number outside allowed range"
	return ""

func _valid_id(value: String) -> bool:
	return value not in [".", ".."] and RegEx.create_from_string("^[A-Za-z0-9_.-]{1,128}$").search(value) != null

func _error(code: String, message: String, path := "") -> DecodeError:
	var result := DecodeError.new()
	result.code = code
	result.message = message
	result.path = path
	return result
