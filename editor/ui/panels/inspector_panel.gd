class_name InspectorPanel extends VBoxContainer

const ROW = preload("res://editor/ui/components/inspector_property_row.tscn")
const GROUP = preload("res://editor/ui/components/inspector_property_group.tscn")
@onready var rules_group: NodeRulesGroup = $Scroll/Form/Rules
@onready var filter_edit: LineEdit = $FilterEdit
@onready var name_row: InspectorPropertyRow = %NameProperty
@onready var name_edit: LineEdit = name_row.text_edit
var _context: EditorContext
var _session: DocumentSession
var _node: SceneNode
var _rows := {}
var _groups := {}

func _ready() -> void:
	name_row.configure(NodeTypes.spec(&"Map", "name"))
	filter_edit.text_changed.connect(func(_text: String) -> void: _filter())
	$ObjectRow/Script.pressed.connect(func() -> void: _context.reveal(_session.uid, _node.id))

func bind(context: EditorContext) -> void:
	_context = context
	rules_group.bind(context)
	context.project_changed.connect(_bind_selection)
	context.active_document_changed.connect(_bind_selection)
	context.selection_changed.connect(func(_id: String) -> void:
		_bind_selection())
	context.document_edited.connect(func(session: DocumentSession, edit: SceneEdit, _reverted: bool) -> void:
		if session != context.active: return
		if _node == null or _node.id != context.selected_id():
			_bind_selection()
			return
		if context.selected_id() in edit.changed_ids(): _bind_values()
		elif _node != null:
			_summary()
			for row: InspectorPropertyRow in _rows.values():
				if row.spec.kind == &"node_ref" and _node.props[row.spec.name] in edit.changed_ids(): row.bind_value(_node, _session.document, _context.can_edit())
				elif row.spec.kind == &"action_list" and "map" in edit.changed_ids(): row.actions_editor.bind_rule(_session.document.node("map"))
				elif row.spec.unique: row.bind_value(_node, _session.document, _context.can_edit())
				elif row.spec.kind == &"logic_rows": row.logic_editor.bind(_context, _node.id, row.spec)
			rules_group.refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _bind_selection())
	context.frame_selection_changed.connect(_bind_values)
	context.analysis_mode_changed.connect(func() -> void:
		for row: InspectorPropertyRow in _rows.values(): row.close_popups()
		_bind_values())
	context.simulation_changed.connect(func() -> void:
		for row: InspectorPropertyRow in _rows.values(): row.close_popups()
		_bind_values())
	context.documents_changed.connect(_status)
	context.diagnostics.changed.connect(_status)
	context.edit_rejected.connect(func(_issues: Array[Diagnostic]) -> void: _bind_values())
	context.commit_pending_requested.connect(func() -> void:
		for row: InspectorPropertyRow in _rows.values(): row.commit())
	_bind_selection()

func row_for(property: String) -> InspectorPropertyRow:
	return _rows[property] if _rows.has(property) else null

func _bind_selection() -> void:
	var previous_type := &"" if _node == null else _node.type
	var next := _context.selected_node()
	if _session != _context.active or (_node != null and (next == null or _node.id != next.id)):
		for row: InspectorPropertyRow in _rows.values():
			row.close_popups()
			row.clear_binding()
	_node = _context.selected_node()
	_session = _context.active
	$EmptyState.visible = _node == null
	$ObjectRow.visible = _node != null
	$ResourcePath.visible = _node != null
	$Scroll.visible = _node != null
	filter_edit.editable = _node != null
	$ObjectRow/Script.disabled = _node == null
	if _node == null:
		name_row.clear_binding()
		return
	if _node.type != previous_type: _build_rows()
	_bind_values()

func _build_rows() -> void:
	_rows.clear()
	_groups.clear()
	for child in $Scroll/Form/Properties.get_children():
		if child != name_row:
			$Scroll/Form/Properties.remove_child(child)
			child.queue_free()
	name_row.hide()
	var properties := NodeTypes.props(_node.type)
	var ordered := properties.filter(func(property: PropertySpec) -> bool: return property.group.is_empty())
	ordered.append_array(properties.filter(func(property: PropertySpec) -> bool: return not property.group.is_empty()))
	for property: PropertySpec in ordered:
		if property.editor == &"hidden": continue
		var row: InspectorPropertyRow
		if property.name == "name": row = name_row
		else:
			row = ROW.instantiate()
			var parent: Node = $Scroll/Form/Properties
			if not property.group.is_empty():
				if not _groups.has(property.group):
					var group: InspectorPropertyGroup = GROUP.instantiate()
					parent.add_child(group)
					group.set_title(property.group)
					_groups[property.group] = group
				parent = _groups[property.group].body
			parent.add_child(row)
		row.configure(property)
		if row != name_row: _connect_row(row)
		elif not row.value_changed.is_connected(_name_changed):
			row.value_changed.connect(_name_changed)
			row.editing_finished.connect(_seal)
		_rows[property.name] = row

func _connect_row(row: InspectorPropertyRow) -> void:
	row.key_values_changed.connect(func(value: Array, origins: PackedInt32Array) -> void:
		if NodeTypes.signal_declaration(_node.type, row.spec.name) != null: _context.edit(UiText.t("Change channel fields"), SceneOps.set_signal_fields.bind(_node.id, row.spec.name, value, origins))
		else: _edit(row.spec.name, value, false))
	row.value_changed.connect(func(value: Variant, continuous: bool) -> void: _edit(row.spec.name, value, continuous))
	row.editing_finished.connect(_seal)
	row.reference_requested.connect(func(id: String) -> void: _context.select(id))
	row.input_rejected.connect(func(code: String, message: String, path: String) -> void: _context.reject_form(_node.id, row.spec.name + path, code, message))

func _name_changed(value: Variant, _continuous: bool) -> void:
	_edit("name", value, false)

func _edit(property: String, value: Variant, continuous: bool) -> void:
	var id := _node.id
	var build := func(tx: SceneTransaction) -> void: tx.set_value(id, property, value)
	if NodeTypes.spec(_node.type, property).unique: build = SceneOps.set_unique_value.bind(id, property, value)
	elif property == "name": build = SceneOps.rename.bind(id, value)
	elif property == "kind": build = SceneOps.set_terrain_kind.bind(id, value)
	elif id == "grid" and property in ["columns", "rows"]:
		build = SceneOps.resize_grid.bind(value if property == "columns" else _node.props.columns, value if property == "rows" else _node.props.rows)
	_context.edit_in(_session, UiText.t("Change ") + property, build, id + ":" + property if continuous else "")

func _seal() -> void:
	if _session != null: _session.history.seal()

func _bind_values() -> void:
	_node = _context.selected_node()
	if _node == null: return
	for row: InspectorPropertyRow in _rows.values():
		row.bind_value(_node, _session.document, _context.can_edit())
		if row.spec.kind == &"cell_frames": row.frames_editor.bind(_context, _node.id)
		elif row.spec.kind == &"logic_rows": row.logic_editor.bind(_context, _node.id, row.spec)
	$ObjectRow/ObjectName.text = _node.props.name if NodeTypes.has_prop(_node.type, "name") else _node.id
	$Scroll/Form/NoKind.visible = _node.type == &"terrain" and _node.props.kind.is_empty()
	rules_group.refresh()
	_summary()
	_status()
	_filter()

func _summary() -> void:
	if _node == null: return
	$Scroll/Form/Summary.visible = _node.id in ["map", "image", "grid"]
	if not $Scroll/Form/Summary.visible: return
	var doc := _session.document
	var grid := doc.grid_size()
	var image := doc.node("image")
	%MapName.text = doc.display_name()
	%MapSize.text = "%d × %d" % [grid.x, grid.y]
	%CellSize.text = "%s m · %.3f px · %.6f m/px" % [doc.node("grid").props.cell_m, doc.cell_px(), doc.meters_per_pixel()]
	%CellCount.text = "%d" % (grid.x * grid.y)
	%ImageSize.text = "%d × %d px" % [image.props.size.x, image.props.size.y]
	%ImageOffset.text = "(%.2f, %.2f) px" % [image.props.offset.x, image.props.offset.y]

func _status() -> void:
	if _node == null: return
	var path: String = _context.project_root.path_join(_session.files[_node.id]) if _session.files.has(_node.id) else UiText.t("Node document - Unsaved")
	var errors := 0
	for issue in _context.diagnostics.for_node(_session.uid, _node.id):
		if issue.severity == &"error": errors += 1
	$ResourcePath.text = path + (UiText.t(" - %d errors") % errors if errors > 0 else (" (*)" if _session.is_dirty() else ""))
	$ResourcePath.tooltip_text = $ResourcePath.text

func _filter() -> void:
	var query := filter_edit.text.strip_edges().to_lower()
	for row: InspectorPropertyRow in _rows.values():
		var matches_rule: bool = row.spec.rule.is_empty() or _session.document.node("map").props.interaction_rule == row.spec.rule
		row.visible = matches_rule and (query.is_empty() or query in row.spec.name.to_lower() or query in row.spec.label.to_lower() or query in row.spec.group.to_lower())
	for group: InspectorPropertyGroup in _groups.values():
		group.visible = group.body.get_children().any(func(row: Control) -> bool: return row.visible)
		group.body.visible = not query.is_empty() or group.header.button_pressed
