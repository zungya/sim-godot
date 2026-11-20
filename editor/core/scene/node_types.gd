class_name NodeTypes extends RefCounted

const FIXED_NODES := [
	{"id": "map", "type": &"Map", "parent": ""},
	{"id": "image", "type": &"Basemap", "parent": "map"},
	{"id": "grid", "type": &"Grid", "parent": "map"},
	{"id": "entity", "type": &"Layer", "parent": "map"},
	{"id": "staticEntity", "type": &"Layer", "parent": "entity"},
	{"id": "dynamicEntity", "type": &"Layer", "parent": "entity"},
	{"id": "semantic", "type": &"Layer", "parent": "map"},
	{"id": "rule", "type": &"LogicLayer", "parent": "map"},
	{"id": "signal", "type": &"LogicLayer", "parent": "map"},
	{"id": "behavior", "type": &"LogicLayer", "parent": "map"}]
static var ITEM_TYPES := {
	&"behaviorTree": {"parent": "behavior", "properties": _behavior_props()},
	&"terrain": {"parent": "staticEntity", "properties": _terrain_props()},
	&"object": {"parent": "staticEntity", "properties": _object_props()},
	&"character": {"parent": "dynamicEntity", "properties": _character_props(), "max_count": 10},
	&"camera": {"parent": "dynamicEntity", "properties": _camera_props()},
	&"area": {"parent": "semantic", "properties": _area_props()},
	&"jump": {"parent": "semantic", "properties": _jump_props()},
	&"detection": {"parent": "semantic", "properties": _detection_props()},
	&"rule": {"label": "规则", "parent": "rule", "properties": _rule_props()},
	&"signalFormatOut": {"label": "对外信号", "parent": "signal", "properties": _signal_props(), "signal_payload": _signal_payload()}}
static var _id_pattern := RegEx.create_from_string("^[A-Za-z0-9_.-]{1,128}$")
static var _registry := _build()

static func props(type: StringName) -> Array[PropertySpec]:
	return _registry[type]

static func types() -> PackedStringArray:
	return PackedStringArray(_registry.keys())

static func spec(type: StringName, name: String) -> PropertySpec:
	for property in props(type):
		if property.name == name: return property
	return null

static func has_prop(type: StringName, name: String) -> bool:
	return spec(type, name) != null

static func max_count(type: StringName) -> int:
	return ITEM_TYPES[type].get("max_count", 0) if ITEM_TYPES.has(type) else 0

static func signal_types() -> PackedStringArray:
	var result := PackedStringArray()
	for type in ITEM_TYPES:
		if ITEM_TYPES[type].has("signal_payload"): result.append(type)
	return result

static func signal_payload(type: StringName) -> Array[PropertySpec]:
	return ITEM_TYPES[type].signal_payload

static func signal_declaration(type: StringName, property: String) -> PropertySpec:
	if type not in signal_types(): return null
	for field in signal_payload(type):
		if not field.keys_from.is_empty() and field.keys_from == property: return field
	return null

static func item_types_for(parent_id: String) -> PackedStringArray:
	var result := PackedStringArray()
	for type in ITEM_TYPES:
		if ITEM_TYPES[type].parent == parent_id: result.append(type)
	return result

static func item_label(type: StringName) -> String:
	return ITEM_TYPES[type].get("label", String(type))

static func item_parent(type: StringName) -> String:
	return ITEM_TYPES[type].parent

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
	return node

static func _number(name: String, kind: StringName, value: Variant, lower: float, upper := 1e15, exclusive := false) -> PropertySpec:
	var property := PropertySpec.new(name, kind, value)
	property.min_value = lower
	property.max_value = upper
	property.exclusive_min = exclusive
	return property

static func _visible() -> PropertySpec:
	var property := PropertySpec.new("visible", &"bool", true)
	property.label = "Visible"
	property.group = "Visibility"
	property.sim = false
	return property

static func _named(type: StringName, visible := true) -> Array[PropertySpec]:
	var properties: Array[PropertySpec] = [PropertySpec.new("name", &"string", String(type))]
	properties[0].label = "名称"
	if visible: properties.append(_visible())
	return properties

static func _build() -> Dictionary:
	var registry := {}
	registry[&"Map"] = _named(&"Map")
	registry[&"Map"].append_array(InteractionRules.map_properties())
	var path := PropertySpec.new("path", &"asset_path", "assets/" + "0".repeat(64) + ".png")
	path.editor = &"readonly"
	var size := PropertySpec.new("size", &"size", Vector2i.ONE)
	size.editor = &"readonly"
	var basemap: Array[PropertySpec] = [_visible(), path, size, PropertySpec.new("offset", &"vec2", Vector2.ZERO),
		_number("measure_start", &"vec2", Vector2.ZERO, 0), _number("measure_end", &"vec2", Vector2.ONE, 0),
		_number("real_length_m", &"float", 1.0, 0, 1e15, true)]
	for property in basemap: property.sim = false
	registry[&"Basemap"] = basemap
	var grid: Array[PropertySpec] = [_visible(), _number("columns", &"int", 1, 1, 10000),
		_number("rows", &"int", 1, 1, 10000), _number("cell_m", &"float", 1.0, 0, 1e15, true)]
	registry[&"Grid"] = grid
	var layer: Array[PropertySpec] = [_visible()]
	registry[&"Layer"] = layer
	var logic: Array[PropertySpec] = []
	registry[&"LogicLayer"] = logic
	for type in ITEM_TYPES:
		registry[type] = ITEM_TYPES[type].properties
	return registry

static func _terrain_props() -> Array[PropertySpec]:
	var properties := _named(&"terrain")
	var kind := PropertySpec.new("kind", &"enum", "")
	kind.label = "地形种类"
	kind.options = PackedStringArray(["", "ground_preset", "floor_preset", "wall_preset", "entrance_preset"])
	kind.option_labels[""] = "未加载地形"
	var cells: Dictionary[Vector2i, bool] = {}
	var coordinates := PropertySpec.new("cells", &"cells", cells)
	coordinates.label = "选中单元格"
	properties.append_array([kind, coordinates])
	var attributes := _entity_attributes()
	for attribute in attributes: attribute.requires = "kind"
	properties.append_array(attributes)
	return properties

static func _integer(name: String, value: int, lower: int, upper: int, label: String, suffix := "", group := "") -> PropertySpec:
	var spec := _number(name, &"int", value, lower, upper)
	spec.editor = &"integer"
	spec.label = label
	spec.suffix = suffix
	spec.group = group
	return spec

static func _faction(value: String) -> PropertySpec:
	var spec := PropertySpec.new("faction", &"enum", value)
	spec.options = PackedStringArray(["red", "blue"])
	spec.option_labels = {"red": "红方", "blue": "蓝方"}
	spec.label = "阵营"
	return spec

static func _entity_attributes(independent := true) -> Array[PropertySpec]:
	var opacity := _number("opacity", &"float", 1.0, 0, 1)
	opacity.editor = &"percent"
	opacity.label = "不透明度"
	opacity.suffix = "%"
	opacity.sim = false
	var color := PropertySpec.new("color", &"color", Color.WHITE)
	color.label = "颜色"
	color.sim = false
	var attributes: Array[PropertySpec] = [opacity, color,
		PropertySpec.new("collision_layer", &"bitmask32", 1), PropertySpec.new("collision_mask", &"bitmask32", 0),
		PropertySpec.new("independent_occupy", &"bool", true), PropertySpec.new("can_be_destroyed", &"bool", false),
		_integer("destroy_quota_cost", 5, 1, 100, "QuotaCost", "quota")]
	attributes[2].label = "Layer"
	attributes[3].label = "Mask"
	attributes[4].label = "IndependentOccupy"
	attributes[5].label = "canBeDestoryed"
	for index in attributes.size():
		attributes[index].group = "Visibility" if index < 2 else ("Collision" if index < 5 else "destory")
	if not independent: attributes.remove_at(4)
	return attributes

static func _jump_props() -> Array[PropertySpec]:
	var properties := _named(&"jump")
	var start := PropertySpec.new("start", &"cell", Vector2i.ZERO)
	start.label = "起点 S"
	var end := PropertySpec.new("end", &"cell", Vector2i.ZERO)
	end.label = "终点 E"
	var cost := _integer("quota_cost", 1, 1, 100, "QuotaCost", "quota")
	properties.append_array([start, end, cost])
	return properties

static func _selection_props(type: StringName, tint: Color) -> Array[PropertySpec]:
	var properties := _named(type)
	var cells := PropertySpec.new("cells", &"cells", {})
	cells.label = "选中单元格"
	var opacity := _number("opacity", &"float", 0.5, 0, 1)
	opacity.editor = &"percent"
	opacity.label = "不透明度"
	opacity.suffix = "%"
	opacity.sim = false
	opacity.group = "Visibility"
	var color := PropertySpec.new("color", &"color", tint)
	color.label = "颜色"
	color.sim = false
	color.group = "Visibility"
	var mask := PropertySpec.new("collision_mask", &"bitmask32", 0)
	mask.label = "Mask"
	mask.group = "Collision"
	properties.append_array([cells, opacity, color, mask])
	return properties

static func _detection_props() -> Array[PropertySpec]:
	var properties := _selection_props(&"detection", Color(1.0, 0.55, 0.2))
	properties.insert(3, _faction("blue"))
	return properties

static func _area_props() -> Array[PropertySpec]:
	return _selection_props(&"area", Color(0.35, 0.8, 0.45))

static func _camera_props() -> Array[PropertySpec]:
	var properties := _named(&"camera")
	var position := PropertySpec.new("position", &"cell", Vector2i.ZERO)
	position.label = "位置"
	properties.append_array([position, _faction("blue")])
	# Shared visibility, collision and destruction definitions retain their labels and limits.
	for spec in _entity_attributes():
		if spec.name == "color": spec.default = Color(0.3, 0.75, 1.0)
		elif spec.name == "collision_layer": spec.default = 4
		properties.append(spec)
	var frames := PropertySpec.new("detection_action", &"cell_frames", [{"ticks": 1, "cells": {}}])
	frames.label = "动画帧"
	frames.group = "detectionAction"
	properties.append(frames)
	return properties

static func _rule_props() -> Array[PropertySpec]:
	var properties := _named(&"rule", false)
	properties.append(_integer("max_runs", 0, 0, 2147483647, "最多执行次数"))
	for category in ["when", "conditions", "actions"]:
		var rows := PropertySpec.new(category, &"logic_rows", [])
		rows.category = category
		rows.label = {"when": "当", "conditions": "如果", "actions": "执行"}[category]
		properties.append(rows)
	return properties

static func _signal_props() -> Array[PropertySpec]:
	var properties := _named(&"signalFormatOut", false)
	var fields := PropertySpec.new("fields", &"key_values", [])
	fields.label = "字段"
	properties.append(fields)
	return properties

static func _signal_payload() -> Array[PropertySpec]:
	var fields := PropertySpec.new("fields", &"key_values", [])
	fields.label = "字段值"
	fields.keys_from = "fields"
	return [fields]

static func _object_props() -> Array[PropertySpec]:
	var properties := _named(&"object", false)
	var position := PropertySpec.new("position", &"cell", Vector2i.ZERO)
	position.label = "位置"
	properties.append_array([position, _visible()])
	for spec in _entity_attributes(false):
		if spec.name == "color": spec.default = Color(0.95, 0.75, 0.25)
		elif spec.name == "collision_layer": spec.default = 2
		properties.append(spec)
	var picked := PropertySpec.new("can_be_picked", &"bool", true)
	picked.label = "canBePicked"
	picked.group = "pickup"
	var custom := PropertySpec.new("custom_properties", &"key_values", [])
	custom.label = "自定义属性"
	custom.group = "property"
	properties.append_array([picked, custom])
	return properties

static func _behavior_props() -> Array[PropertySpec]:
	var properties := _named(&"behaviorTree", false)
	var root := PropertySpec.new("root", &"behavior_tree", BehaviorTemplates.patrol_guard())
	root.label = "行为树"
	properties.append(root)
	return properties

static func _character_props() -> Array[PropertySpec]:
	var properties := _named(&"character", false)
	var position := PropertySpec.new("position", &"cell", Vector2i.ZERO)
	position.label = "位置"
	properties.append_array([position, _faction("red"), _visible()])
	for spec in _entity_attributes().slice(0, 5):
		if spec.name == "color": spec.default = Color(0.9, 0.3, 0.3)
		elif spec.name == "collision_layer": spec.default = 2
		properties.append(spec)
	var facing := PropertySpec.new("facing", &"enum", "up")
	facing.options = PackedStringArray(["up", "down", "left", "right"])
	facing.option_labels = {"up": "上", "down": "下", "left": "左", "right": "右"}
	facing.label = "初始朝向"
	facing.group = "vision"
	var priority := _integer("action_priority", 1, 1, 10, "Priority", "", "controller")
	priority.unique = true
	var actions := PropertySpec.new("actions", &"action_list", [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
	actions.label = "Action"
	actions.group = "controller"
	var controller := PropertySpec.new("controller", &"enum", "directInput")
	controller.options = PackedStringArray(["directInput", "formatInput", "behaviorTree"])
	controller.option_labels = {"formatInput": "FormatInput(resp)", "behaviorTree": "行为树"}
	controller.label = "Controller"
	controller.group = "controller"
	var observation := PropertySpec.new("observation_level", &"enum", "local")
	observation.options = PackedStringArray(["local", "map", "global"])
	observation.option_labels = {"local": "仅自身观测", "map": "开局地图 + 自身观测", "global": "全局（上帝视角）"}
	observation.label = "观测"
	observation.group = "vision"
	var sharing := PropertySpec.new("faction_sharing", &"bool", false)
	sharing.label = "阵营共享感知"
	sharing.group = "vision"
	sharing.omit_default = true
	var behavior := PropertySpec.new("behavior", &"node_ref", "")
	behavior.targets = PackedStringArray(["behaviorTree"])
	behavior.label = "行为树"
	behavior.group = "controller"
	var route := PropertySpec.new("route", &"route", [])
	route.label = "路线"
	route.group = "patrol"
	var mode := PropertySpec.new("route_mode", &"enum", "loop")
	mode.options = PackedStringArray(["loop", "pingpong"])
	mode.option_labels = {"loop": "循环", "pingpong": "往返"}
	mode.label = "路线模式"
	mode.group = "patrol"
	var wander_area := PropertySpec.new("wander_area", &"node_ref", "")
	wander_area.targets = PackedStringArray(["area"])
	wander_area.label = "游走区域"
	wander_area.group = "patrol"
	wander_area.omit_default = true
	var inertia := _integer("wander_inertia", 0, 0, 100, "游走惯性", "%", "patrol")
	inertia.omit_default = true
	properties.append_array([facing, _integer("vision_range", 5, 1, 30, "视野范围", "格", "vision"),
		_integer("vision_angle", 90, 1, 360, "视野角度", "°", "vision"), _integer("awareness_range", 1, 0, 5, "贴身感知", "圈", "vision"),
		observation, sharing, priority, actions, _integer("quota", 1, 1, 5, "Quota", "次 / tick", "controller"), controller, behavior, route, mode, wander_area, inertia])
	return properties
