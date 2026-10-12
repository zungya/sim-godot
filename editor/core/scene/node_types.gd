class_name NodeTypes extends RefCounted

const FIXED_NODES := [
	{"id": "map", "type": &"Map", "parent": ""},
	{"id": "image", "type": &"Basemap", "parent": "map"},
	{"id": "grid", "type": &"Grid", "parent": "map"},
	{"id": "entity", "type": &"Layer", "parent": "map"},
	{"id": "staticEntity", "type": &"Layer", "parent": "entity"},
	{"id": "dynamicEntity", "type": &"Layer", "parent": "entity"},
	{"id": "semantic", "type": &"Layer", "parent": "map"},
	{"id": "trigger", "type": &"LogicLayer", "parent": "map"},
	{"id": "signal", "type": &"LogicLayer", "parent": "map"}]
const ITEM_TYPES := {
	&"terrain": "staticEntity", &"entrance": "staticEntity", &"object": "staticEntity",
	&"character": "dynamicEntity", &"camera": "dynamicEntity", &"laser": "dynamicEntity",
	&"area": "semantic", &"jump": "semantic", &"timer": "trigger", &"detection": "trigger",
	&"eventTrigger": "trigger", &"noticeCli": "signal"}
static var _id_pattern := RegEx.create_from_string("^[A-Za-z0-9_.-]{1,128}$")
static var _registry := _build()

static func props(type: StringName) -> Array[PropertySpec]:
	return _registry[type]

static func spec(type: StringName, path: String) -> PropertySpec:
	var parts := path.split("/")
	for property in props(type):
		if property.name != parts[0]: continue
		if parts.size() == 1: return property
		if property.kind != &"struct_map" or parts.size() != 3 or not parts[1] in property.options: return null
		for field in property.fields:
			if field.name == parts[2]: return field
	return null

static func has_prop(type: StringName, name: String) -> bool:
	for property in props(type):
		if property.name == name: return true
	return false

static func item_types_for(parent_id: String) -> PackedStringArray:
	var result := PackedStringArray()
	for type in ITEM_TYPES:
		if ITEM_TYPES[type] == parent_id: result.append(type)
	return result

static func is_item_type(type: StringName) -> bool:
	return ITEM_TYPES.has(type)

static func is_registered_type(type: StringName) -> bool:
	return _registry.has(type)

static func is_reserved_id(id: String) -> bool:
	for fixed in FIXED_NODES:
		if fixed.id.to_lower() == id.to_lower(): return true
	return false

static func is_valid_id(id: String) -> bool:
	return id not in [".", ".."] and _id_pattern.search(id) != null

static func new_node(type: StringName, id: String, parent: String) -> SceneNode:
	var node := SceneNode.new()
	node.id = id
	node.type = type
	node.parent = parent
	var defaults := {}
	for property in props(type): defaults[property.name] = property.default
	node.props = defaults.duplicate(true)
	if has_prop(type, "name"): node.props.name = String(type)
	return node

static func _number(name: String, kind: StringName, value: Variant, lower: float, upper := 1e15, exclusive := false) -> PropertySpec:
	var property := PropertySpec.new(name, kind, value)
	property.min_value = lower
	property.max_value = upper
	property.exclusive_min = exclusive
	return property

static func _visible() -> PropertySpec:
	var property := PropertySpec.new("visible", &"bool", true)
	property.group = "Visibility"
	return property

static func _build() -> Dictionary:
	var registry := {}
	var map: Array[PropertySpec] = [PropertySpec.new("name", &"string", "Map"), _visible()]
	registry[&"Map"] = map
	var path := PropertySpec.new("path", &"asset_path", "assets/" + "0".repeat(64) + ".png")
	path.editor = &"readonly"
	var size := PropertySpec.new("size", &"size", Vector2i.ONE)
	size.editor = &"readonly"
	var basemap: Array[PropertySpec] = [_visible(), path, size, PropertySpec.new("offset", &"vec2", Vector2.ZERO),
		_number("measure_start", &"vec2", Vector2.ZERO, 0), _number("measure_end", &"vec2", Vector2.ONE, 0),
		_number("real_length_m", &"float", 1.0, 0, 1e15, true)]
	registry[&"Basemap"] = basemap
	var grid: Array[PropertySpec] = [_visible(), _number("columns", &"int", 1, 1, 10000),
		_number("rows", &"int", 1, 1, 10000), _number("cell_m", &"float", 1.0, 0, 1e15, true)]
	registry[&"Grid"] = grid
	var layer: Array[PropertySpec] = [_visible()]
	registry[&"Layer"] = layer
	var logic: Array[PropertySpec] = []
	registry[&"LogicLayer"] = logic
	for type in ITEM_TYPES:
		var properties: Array[PropertySpec] = [PropertySpec.new("name", &"string", String(type))]
		if not ITEM_TYPES[type] in ["trigger", "signal"]: properties.append(_visible())
		if type == &"terrain":
			var kind := PropertySpec.new("kind", &"enum", "")
			kind.options = PackedStringArray(["", "ground_preset", "floor_preset", "wall_preset"])
			var cells: Dictionary[Vector2i, bool] = {}
			var attributes: Dictionary[String, Dictionary] = {}
			var copies := PropertySpec.new("kind_attributes", &"struct_map", attributes)
			copies.options = PackedStringArray(["ground_preset", "floor_preset", "wall_preset"])
			copies.active_key = "kind"
			copies.fields = _kind_fields()
			properties.append_array([kind, PropertySpec.new("cells", &"cells", cells), copies])
		registry[type] = properties
	return registry

static func _kind_fields() -> Array[PropertySpec]:
	var opacity := _number("opacity", &"float", 1.0, 0, 1)
	opacity.editor = &"percent"
	opacity.label = "不透明度"
	var trigger := PropertySpec.new("destroy_event_trigger", &"node_ref", "")
	trigger.targets = PackedStringArray(["eventTrigger"])
	var fields: Array[PropertySpec] = [opacity, PropertySpec.new("color", &"color", Color.WHITE),
		PropertySpec.new("collision_layer", &"bitmask32", 1), PropertySpec.new("collision_mask", &"bitmask32", 0),
		_number("priority", &"float", 1.0, 0), PropertySpec.new("can_be_destroyed", &"bool", false),
		_number("destroy_timecost", &"int", 5, 0, 2147483647), trigger]
	for index in fields.size():
		fields[index].group = "Visibility" if index < 2 else ("Collision" if index < 5 else "destory")
	return fields
