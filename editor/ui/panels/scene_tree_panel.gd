## The tree reads the active session; TreeItems are a derived render cache.
class_name SceneTreePanel extends VBoxContainer

signal context_action_requested(node_id: String, action: String)
@onready var tree: Tree = $Tree
@onready var filter_edit: LineEdit = $FilterEdit
@onready var context_menu: PopupMenu = $ContextMenu
var _context: EditorContext
var _rows := {}
var _collapsed := {}
var _context_node := ""
var _outline_errors := {}
var _outline_entries: Array[Dictionary] = []
const VISIBILITY_BUTTON := 0
const SCRIPT_BUTTON := 1
const ERROR_COLOR := Color("f08b8b")
const FIXED_TITLES := {"image": "Basemap", "grid": "Grid", "entity": "Entity", "semantic": "Semantic", "rule": "Rule", "signal": "Signal", "behavior": "Behavior"}

func _ready() -> void:
	tree.cell_selected.connect(func() -> void:
		var item := tree.get_selected()
		if item != null: _context.select(item.get_metadata(0)))
	tree.button_clicked.connect(_on_button)
	tree.item_mouse_selected.connect(_on_context_menu)
	context_menu.id_pressed.connect(_on_context_action)
	filter_edit.text_changed.connect(func(_text: String) -> void: _filter(tree.get_root(), false))

func bind(context: EditorContext) -> void:
	_context = context
	context.project_changed.connect(_rebuild)
	context.analysis_mode_changed.connect(func() -> void:
		dismiss_context_menu()
		_update_rows())
	context.active_document_changed.connect(_rebuild)
	context.simulation_changed.connect(func() -> void:
		dismiss_context_menu()
		_update_rows())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _rebuild())
	context.document_edited.connect(func(session: DocumentSession, edit: SceneEdit, _reverted: bool) -> void:
		if session != context.active: return
		if edit.structural: _rebuild()
		else: _update_rows())
	context.selection_changed.connect(func(id: String) -> void:
		reveal_id(id)
		select_id(id))
	context.diagnostics.changed.connect(func() -> void:
		if context.active != null and context.active.is_broken() and _source_outline(context.active) != _outline_entries: _rebuild()
		else: _update_rows())
	_rebuild()

func _rebuild() -> void:
	dismiss_context_menu()
	if filter_edit.text.strip_edges().is_empty(): _remember(tree.get_root())
	tree.clear()
	_rows.clear()
	_outline_errors.clear()
	_outline_entries.clear()
	var session := _context.active
	$EmptyState.visible = session == null
	tree.visible = session != null
	filter_edit.editable = session != null
	if session == null:
		filter_edit.text = ""
		_collapsed.clear()
		return
	if session.is_broken():
		_add_outline(session)
	else:
		_add_branch(null, "map")
	_update_rows()
	reveal_id(_context.selected_id())
	select_id(_context.selected_id())

func _source_outline(session: DocumentSession) -> Array[Dictionary]:
	var sources := session.disk_texts.duplicate()
	for id in session.drafts.ids(): sources[id] = session.drafts.text(id)
	return NodeCodec.outline(sources)

func _add_outline(session: DocumentSession) -> void:
	_outline_entries = _source_outline(session)
	for fixed in NodeTypes.FIXED_NODES:
		var title: String = session.display_name() if fixed.id == "map" else FIXED_TITLES.get(fixed.id, fixed.id)
		_item(null if fixed.id == "map" else _rows[fixed.parent], fixed.id, title, false)
		if not session.disk_texts.has(fixed.id): _outline_errors[fixed.id] = true
	var pending: Array[Dictionary] = []
	for entry in _outline_entries:
		if not entry.ok: _outline_errors[entry.id] = true
		if _rows.has(entry.id): continue
		if entry.ok: pending.append(entry)
		else: _item(_rows.map, entry.id, entry.id, false)
	# A broken parent chain can be missing or cyclic; keep every remaining source accessible.
	while not pending.is_empty():
		var placed := false
		for entry in pending.duplicate():
			if not _rows.has(entry.parent): continue
			_item(_rows[entry.parent], entry.id, "%s (%s)" % [entry.id, entry.type], false)
			pending.erase(entry)
			placed = true
		if placed: continue
		for entry in pending:
			_item(_rows.map, entry.id, "%s (%s)" % [entry.id, entry.type], false)
			_outline_errors[entry.id] = true
		break

func _add_branch(parent: TreeItem, id: String) -> void:
	var doc := _context.active.document
	var node := doc.node(id)
	var row := _item(parent, id, _title(node), doc.supports_visibility(id))
	for child in doc.children(id): _add_branch(row, child)

func _title(node: SceneNode) -> String:
	if NodeTypes.has_prop(node.type, "name"): return node.props.name
	if node.id == "grid":
		var size := _context.active.document.grid_size()
		return "Grid (%d × %d)" % [size.x, size.y]
	return FIXED_TITLES.get(node.id, node.id)

func _item(parent: TreeItem, id: String, title: String, visible_property: bool) -> TreeItem:
	var item := tree.create_item(parent)
	_rows[id] = item
	item.set_text(0, title)
	item.set_metadata(0, id)
	item.set_meta("state_key", id)
	item.set_icon(0, EIcons.tex("map" if id == "map" else ("file_scene" if id == "image" else ("grid" if id == "grid" else "node")), 16))
	item.set_text_overrun_behavior(0, TextServer.OVERRUN_TRIM_ELLIPSIS)
	item.set_custom_minimum_height(25)
	item.collapsed = _collapsed[id] if _collapsed.has(id) else false
	if visible_property: item.add_button(0, EIcons.tex("eye", 16), VISIBILITY_BUTTON)
	item.add_button(0, EIcons.tex("file_script", 16), SCRIPT_BUTTON, false, UiText.t("Open Node Text"))
	return item

func _update_rows() -> void:
	if _context.active == null: return
	var session := _context.active
	for id in _rows:
		var item: TreeItem = _rows[id]
		var color := EditorStyle.TEXT_DIM
		if _outline_errors.has(id): color = ERROR_COLOR
		if not session.is_broken():
			item.set_text(0, _title(session.document.node(id)))
			if session.document.supports_visibility(id):
				item.set_button_disabled(0, item.get_button_by_id(0, VISIBILITY_BUTTON), not _context.can_edit())
				var visible: bool = session.document.node(id).props.visible
				item.set_button(0, VISIBILITY_BUTTON, EIcons.tex("eye" if visible else "eye_off", 16))
				var inherited := visible and not session.document.is_visible(id)
				item.set_button_color(0, VISIBILITY_BUTTON, Color(EditorStyle.TEXT_DIM, 0.4) if inherited else EditorStyle.TEXT_DIM)
				item.set_button_tooltip_text(0, VISIBILITY_BUTTON, (UiText.t("Hide") if visible else UiText.t("Show")) + (UiText.t("(parent hidden)") if inherited else ""))
				color = Color("d6dce8") if session.document.is_visible(id) else Color(EditorStyle.TEXT_DIM, 0.4)
		var tooltip := item.get_text(0)
		if not session.is_broken():
			if id == "map":
				var size := session.document.grid_size()
				tooltip += " · %d × %d · %s m / cell" % [size.x, size.y, session.document.node("grid").props.cell_m]
			elif id == "image": tooltip = session.document.node(id).props.path
			elif id in ["staticEntity", "dynamicEntity"]: tooltip += " · " + (UiText.t("staticEntity") if id == "staticEntity" else UiText.t("dynamicEntity"))
			elif session.document.node(id).type == &"terrain": tooltip += UiText.t(" - Terrain group")
		var messages := PackedStringArray([tooltip])
		for issue in _context.diagnostics.for_node(session.uid, id):
			if issue.severity == &"error":
				color = ERROR_COLOR
				messages.append(issue.code + ": " + UiText.render(issue.text))
		item.set_custom_color(0, color)
		item.set_icon_modulate(0, color)
		item.set_tooltip_text(0, "\n".join(messages))
		item.set_button_disabled(0, item.get_button_by_id(0, SCRIPT_BUTTON), session.is_broken() and not session.disk_texts.has(id))
	_filter(tree.get_root(), false)

func _on_button(item: TreeItem, column: int, button: int, mouse_button: int) -> void:
	if column != 0 or mouse_button != MOUSE_BUTTON_LEFT: return
	var id: String = item.get_metadata(0)
	if button == SCRIPT_BUTTON:
		_context.reveal(_context.active.uid, id)
	elif button == VISIBILITY_BUTTON:
		_context.edit(UiText.t("Change visibility"), SceneOps.set_visible.bind(id, not _context.active.document.node(id).props.visible))

func _on_context_menu(point: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_RIGHT or not _context.can_edit(): return
	var item := tree.get_item_at_position(point)
	if item == null: return
	dismiss_context_menu()
	_context_node = item.get_metadata(0)
	var actions := PackedStringArray() if _context.active.is_broken() else NodeTypes.item_types_for(_context_node)
	if _context_node == "map": actions.append("delete_map")
	elif _context_node == "grid" and not _context.active.is_broken(): actions.append("resize_grid")
	elif not _context.active.is_broken() and NodeTypes.is_item_type(_context.active.document.node(_context_node).type): actions.append("delete_node")
	for action in actions:
		context_menu.add_item(UiText.t("Delete Map") if action == "delete_map" else (UiText.t("Delete (%s)") % _context.actions.shortcut_text(&"node.delete") if action == "delete_node" else (UiText.t("Resize Grid...") if action == "resize_grid" else NodeTypes.item_label(StringName(action)))))
		var index := context_menu.item_count - 1
		context_menu.set_item_metadata(index, action)
		if NodeTypes.is_item_type(StringName(action)):
			var reason := SceneRules.creation_error(_context.active.document, StringName(action))
			context_menu.set_item_disabled(index, not reason.is_empty())
			context_menu.set_item_tooltip(index, reason)
	if actions.is_empty(): return
	context_menu.reset_size()
	context_menu.position = Vector2i((tree.get_global_transform_with_canvas() if context_menu.is_embedded() else tree.get_screen_transform()) * point)
	context_menu.popup()

func _on_context_action(index: int) -> void:
	var action: String = context_menu.get_item_metadata(context_menu.get_item_index(index))
	context_menu.hide()
	if action in ["delete_map", "resize_grid", "delete_node"]:
		context_action_requested.emit(_context_node, action)
	else:
		for spec in NodeTypes.props(StringName(action)):
			if spec.kind == &"cell":
				_context.begin_placement(_context_node, StringName(action))
				return
		var added := PackedStringArray()
		var errors := _context.edit(UiText.t("Create node"), func(tx: SceneTransaction) -> void:
			added.append(SceneOps.add_node(tx, _context_node, StringName(action))))
		if errors.is_empty(): _context.select(added[0])

func dismiss_context_menu() -> void:
	context_menu.hide()
	context_menu.clear()
	_context_node = ""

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
		it.collapsed = _collapsed[it.get_meta("state_key")] if _collapsed.has(it.get_meta("state_key")) else false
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
