class_name InspectorPanel
extends VBoxContainer

signal terrain_property_changed(id: String, preset: String, property: String, value: Variant)
signal terrain_name_changed(id: String, value: String)
signal script_requested(id: String)
signal node_name_changed(id: String, value: String)
signal node_visibility_changed(id: String, value: bool)

@onready var filter_edit: LineEdit = $FilterEdit
@onready var terrain: TerrainInspector = $Scroll/Form/Terrain
@onready var name_edit: LineEdit = $Scroll/Form/NodeName/Value
@onready var visible_check: CheckBox = $Scroll/Form/NodeVisibility/Value
@onready var structured_fields: Label = $Scroll/Form/NodeFields/Value
var _selected_id := ""
var _terrain_active := false
var _map_info := false
var _map := {}
var _node_name := ""

func _ready() -> void:
	filter_edit.text_changed.connect(func(_text: String) -> void: _filter())
	terrain.property_changed.connect(func(property: String, value: Variant) -> void:
		terrain_property_changed.emit(_selected_id, terrain.preset_id, property, value))
	terrain.name_submitted.connect(func(value: String) -> void: terrain_name_changed.emit(_selected_id, value))
	$ObjectRow/Script.pressed.connect(func() -> void: script_requested.emit(_selected_id))
	name_edit.text_submitted.connect(func(_value: String) -> void: _submit_name())
	name_edit.focus_exited.connect(_submit_name)
	visible_check.toggled.connect(func(value: bool) -> void: node_visibility_changed.emit(_selected_id, value))

func inspect(m: Dictionary, id: String) -> void:
	var changed := not is_same(_map, m) or _selected_id != id
	_map = m
	_selected_id = id if not m.is_empty() else ""
	var item := MapLayers.find_item(m, id)
	_terrain_active = TerrainRegion.is_terrain(item)
	_map_info = id in ["", "map", "image", "grid"]
	terrain.visible = _terrain_active
	if _terrain_active:
		terrain.bind(m, id)
	else:
		terrain.clear_context()
	$ObjectRow.visible = not m.is_empty()
	$ResourcePath.visible = not m.is_empty()
	$Scroll.visible = not m.is_empty()
	$EmptyState.visible = m.is_empty()
	filter_edit.editable = not m.is_empty()
	$ObjectRow/Script.disabled = m.is_empty()
	if m.is_empty():
		filter_edit.text = ""
		$ResourcePath.text = ""
		$ObjectRow/ObjectName.text = ""
		return
	var key := "map" if id.is_empty() else id
	var document: Dictionary = SceneCodec.encode_node(m, key)
	var node_titles := {"image": "底图", "grid": "Grid (%d × %d)" % [m.w, m.h], "entity": "Entity", "semantic": "Semantic", "trigger": "Trigger", "signal": "Signal"}
	var properties: Dictionary = document.get("properties", {})
	_node_name = str(properties.get("name", item.get("name", str(m.get("name", "")) if key == "map" else node_titles.get(key, key))))
	$ObjectRow/ObjectName.text = str(item.name) if _terrain_active else _node_name
	if changed:
		$ResourcePath.text = "节点文档 · 尚未保存"
		$ResourcePath.tooltip_text = "保存项目后生成与此节点对应的文本文件"
	if changed or not name_edit.has_focus(): name_edit.text = _node_name
	name_edit.editable = key == "map" or not item.is_empty()
	var visibility_supported := MapLayers.supports_visibility(m, key)
	visible_check.disabled = not visibility_supported
	visible_check.set_pressed_no_signal(MapLayers.is_local_visible(m, key))
	visible_check.tooltip_text = "节点自身可见性；父节点隐藏时不会覆盖此值" if visibility_supported else "此逻辑节点没有可见性属性"
	structured_fields.text = JSON.stringify(document.get("properties", document), "  ")
	%MapName.text = str(m.get("name", ""))
	%MapSize.text = "%d × %d" % [m.w, m.h]
	%CellSize.text = "%s m · %.3f px" % [str(m.cell_m), m.cell]
	%CellCount.text = str(int(m.w) * int(m.h))
	%ImageSize.text = "%d × %d px" % [m.image_size.x, m.image_size.y]
	%ImageOffset.text = "(%.2f, %.2f) px" % [m.image_offset.x, m.image_offset.y]
	_filter()

func set_document_status(path: String, dirty: bool, diagnostics: Array[Dictionary]) -> void:
	if _map.is_empty(): return
	var errors := 0
	for diagnostic in diagnostics:
		if diagnostic.get("severity", "error") == "error": errors += 1
	var status := " · %d 个错误" % errors if errors > 0 else (" (*)" if dirty else "")
	$ResourcePath.text = (path if not path.is_empty() else "节点文档 · 尚未保存") + status
	$ResourcePath.tooltip_text = $ResourcePath.text
	$ResourcePath.add_theme_color_override("font_color", Color("f08b8b") if errors > 0 else (Color("e6b47c") if dirty else EditorStyle.TEXT_DIM))
	$ObjectRow/Script.tooltip_text = "打开此节点的 JSON 文档" + status

func _filter() -> void:
	var query := filter_edit.text.strip_edges().to_lower()
	for row in $Scroll/Form.get_children():
		if row == terrain:
			row.visible = _terrain_active
			terrain.filter_properties(query)
		else:
			var applicable := not _terrain_active
			if row.name not in ["NodeName", "NodeVisibility", "NodeFields"]:
				applicable = applicable and _map_info
			row.visible = applicable and (query.is_empty() or query in str(row.get_meta("title", "")).to_lower() or (row.name == "NodeFields" and query in structured_fields.text.to_lower()))

func _submit_name() -> void:
	if not _map.is_empty() and not _terrain_active and name_edit.editable and name_edit.text != _node_name:
		node_name_changed.emit(_selected_id, name_edit.text)
		name_edit.text = _node_name
