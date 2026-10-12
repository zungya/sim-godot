## Scene hierarchy mirrors the map; filtering retains matching ancestors.
class_name SceneTreePanel
extends VBoxContainer
signal entity_selected(id: String)
signal visibility_toggled(id: String, value: bool)
signal context_action_requested(node_id: String, action: String)
signal script_requested(id: String)
@onready var tree: Tree = $Tree
@onready var filter_edit: LineEdit = $FilterEdit
@onready var context_menu: PopupMenu = $ContextMenu
var _collapsed := {}
var _map := {}
var _context_node := ""
var _diagnostics: Array[Dictionary] = []
const VISIBILITY_BUTTON := 0
const SCRIPT_BUTTON := 1
const ERROR_COLOR := Color("f08b8b")

func _ready() -> void:
	tree.hide_root = false
	tree.cell_selected.connect(_on_selected)
	tree.button_clicked.connect(_on_visibility_button)
	tree.item_mouse_selected.connect(_on_item_mouse_selected)
	context_menu.id_pressed.connect(_on_context_action)
	filter_edit.text_changed.connect(func(_text: String) -> void: _filter(tree.get_root(), false))

func refresh(m: Dictionary) -> void:
	dismiss_context_menu()
	if filter_edit.text.strip_edges().is_empty():
		_remember(tree.get_root())
	tree.clear()
	_map = m
	$EmptyState.visible = m.is_empty()
	tree.visible = not m.is_empty()
	filter_edit.editable = not m.is_empty()
	if m.is_empty():
		filter_edit.text = ""
		_collapsed.clear()
		return
	var root := _item(null, m.get("name", "Untitled map"), "map", "", EditorStyle.ACCENT, "map")
	root.set_tooltip_text(0, "Grid Map · %d × %d · %s m / cell" % [m.w, m.h, str(m.cell_m)])
	var image := _item(root, "底图", "file_scene", "image", EditorStyle.ACCENT)
	image.set_tooltip_text(0, m.image_path)
	_item(root, "Grid (%d × %d)" % [m.w, m.h], "grid", "grid", EditorStyle.TEXT_DIM)
	var entity := _item(root, "Entity", "node", "entity", EditorStyle.ACCENT)
	var static_layer := _item(entity, "staticEntity", "node", "staticEntity", EditorStyle.TEXT_DIM)
	static_layer.set_tooltip_text(0, "staticEntity · 静态实体")
	var dynamic_layer := _item(entity, "dynamicEntity", "node", "dynamicEntity", EditorStyle.TEXT_DIM)
	dynamic_layer.set_tooltip_text(0, "dynamicEntity · 动态实体")
	var semantic := _item(root, "Semantic", "node", "semantic", EditorStyle.ACCENT)
	var trigger := _item(root, "Trigger", "node", "trigger", EditorStyle.TEXT_DIM)
	var signal_layer := _item(root, "Signal", "node", "signal", EditorStyle.TEXT_DIM)
	for entry in [[static_layer, "staticEntity"], [dynamic_layer, "dynamicEntity"], [semantic, "semantic"], [trigger, "trigger"], [signal_layer, "signal"]]:
		for data in MapLayers.items(m, entry[1]):
			var row := _item(entry[0], str(data.get("name", data.id)), "node", MapLayers.item_key(data), EditorStyle.TEXT_DIM)
			if data.get("type") == "terrain":
				row.set_tooltip_text(0, row.get_text(0) + " · 地形实体群")
	update_visibility()
	_filter(root, false)

func _item(parent: TreeItem, title: String, icon_id: String, id: String, color: Color, visibility_key := "") -> TreeItem:
	var it := tree.create_item(parent)
	it.set_text(0, title)
	it.set_icon(0, EIcons.tex(icon_id, 16))
	it.set_icon_modulate(0, color)
	it.set_text_overrun_behavior(0, TextServer.OVERRUN_TRIM_ELLIPSIS)
	it.set_tooltip_text(0, title)
	it.set_metadata(0, id)
	it.set_meta("visibility_key", id if visibility_key.is_empty() else visibility_key)
	it.set_meta("label_color", color)
	var state_key := id if not id.is_empty() else icon_id
	it.set_meta("state_key", state_key)
	it.set_custom_minimum_height(25)
	it.collapsed = _collapsed.get(state_key, false)
	if MapLayers.supports_visibility(_map, str(it.get_meta("visibility_key"))):
		it.add_button(0, EIcons.tex("eye", 16), VISIBILITY_BUTTON)
	it.add_button(0, EIcons.tex("file_script", 16), SCRIPT_BUTTON, false, "打开节点文本")
	return it

func _context_actions(id: String) -> PackedStringArray:
	if id.is_empty():
		return PackedStringArray(["delete_map"])
	if id == "grid":
		return PackedStringArray(["resize_grid"])
	return PackedStringArray(MapLayers.NODE_TYPES.get(id, []))

func _on_item_mouse_selected(point: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_RIGHT or _map.is_empty():
		return
	var item := tree.get_item_at_position(point)
	if item == null:
		return
	var id := str(item.get_metadata(0))
	var actions := _context_actions(id)
	dismiss_context_menu()
	if actions.is_empty():
		return
	_context_node = id
	for index in actions.size():
		var action := actions[index]
		if action == "delete_map":
			context_menu.add_icon_item(EIcons.tex("minus", 16), "删除地图", index)
		elif action == "resize_grid":
			context_menu.add_icon_item(EIcons.tex("grid", 16), "重新自定义 Grid…", index)
		else:
			context_menu.add_icon_item(EIcons.tex("plus", 16), action, index)
		context_menu.set_item_metadata(index, action)
	context_menu.reset_size()
	# Native popups use screen pixels; embedded popups use viewport coordinates.
	var popup_point := tree.get_global_transform_with_canvas() * point if context_menu.is_embedded() else tree.get_screen_transform() * point
	context_menu.position = Vector2i(popup_point)
	context_menu.popup()

func _on_context_action(index: int) -> void:
	var item_index := context_menu.get_item_index(index)
	if _map.is_empty() or item_index < 0:
		return
	var action := str(context_menu.get_item_metadata(item_index))
	var node_id := _context_node
	context_menu.hide()
	context_action_requested.emit(node_id, action)

func dismiss_context_menu() -> void:
	context_menu.hide()
	context_menu.clear()
	_context_node = ""

func update_visibility() -> void:
	_update_visibility(tree.get_root())

func _update_visibility(item: TreeItem) -> void:
	if item == null:
		return
	var key := str(item.get_meta("visibility_key", ""))
	if MapLayers.supports_visibility(_map, key):
		var local_visible := MapLayers.is_local_visible(_map, key)
		var effective_visible := MapLayers.is_visible(_map, key)
		item.set_button(0, VISIBILITY_BUTTON, EIcons.tex("eye" if local_visible else "eye_off", 16))
		item.set_button_color(0, VISIBILITY_BUTTON, Color(EditorStyle.TEXT_DIM, 0.4) if local_visible and not effective_visible else EditorStyle.TEXT_DIM)
		var hint := "隐藏" if local_visible else "显示"
		if local_visible and not effective_visible:
			hint += "（父层已隐藏）"
		item.set_button_tooltip_text(0, VISIBILITY_BUTTON, hint + " " + item.get_text(0))
		item.set_custom_color(0, item.get_meta("label_color") if effective_visible else EditorStyle.TEXT_DIM)
	else:
		item.set_custom_color(0, item.get_meta("label_color"))
	_apply_diagnostics(item)
	for child in item.get_children():
		_update_visibility(child)

func _on_visibility_button(item: TreeItem, column: int, id: int, mouse_button: int) -> void:
	if column != 0 or mouse_button != MOUSE_BUTTON_LEFT:
		return
	if id == SCRIPT_BUTTON:
		script_requested.emit(str(item.get_metadata(0)))
		return
	if id != VISIBILITY_BUTTON:
		return
	var key := str(item.get_meta("visibility_key", ""))
	if MapLayers.supports_visibility(_map, key):
		visibility_toggled.emit(key, not MapLayers.is_local_visible(_map, key))

func set_node_diagnostics(diagnostics: Array[Dictionary]) -> void:
	_diagnostics = diagnostics.duplicate(true)
	update_visibility()

func _apply_diagnostics(item: TreeItem) -> void:
	if not item.has_meta("base_tooltip"):
		item.set_meta("base_tooltip", item.get_tooltip_text(0))
	var node_id := str(item.get_metadata(0))
	if node_id.is_empty(): node_id = "map"
	var messages := PackedStringArray()
	for diagnostic in _diagnostics:
		var diagnostic_id := str(diagnostic.get("node_id", "map"))
		if diagnostic_id.is_empty(): diagnostic_id = "map"
		if diagnostic_id == node_id and diagnostic.get("severity", "error") == "error":
			messages.append("%s: %s" % [str(diagnostic.get("code", "错误")), str(diagnostic.get("message", ""))])
	var tooltip := str(item.get_meta("base_tooltip", ""))
	if not messages.is_empty():
		item.set_custom_color(0, ERROR_COLOR)
		item.set_icon_modulate(0, ERROR_COLOR)
		tooltip += "\n" + "\n".join(messages)
	else:
		item.set_icon_modulate(0, item.get_meta("label_color"))
	item.set_tooltip_text(0, tooltip)

func _remember(it: TreeItem) -> void:
	if it == null:
		return
	_collapsed[it.get_meta("state_key", "")] = it.collapsed
	for child in it.get_children():
		_remember(child)

func _filter(it: TreeItem, parent_matches: bool) -> bool:
	if it == null:
		return false
	var query := filter_edit.text.strip_edges().to_lower()
	var matched := parent_matches or query.is_empty() or query in it.get_text(0).to_lower()
	var child_matches := false
	for child in it.get_children():
		child_matches = _filter(child, matched) or child_matches
	it.visible = matched or child_matches
	if not query.is_empty() and child_matches:
		it.collapsed = false
	elif query.is_empty():
		it.collapsed = _collapsed.get(it.get_meta("state_key", ""), false)
	return it.visible

func select_id(id: String) -> void:
	tree.set_block_signals(true)
	tree.deselect_all()
	var it := _find_by_meta(tree.get_root(), id)
	if it != null:
		it.select(0)
		if tree.size.y > 40:
			tree.scroll_to_item(it)
	tree.set_block_signals(false)

func reveal_id(id: String) -> void:
	var item := _find_by_meta(tree.get_root(), id)
	if item == null:
		return
	if not item.visible:
		filter_edit.text = ""
		_filter(tree.get_root(), false)
	var parent := item.get_parent()
	while parent != null:
		parent.collapsed = false
		_collapsed[parent.get_meta("state_key", "")] = false
		parent = parent.get_parent()

func _find_by_meta(it: TreeItem, id: String) -> TreeItem:
	if it == null:
		return null
	if it.get_metadata(0) == id:
		return it
	for child in it.get_children():
		var found := _find_by_meta(child, id)
		if found != null:
			return found
	return null

func _on_selected() -> void:
	var it := tree.get_selected()
	if it != null:
		entity_selected.emit(it.get_metadata(0))
