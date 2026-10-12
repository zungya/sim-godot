## Versioned text node schema. Parsing and scene validation never mutate live data.
class_name SceneCodec
extends RefCounted

const FORMAT := "sim-node"
const VERSION := 1
const FIXED_KEYS: Array[String] = ["map", "image", "grid", "entity", "staticEntity", "dynamicEntity", "semantic", "trigger", "signal"]
const ENVELOPE_KEYS := ["format", "version", "id", "type", "parent", "properties"]
const ATTRIBUTE_KEYS := ["visible", "opacity", "color", "collision_layer", "collision_mask", "priority", "can_be_destroyed", "destroy_timecost", "destroy_event_trigger"]
## Explicit runtime-only fields prevent newly added data from disappearing on save.
const RUNTIME_SCENE_KEYS := ["scene_uid", "name", "image_path", "image_texture", "image_size", "image_offset", "w", "h", "cell", "cell_m", "meters_per_pixel", "grid_visible", "visibility", "scene_items", "measure_start", "measure_end", "real_length_m", "_recovery_placeholder"]
const RUNTIME_ITEM_KEYS := ["id", "name", "layer", "type"]
const RUNTIME_TERRAIN_KEYS := ["terrain_preset", "terrain_cells", "terrain_attributes", "terrain_revision"]
const MAX_COORDINATE := 2147483647
const MAX_NUMBER := 1.0e15
const MAX_DEPTH := 64

static func normalize_key(key: String) -> String:
	return "map" if key.is_empty() else key

static func ensure_identity(m: Dictionary) -> String:
	if str(m.get("scene_uid", "")).is_empty():
		var bytes := Crypto.new().generate_random_bytes(16)
		bytes[6] = (bytes[6] & 0x0f) | 0x40
		bytes[8] = (bytes[8] & 0x3f) | 0x80
		var hex := bytes.hex_encode()
		m.scene_uid = "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
	return str(m.scene_uid)

static func node_keys(m: Dictionary) -> Array[String]:
	var result: Array[String] = FIXED_KEYS.duplicate()
	if m.get("scene_items", []) is Array:
		for item in m.get("scene_items", []):
			if item is Dictionary:
				result.append("item:" + str(item.get("id", "")))
	return result

static func _item(m: Dictionary, key: String) -> Dictionary:
	if not m.get("scene_items", []) is Array: return {}
	for item in m.get("scene_items", []):
		if item is Dictionary and "item:" + str(item.get("id", "")) == key:
			return item
	return {}

static func _type(m: Dictionary, key: String) -> String:
	match key:
		"map": return "Map"
		"image": return "Basemap"
		"grid": return "Grid"
	return "Layer" if key in FIXED_KEYS else str(_item(m, key).get("type", ""))

static func _parent(m: Dictionary, key: String) -> String:
	return str(MapLayers.PARENTS.get(key, "")) if key in FIXED_KEYS else str(_item(m, key).get("layer", ""))

static func _supports_visibility(key: String, parent: String) -> bool:
	return key not in ["trigger", "signal"] if key in FIXED_KEYS else parent in MapLayers.VISUAL_LAYERS

static func _vector(value: Variant) -> Variant:
	return [value.x, value.y] if value is Vector2 or value is Vector2i else value

static func _encode_attributes(item: Dictionary) -> Dictionary:
	var result := {}
	var records: Variant = item.get("terrain_attributes", {})
	if not records is Dictionary: return {"__invalid_attributes": records}
	for preset in records:
		var source: Variant = records[preset]
		if not source is Dictionary:
			result[preset] = source
			continue
		var attributes: Dictionary = source.duplicate(true)
		if attributes.get("color") is Color:
			var color: Color = attributes.color
			attributes.color = [color.r, color.g, color.b]
		result[preset] = attributes
	var active := str(item.get("terrain_preset", ""))
	if TerrainPresets.KINDS.has(active) and not result.has(active):
		var attributes := TerrainPresets.attributes(active)
		var color: Color = attributes.color
		attributes.color = [color.r, color.g, color.b]
		result[active] = attributes
	return result

static func encode_node(m: Dictionary, raw_key: String) -> Dictionary:
	var key := normalize_key(raw_key)
	if key not in node_keys(m): return {}
	var parent := _parent(m, key)
	var properties := {}
	if _supports_visibility(key, parent):
		var visible: Variant = m.get("visibility", {}).get(key, true) if m.get("visibility", {}) is Dictionary else true
		if key.begins_with("item:"):
			var item := _item(m, key)
			var active := str(item.get("terrain_preset", ""))
			if TerrainPresets.KINDS.has(active):
				var records: Variant = item.get("terrain_attributes", {})
				if records is Dictionary:
					var attributes: Variant = records.get(active, TerrainPresets.attributes(active))
					if attributes is Dictionary: visible = attributes.get("visible", visible)
		properties.visible = visible
	match key:
		"map": properties.name = m.get("name", "")
		"image":
			properties.image_path = m.get("image_path", "")
			properties.image_size = _vector(m.get("image_size", Vector2.ZERO))
			properties.image_offset = _vector(m.get("image_offset", Vector2.ZERO))
			for field in ["measure_start", "measure_end", "real_length_m"]:
				if m.has(field): properties[field] = _vector(m[field])
		"grid":
			for field in ["w", "h", "cell", "cell_m", "meters_per_pixel", "grid_visible"]:
				properties[field] = m.get(field, false if field == "grid_visible" else 0)
		_:
			if key.begins_with("item:"):
				var item := _item(m, key)
				properties.name = item.get("name", "")
				if item.get("type") == "terrain":
					properties.terrain_preset = item.get("terrain_preset", "")
					var cells: Array = []
					var runtime_cells: Variant = item.get("terrain_cells", {})
					if runtime_cells is Dictionary:
						for cell in runtime_cells: cells.append(_vector(cell))
						cells.sort_custom(func(a: Variant, b: Variant) -> bool:
							if not a is Array or not b is Array or a.size() != 2 or b.size() != 2: return false
							if not _number(a[0]) or not _number(a[1]) or not _number(b[0]) or not _number(b[1]): return false
							return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
						properties.terrain_cells = cells
					else: properties.terrain_cells = runtime_cells
					properties.terrain_attributes = _encode_attributes(item)
	return {"format": FORMAT, "version": VERSION, "id": key, "type": _type(m, key), "parent": parent, "properties": properties}

static func node_text(m: Dictionary, key: String) -> String:
	return JSON.stringify(encode_node(m, key), "\t", false, true) + "\n"

static func _diagnostic(code: String, message: String, key: String, file: String = "", field: String = "", line: int = 1, uid: String = "") -> Dictionary:
	return {"severity": "error", "code": code, "message": message, "node_id": key, "file": file, "line": maxi(1, line), "field": field,
		"scene_uid": uid, "node_key": key, "path": file}

static func _field_line(source: String, field: String) -> int:
	var name := field.get_slice(".", field.get_slice_count(".") - 1).get_slice("[", 0)
	var position := source.find(JSON.stringify(name) + ":")
	if position < 0: position = source.find(JSON.stringify(name))
	return source.substr(0, position).count("\n") + 1 if position >= 0 else 1

static func _error(errors: Array[Dictionary], code: String, message: String, key: String, file: String, field: String, source: String = "") -> void:
	errors.append(_diagnostic(code, message, key, file, field, _field_line(source, field)))

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= MAX_NUMBER

static func _same_ratio(a: float, b: float) -> bool:
	return is_finite(a) and is_finite(b) and absf(a - b) <= maxf(absf(a), absf(b)) * 0.00002

static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value) and float(value) == floorf(float(value)) and float(value) >= low and float(value) <= high

static func _identifier(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 128: return false
	for character in value:
		if not character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-": return false
	return value != "." and value != ".."

static func _safe_path(value: String) -> bool:
	for character in value:
		if character.unicode_at(0) < 32: return false
	return true

static func _uuid(value: String) -> bool:
	if value.length() != 36: return false
	for index in value.length():
		if index in [8, 13, 18, 23]:
			if value[index] != "-": return false
		elif not value[index] in "0123456789abcdef": return false
	return true

static func _keys(properties: Dictionary, required: Array, optional: Array, errors: Array[Dictionary], key: String, file: String, prefix: String, source: String) -> void:
	for field in required:
		if not properties.has(field): _error(errors, "MISSING_PROPERTY", "缺少必需属性：" + str(field), key, file, prefix + str(field), source)
	for field in properties:
		if field not in required and field not in optional:
			_error(errors, "UNKNOWN_PROPERTY", "未定义的属性：" + str(field), key, file, prefix + str(field), source)

static func _bool(properties: Dictionary, field: String, errors: Array[Dictionary], key: String, file: String, prefix: String, source: String) -> void:
	if properties.has(field) and not properties[field] is bool:
		_error(errors, "PROPERTY_TYPE", field + " 必须为布尔值。", key, file, prefix + field, source)

static func _positive(properties: Dictionary, field: String, errors: Array[Dictionary], key: String, file: String, prefix: String, source: String) -> void:
	if properties.has(field) and (not _number(properties[field]) or float(properties[field]) <= 0):
		_error(errors, "PROPERTY_RANGE", field + " 必须为有限的正数。", key, file, prefix + field, source)

static func _vector_valid(value: Variant, positive: bool = false, nonnegative: bool = false) -> bool:
	if not value is Array or value.size() != 2: return false
	for number in value:
		if not _number(number) or (positive and number <= 0) or (nonnegative and number < 0): return false
	return true

static func _validate_attributes(records: Variant, errors: Array[Dictionary], key: String, file: String, source: String) -> void:
	if not records is Dictionary:
		_error(errors, "PROPERTY_TYPE", "terrain_attributes 必须是以种类 ID 为键的对象。", key, file, "properties.terrain_attributes", source)
		return
	for preset in records:
		var prefix := "properties.terrain_attributes." + str(preset) + "."
		if not TerrainPresets.KINDS.has(preset):
			_error(errors, "UNKNOWN_PRESET", "未知地形种类：" + str(preset), key, file, prefix.trim_suffix("."), source)
			continue
		var attributes: Variant = records[preset]
		if not attributes is Dictionary:
			_error(errors, "PROPERTY_TYPE", "地形种类属性必须是对象。", key, file, prefix.trim_suffix("."), source)
			continue
		_keys(attributes, ATTRIBUTE_KEYS, [], errors, key, file, prefix, source)
		for field in ["visible", "can_be_destroyed"]: _bool(attributes, field, errors, key, file, prefix, source)
		for field in ["opacity", "priority"]:
			if attributes.has(field) and (not _number(attributes[field]) or attributes[field] < 0 or (field == "opacity" and attributes[field] > 1)):
				_error(errors, "PROPERTY_RANGE", field + " 的数值范围无效。", key, file, prefix + field, source)
		for field in ["collision_layer", "collision_mask", "destroy_timecost"]:
			var limit := 4294967295 if field != "destroy_timecost" else MAX_COORDINATE
			if attributes.has(field) and not _integer(attributes[field], 0, limit):
				_error(errors, "PROPERTY_RANGE", field + " 必须为非负整数，且不能超过 " + str(limit) + "。", key, file, prefix + field, source)
		if attributes.has("color"):
			var color: Variant = attributes.color
			var valid: bool = color is Array and color.size() == 3
			if valid:
				for channel in color:
					if not _number(channel) or channel < 0 or channel > 1: valid = false
			if not valid: _error(errors, "PROPERTY_RANGE", "color 必须为三个 0～1 的 RGB 分量。", key, file, prefix + "color", source)
		if attributes.has("destroy_event_trigger") and not attributes.destroy_event_trigger is String:
			_error(errors, "PROPERTY_TYPE", "destroy_event_trigger 必须为事件节点 ID 字符串。", key, file, prefix + "destroy_event_trigger", source)

static func _validate_document(doc: Dictionary, key: String, type_name: String, parent: String, file: String = "", source: String = "") -> Array[Dictionary]:
	var errors: Array[Dictionary] = []
	_keys(doc, ENVELOPE_KEYS, [], errors, key, file, "", source)
	if doc.get("format") != FORMAT: _error(errors, "FORMAT", "节点格式必须为 sim-node。", key, file, "format", source)
	if not _integer(doc.get("version"), VERSION, VERSION): _error(errors, "VERSION", "仅支持节点格式版本 1。", key, file, "version", source)
	for field in ["id", "type", "parent"]:
		var expected: String = key if field == "id" else type_name if field == "type" else parent
		if not doc.get(field) is String or doc[field] != expected:
			_error(errors, "IMMUTABLE_IDENTITY", "%s 必须保持为「%s」。请通过场景树管理节点结构。" % [field, expected], key, file, field, source)
	if not doc.get("properties") is Dictionary:
		_error(errors, "PROPERTY_TYPE", "properties 必须是属性对象。", key, file, "properties", source)
		return errors
	var properties: Dictionary = doc.properties
	var required: Array = []
	var optional: Array = []
	if _supports_visibility(key, parent): required.append("visible")
	match type_name:
		"Map": required.append("name")
		"Basemap":
			required.append_array(["image_path", "image_size", "image_offset"])
			optional.append_array(["measure_start", "measure_end", "real_length_m"])
		"Grid": required.append_array(["w", "h", "cell", "cell_m", "meters_per_pixel", "grid_visible"])
		"Layer": pass
		_:
			required.append("name")
			if type_name == "terrain": required.append_array(["terrain_preset", "terrain_cells", "terrain_attributes"])
	_keys(properties, required, optional, errors, key, file, "properties.", source)
	_bool(properties, "visible", errors, key, file, "properties.", source)
	if properties.has("name") and (not properties.name is String or properties.name.strip_edges().is_empty() or properties.name.length() > 256 or "\n" in properties.name or "\r" in properties.name):
		_error(errors, "PROPERTY_RANGE", "name 必须为 1～256 字符的单行非空名称。", key, file, "properties.name", source)
	if type_name == "Basemap":
		if properties.has("image_path") and (not properties.image_path is String or properties.image_path.strip_edges().is_empty() or not _safe_path(properties.image_path)):
			_error(errors, "PROPERTY_TYPE", "image_path 必须为非空文件路径。", key, file, "properties.image_path", source)
		for field in ["image_size", "image_offset", "measure_start", "measure_end"]:
			if properties.has(field) and not _vector_valid(properties[field], field == "image_size", field.begins_with("measure_")):
				_error(errors, "PROPERTY_TYPE", field + " 必须为两个有效数值的数组。", key, file, "properties." + field, source)
		var measurements := 0
		for field in optional:
			if properties.has(field): measurements += 1
		if measurements not in [0, 3]: _error(errors, "CALIBRATION", "measure_start、measure_end、real_length_m 必须同时提供或同时省略。", key, file, "properties.real_length_m", source)
		_positive(properties, "real_length_m", errors, key, file, "properties.", source)
	if type_name == "Grid":
		for field in ["w", "h"]:
			if properties.has(field) and not _integer(properties[field], 1, GridCalibration.MAX_CELLS):
				_error(errors, "PROPERTY_RANGE", field + " 必须为 1～10,000 的整数。", key, file, "properties." + field, source)
		for field in ["cell", "cell_m", "meters_per_pixel"]: _positive(properties, field, errors, key, file, "properties.", source)
		_bool(properties, "grid_visible", errors, key, file, "properties.", source)
		if _number(properties.get("w")) and _number(properties.get("h")) and float(properties.w) * float(properties.h) > GridCalibration.MAX_CELLS:
			_error(errors, "GRID_LIMIT", "网格总单元格数量不能超过 10,000。", key, file, "properties.w", source)
	if type_name == "terrain":
		if properties.has("terrain_preset") and (not properties.terrain_preset is String or (not properties.terrain_preset.is_empty() and not TerrainPresets.KINDS.has(properties.terrain_preset))):
			_error(errors, "UNKNOWN_PRESET", "terrain_preset 必须为空或已定义的地形种类 ID。", key, file, "properties.terrain_preset", source)
		if properties.has("terrain_attributes"):
			_validate_attributes(properties.terrain_attributes, errors, key, file, source)
			if properties.get("terrain_preset") is String and not properties.terrain_preset.is_empty() and properties.terrain_attributes is Dictionary and not properties.terrain_attributes.has(properties.terrain_preset):
				_error(errors, "MISSING_PRESET", "当前地形种类必须具有完整的属性副本。", key, file, "properties.terrain_attributes", source)
		if properties.has("terrain_cells"):
			var cells: Variant = properties.terrain_cells
			if not cells is Array:
				_error(errors, "PROPERTY_TYPE", "terrain_cells 必须为 [[x,y], …] 坐标数组。", key, file, "properties.terrain_cells", source)
			elif cells.size() > GridCalibration.MAX_CELLS:
				_error(errors, "CELL_LIMIT", "每个地形节点最多保存 10,000 个坐标。", key, file, "properties.terrain_cells", source)
			else:
				var used := {}
				for index in cells.size():
					var cell: Variant = cells[index]
					var field := "properties.terrain_cells[%d]" % index
					if not cell is Array or cell.size() != 2 or not _integer(cell[0], 0, MAX_COORDINATE) or not _integer(cell[1], 0, MAX_COORDINATE):
						_error(errors, "COORDINATE", "坐标必须为两个非负 32 位整数；缩小网格后保留的坐标允许超出网格。", key, file, field, source)
					else:
						var position := Vector2i(int(cell[0]), int(cell[1]))
						if used.has(position): _error(errors, "DUPLICATE_CELL", "同一地形节点不能重复保存坐标。", key, file, field, source)
						used[position] = true
		if properties.get("terrain_attributes") is Dictionary and properties.get("terrain_preset") is String and properties.terrain_attributes.get(properties.terrain_preset) is Dictionary:
			if properties.terrain_attributes[properties.terrain_preset].get("visible") != properties.get("visible"):
				_error(errors, "VISIBILITY_CONFLICT", "节点 visible 必须与当前地形种类的 visible 相同。", key, file, "properties.visible", source)
	return errors

static func _apply_document(m: Dictionary, doc: Dictionary) -> void:
	var key: String = doc.id
	var properties: Dictionary = doc.properties
	if properties.has("visible"): m.visibility[key] = properties.visible
	match key:
		"map": m.name = properties.name
		"image":
			for field in ["image_path", "image_size", "image_offset", "measure_start", "measure_end", "real_length_m"]:
				if not properties.has(field):
					m.erase(field)
					continue
				var value: Variant = properties[field]
				m[field] = Vector2(float(value[0]), float(value[1])) if value is Array else value
		"grid":
			for field in ["w", "h", "cell", "cell_m", "meters_per_pixel", "grid_visible"]:
				m[field] = int(properties[field]) if field in ["w", "h"] else properties[field]
		_:
			if key.begins_with("item:"):
				var item := _item(m, key)
				item.name = properties.name
				if item.type == "terrain":
					item.terrain_preset = properties.terrain_preset
					item.terrain_cells = {}
					for cell in properties.terrain_cells: item.terrain_cells[Vector2i(int(cell[0]), int(cell[1]))] = true
					item.terrain_attributes = properties.terrain_attributes.duplicate(true)
					for preset in item.terrain_attributes:
						var attributes: Dictionary = item.terrain_attributes[preset]
						attributes.color = Color(float(attributes.color[0]), float(attributes.color[1]), float(attributes.color[2]), 1)
						attributes.collision_layer = int(attributes.collision_layer)
						attributes.collision_mask = int(attributes.collision_mask)
						attributes.destroy_timecost = int(attributes.destroy_timecost)
					item.terrain_revision = int(item.get("terrain_revision", 0)) + 1

static func _validate_relations(m: Dictionary) -> Array[Dictionary]:
	var errors: Array[Dictionary] = []
	var names := {}
	for item in m.get("scene_items", []):
		var key := "item:" + str(item.id)
		if names.has(item.name):
			var other: String = names[item.name]
			errors.append(_diagnostic("DUPLICATE_NAME", "节点名称重复：" + str(item.name), key, "", "properties.name"))
			errors.append(_diagnostic("DUPLICATE_NAME", "节点名称重复：" + str(item.name), other, "", "properties.name"))
		else: names[item.name] = key
		if item.type != "terrain": continue
		for preset in item.terrain_attributes:
			var reference: String = item.terrain_attributes[preset].destroy_event_trigger
			if reference.is_empty(): continue
			var target := _item(m, "item:" + reference)
			if target.get("layer") != "trigger" or target.get("type") != "eventTrigger":
				errors.append(_diagnostic("EVENT_REFERENCE", "摧毁事件引用必须指向当前场景中的 eventTrigger 节点：" + reference, key, "", "properties.terrain_attributes." + str(preset) + ".destroy_event_trigger"))
	var terrain_items: Array[Dictionary] = []
	for item in m.get("scene_items", []):
		if item.type == "terrain" and not item.terrain_preset.is_empty(): terrain_items.append(item)
	for first in terrain_items.size():
		var a: Dictionary = terrain_items[first]
		var layer_a: int = a.terrain_attributes[a.terrain_preset].collision_layer
		for second in range(first + 1, terrain_items.size()):
			var b: Dictionary = terrain_items[second]
			var shared: int = layer_a & int(b.terrain_attributes[b.terrain_preset].collision_layer)
			if shared == 0: continue
			for cell in a.terrain_cells:
				if not b.terrain_cells.has(cell): continue
				var message := "地形「%s」与「%s」在坐标 [%d,%d] 的 Layer 位重叠（%d）。" % [a.name, b.name, cell.x, cell.y, shared]
				errors.append(_diagnostic("TERRAIN_OVERLAP", message, "item:" + str(a.id), "", "properties.terrain_cells"))
				errors.append(_diagnostic("TERRAIN_OVERLAP", message, "item:" + str(b.id), "", "properties.terrain_cells"))
				break
	if not _same_ratio(float(m.cell), float(m.cell_m) / float(m.meters_per_pixel)):
		errors.append(_diagnostic("CALIBRATION", "cell 必须等于 cell_m / meters_per_pixel。", "grid", "", "properties.cell"))
	if m.has("measure_start"):
		var distance: float = m.measure_start.distance_to(m.measure_end)
		if distance <= 0 or not is_finite(distance):
			errors.append(_diagnostic("CALIBRATION", "测量线两个端点不能重合。", "image", "", "properties.measure_end"))
		elif not _same_ratio(float(m.meters_per_pixel), float(m.real_length_m) / distance):
			errors.append(_diagnostic("CALIBRATION", "meters_per_pixel 必须与测量线实际长度 / 像素长度一致。", "grid", "", "properties.meters_per_pixel"))
		for field in ["measure_start", "measure_end"]:
			var point: Vector2 = m[field]
			if point.x > m.image_size.x or point.y > m.image_size.y:
				errors.append(_diagnostic("CALIBRATION", "测量端点必须在原图尺寸范围内。", "image", "", "properties." + field))
	return errors

static func validate_map(m: Dictionary) -> Array[Dictionary]:
	var errors: Array[Dictionary] = []
	for field in m:
		if field not in RUNTIME_SCENE_KEYS:
			errors.append(_diagnostic("UNREGISTERED_PROPERTY", "场景属性尚未接入节点文本格式：" + str(field), "map", "", str(field)))
	if not _uuid(str(m.get("scene_uid", ""))): errors.append(_diagnostic("SCENE_IDENTITY", "场景缺少有效的稳定 UUID。", "map", "", "scene_uid"))
	if not m.get("scene_items", []) is Array:
		errors.append(_diagnostic("PROPERTY_TYPE", "scene_items 必须为节点数组。", "map", "", "scene_items"))
		return errors
	if m.has("visibility") and not m.visibility is Dictionary:
		errors.append(_diagnostic("PROPERTY_TYPE", "visibility 必须为节点显隐对象。", "map", "", "visibility"))
	var used := {}
	for item in m.get("scene_items", []):
		if not item is Dictionary:
			errors.append(_diagnostic("PROPERTY_TYPE", "scene_items 包含无效节点。", "map", "", "scene_items"))
			continue
		var key := "item:" + str(item.get("id", ""))
		for field in item:
			if field not in RUNTIME_ITEM_KEYS and not (item.get("type") == "terrain" and field in RUNTIME_TERRAIN_KEYS):
				errors.append(_diagnostic("UNREGISTERED_PROPERTY", "节点属性尚未接入节点文本格式：" + str(field), key, "", str(field)))
		if not _identifier(item.get("id")): errors.append(_diagnostic("NODE_IDENTITY", "节点 ID 必须为 1～128 字符的字母、数字、点、下划线或短横线。", key, "", "id"))
		if used.has(key): errors.append(_diagnostic("DUPLICATE_ID", "节点 ID 重复：" + key, key, "", "id"))
		used[key] = true
		if item.get("layer") not in MapLayers.ITEM_LAYERS or item.get("type") not in MapLayers.NODE_TYPES.get(item.get("layer"), []):
			errors.append(_diagnostic("NODE_TYPE", "节点类型与父分类不对应。", key, "", "type"))
	if not errors.is_empty(): return _with_uid(errors, str(m.get("scene_uid", "")))
	var canonical: Dictionary = m.duplicate(true)
	canonical.visibility = {}
	for key in node_keys(m):
		var doc := encode_node(m, key)
		var node_errors := _validate_document(doc, key, _type(m, key), _parent(m, key))
		errors.append_array(node_errors)
		if node_errors.is_empty(): _apply_document(canonical, doc)
	if errors.is_empty(): errors.append_array(_validate_relations(canonical))
	return _with_uid(errors, str(m.get("scene_uid", "")))

static func _with_uid(errors: Array[Dictionary], uid: String) -> Array[Dictionary]:
	for error in errors: error.scene_uid = uid
	return errors

## Lexical JSON checking is shared with project manifests and node storage.
static func json_syntax_error(source: String) -> Dictionary:
	return _strict_json(source)

static func parse_document(source: String, key: String = "map", file_path: String = "", scene_uid: String = "") -> Dictionary:
	var syntax := _strict_json(source)
	if not syntax.is_empty():
		return {"ok": false, "document": {}, "diagnostics": [_diagnostic("JSON_SYNTAX", syntax.message, key, file_path, "", syntax.line, scene_uid)]}
	var json := JSON.new()
	if json.parse(source) != OK:
		return {"ok": false, "document": {}, "diagnostics": [_diagnostic("JSON_SYNTAX", json.get_error_message(), key, file_path, "", json.get_error_line(), scene_uid)]}
	if not json.data is Dictionary:
		return {"ok": false, "document": {}, "diagnostics": [_diagnostic("DOCUMENT_TYPE", "节点文本根必须是 JSON 对象。", key, file_path, "", 1, scene_uid)]}
	return {"ok": true, "document": json.data, "diagnostics": []}

static func compile_node(source: String, m: Dictionary, raw_key: String, file_path: String = "") -> Dictionary:
	var key := normalize_key(raw_key)
	return compile_scene({key: source}, m, {key: file_path})

## Apply all drafts before checking cross-node constraints. A coupled calibration
## or reference edit can therefore be committed as one indivisible candidate.
static func compile_scene(sources: Dictionary, m: Dictionary, file_paths: Dictionary = {}, project_root: String = "") -> Dictionary:
	var uid := str(m.get("scene_uid", ""))
	var errors: Array[Dictionary] = []
	var documents := {}
	var normalized_sources := {}
	for raw_key in sources:
		var key := normalize_key(str(raw_key))
		var file := str(file_paths.get(raw_key, file_paths.get(key, "")))
		if key not in node_keys(m):
			errors.append(_diagnostic("NODE_NOT_FOUND", "场景中不存在此节点。", key, file, "id", 1, uid))
			continue
		if normalized_sources.has(key):
			errors.append(_diagnostic("DUPLICATE_ID", "同一节点收到重复文本草稿。", key, file, "id", 1, uid))
			continue
		if not sources[raw_key] is String:
			errors.append(_diagnostic("DOCUMENT_TYPE", "节点草稿必须为文本字符串。", key, file, "", 1, uid))
			continue
		var source: String = sources[raw_key]
		normalized_sources[key] = source
		var parsed := parse_document(source, key, file, uid)
		if not parsed.ok:
			errors.append_array(parsed.diagnostics)
			continue
		var node_errors := _validate_document(parsed.document, key, _type(m, key), _parent(m, key), file, source)
		errors.append_array(node_errors)
		if node_errors.is_empty(): documents[key] = parsed.document
	if not errors.is_empty(): return {"ok": false, "map": {}, "diagnostics": _with_uid(errors, uid)}
	var candidate := m.duplicate(true)
	if not candidate.get("visibility") is Dictionary: candidate.visibility = {}
	for key in documents: _apply_document(candidate, documents[key])
	if not project_root.is_empty() and not str(candidate.get("image_path", "")).is_absolute_path() and not str(candidate.get("image_path", "")).begins_with("res://") and not str(candidate.get("image_path", "")).begins_with("user://"):
		var resolved := project_root.path_join(candidate.image_path).simplify_path()
		if not resolved.begins_with(project_root.simplify_path().trim_suffix("/") + "/"):
			errors.append(_diagnostic("ASSET_PATH", "底图相对路径不能逃出项目目录。", "image", str(file_paths.get("image", "")), "properties.image_path", _field_line(str(normalized_sources.get("image", "")), "image_path"), uid))
		else: candidate.image_path = resolved
	if errors.is_empty(): errors = validate_map(candidate)
	for error in errors:
		if file_paths.has(error.node_id):
			error.file = str(file_paths[error.node_id])
			error.path = error.file
		if normalized_sources.has(error.node_id): error.line = _field_line(normalized_sources[error.node_id], error.field)
	return {"ok": errors.is_empty(), "map": candidate if errors.is_empty() else {}, "diagnostics": _with_uid(errors, uid)}

static func decode_scene(documents: Array[Dictionary], scene_uid: String, project_root: String = "") -> Dictionary:
	var errors: Array[Dictionary] = []
	var candidate := {"scene_uid": scene_uid, "visibility": {}, "scene_items": []}
	var records := {}
	if not _uuid(scene_uid): errors.append(_diagnostic("SCENE_IDENTITY", "场景 UUID 无效。", "map", "", "scene_uid", 1, scene_uid))
	for original in documents:
		var doc := original.duplicate(true)
		var file := str(doc.get("_file", ""))
		var source := str(doc.get("_text", ""))
		doc.erase("_file")
		doc.erase("_text")
		var key := str(doc.get("id", ""))
		if not source.is_empty():
			var parsed := parse_document(source, key, file, scene_uid)
			if not parsed.ok:
				errors.append_array(parsed.diagnostics)
				continue
			doc = parsed.document
			key = str(doc.get("id", ""))
		if not doc.get("id") is String or (key not in FIXED_KEYS and (not key.begins_with("item:") or not _identifier(key.trim_prefix("item:")))):
			errors.append(_diagnostic("NODE_IDENTITY", "节点 id 不符合场景键规范。", key, file, "id", _field_line(source, "id")))
			continue
		if records.has(key):
			errors.append(_diagnostic("DUPLICATE_ID", "场景内存在重复节点文件：" + key, key, file, "id", _field_line(source, "id")))
			continue
		var parent := str(MapLayers.PARENTS.get(key, ""))
		var type_name := _type(candidate, key)
		if key.begins_with("item:"):
			parent = str(doc.get("parent", ""))
			type_name = str(doc.get("type", ""))
			if parent not in MapLayers.ITEM_LAYERS or type_name not in MapLayers.NODE_TYPES.get(parent, []):
				errors.append(_diagnostic("NODE_TYPE", "节点 type 与 parent 分类不对应。", key, file, "type", _field_line(source, "type")))
				continue
			candidate.scene_items.append({"id": key.trim_prefix("item:"), "name": "", "layer": parent, "type": type_name})
		records[key] = {"doc": doc, "file": file, "source": source}
		errors.append_array(_validate_document(doc, key, type_name, parent, file, source))
	for key in FIXED_KEYS:
		if not records.has(key): errors.append(_diagnostic("MISSING_NODE", "场景缺少必需节点文件：" + key, key, "", "id"))
	if not errors.is_empty(): return {"ok": false, "map": {}, "diagnostics": _with_uid(errors, scene_uid)}
	for key in records: _apply_document(candidate, records[key].doc)
	if not project_root.is_empty() and not str(candidate.image_path).is_absolute_path() and not str(candidate.image_path).begins_with("res://") and not str(candidate.image_path).begins_with("user://"):
		var resolved := project_root.path_join(candidate.image_path).simplify_path()
		var contained := resolved.begins_with(project_root.simplify_path().trim_suffix("/") + "/")
		if not contained:
			var record: Dictionary = records.image
			return {"ok": false, "map": {}, "diagnostics": [_diagnostic("ASSET_PATH", "底图相对路径不能逃出项目目录。", "image", record.file, "properties.image_path", _field_line(record.source, "image_path"), scene_uid)]}
	if not project_root.is_empty() and not str(candidate.image_path).is_absolute_path() and not str(candidate.image_path).begins_with("res://") and not str(candidate.image_path).begins_with("user://"):
		candidate.image_path = project_root.path_join(candidate.image_path).simplify_path()
	errors = _validate_relations(candidate)
	for error in errors:
		var record: Dictionary = records.get(error.node_id, {})
		error.file = record.get("file", "")
		error.path = error.file
		error.line = _field_line(record.get("source", ""), error.field)
	return {"ok": errors.is_empty(), "map": candidate if errors.is_empty() else {}, "diagnostics": _with_uid(errors, scene_uid)}

## Godot's JSON parser deliberately accepts trailing commas. This small lexical
## pass enforces portable JSON, duplicate-key rejection and a bounded nesting depth.
static func _strict_json(source: String) -> Dictionary:
	var state := {"source": source, "index": 0, "line": 1, "error": {}}
	_scan_value(state, 0)
	_scan_space(state)
	if state.error.is_empty() and state.index != source.length(): _scan_error(state, "JSON 值后存在多余内容。")
	return state.error

static func _scan_error(state: Dictionary, message: String) -> void:
	if state.error.is_empty(): state.error = {"message": message, "line": state.line}

static func _scan_space(state: Dictionary) -> void:
	var source: String = state.source
	while state.index < source.length() and source[state.index] in " \t\r\n":
		if source[state.index] == "\n": state.line += 1
		state.index += 1

static func _scan_string(state: Dictionary) -> String:
	var source: String = state.source
	var start: int = state.index
	state.index += 1
	while state.index < source.length():
		var character := source[state.index]
		state.index += 1
		if character == "\"":
			return str(JSON.parse_string(source.substr(start, state.index - start)))
		if character.unicode_at(0) < 32:
			_scan_error(state, "字符串中不能直接包含换行或控制字符。")
			return ""
		if character != "\\": continue
		if state.index >= source.length(): break
		var escaped := source[state.index]
		state.index += 1
		if escaped == "u":
			for offset in 4:
				if state.index >= source.length() or source[state.index] not in "0123456789abcdefABCDEF":
					_scan_error(state, "Unicode 转义必须有四个十六进制数字。")
					return ""
				state.index += 1
		elif escaped not in "\"\\/bfnrt":
			_scan_error(state, "字符串包含无效转义。")
			return ""
	_scan_error(state, "字符串缺少结束引号。")
	return ""

static func _scan_value(state: Dictionary, depth: int) -> void:
	if not state.error.is_empty(): return
	if depth > MAX_DEPTH:
		_scan_error(state, "JSON 嵌套不能超过 64 层。")
		return
	_scan_space(state)
	var source: String = state.source
	if state.index >= source.length():
		_scan_error(state, "缺少 JSON 值。")
		return
	var character := source[state.index]
	if character == "\"":
		_scan_string(state)
		return
	if character in "{[":
		var object := character == "{"
		var close := "}" if object else "]"
		var names := {}
		state.index += 1
		_scan_space(state)
		if state.index < source.length() and source[state.index] == close:
			state.index += 1
			return
		while state.error.is_empty():
			_scan_space(state)
			if object:
				if state.index >= source.length() or source[state.index] != "\"":
					_scan_error(state, "对象键必须是双引号字符串；不允许尾随逗号。")
					return
				var name := _scan_string(state)
				if not state.error.is_empty(): return
				if names.has(name):
					_scan_error(state, "对象包含重复键：" + name)
					return
				names[name] = true
				_scan_space(state)
				if state.index >= source.length() or source[state.index] != ":":
					_scan_error(state, "对象键后缺少冒号。")
					return
				state.index += 1
			_scan_value(state, depth + 1)
			if not state.error.is_empty(): return
			_scan_space(state)
			if state.index < source.length() and source[state.index] == close:
				state.index += 1
				return
			if state.index >= source.length() or source[state.index] != ",":
				_scan_error(state, "JSON 集合缺少逗号或结束符。")
				return
			state.index += 1
		return
	if character in "-0123456789":
		_scan_number(state)
		return
	for literal in ["true", "false", "null"]:
		if source.substr(state.index, literal.length()) == literal:
			state.index += literal.length()
			return
	_scan_error(state, "无法识别的 JSON 值。")

static func _scan_number(state: Dictionary) -> void:
	var source: String = state.source
	if source[state.index] == "-": state.index += 1
	if state.index >= source.length() or source[state.index] not in "0123456789":
		_scan_error(state, "数值缺少数字。")
		return
	if source[state.index] == "0": state.index += 1
	else:
		while state.index < source.length() and source[state.index] in "0123456789": state.index += 1
	if state.index < source.length() and source[state.index] == ".":
		state.index += 1
		var start: int = state.index
		while state.index < source.length() and source[state.index] in "0123456789": state.index += 1
		if start == state.index:
			_scan_error(state, "小数点后必须有数字。")
			return
	if state.index < source.length() and source[state.index] in "eE":
		state.index += 1
		if state.index < source.length() and source[state.index] in "+-": state.index += 1
		var start: int = state.index
		while state.index < source.length() and source[state.index] in "0123456789": state.index += 1
		if start == state.index: _scan_error(state, "指数后必须有数字。")
