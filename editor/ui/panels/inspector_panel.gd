## Name and visibility are the first property rows migrated to transactions.
class_name InspectorPanel extends VBoxContainer

@onready var filter_edit: LineEdit = $FilterEdit
@onready var name_edit: LineEdit = $Scroll/Form/NodeName/Value
@onready var visible_check: CheckBox = $Scroll/Form/NodeVisibility/Value
@onready var structured_fields: Label = $Scroll/Form/NodeFields/Value
var _context: EditorContext
# Binding keys and immutable node reference belong to the displayed controls.
var _session: DocumentSession
var _node: SceneNode

func _ready() -> void:
	filter_edit.text_changed.connect(func(_text: String) -> void: _filter())
	$ObjectRow/Script.pressed.connect(func() -> void: _context.reveal(_session.uid, _node.id))
	name_edit.text_submitted.connect(func(_value: String) -> void: _submit_name())
	name_edit.focus_exited.connect(_submit_name)
	visible_check.toggled.connect(func(value: bool) -> void:
		_context.edit_in(_session, "修改显隐", SceneOps.set_visible.bind(_node.id, value)))

func bind(context: EditorContext) -> void:
	_context = context
	context.project_changed.connect(_refresh)
	context.active_document_changed.connect(_refresh)
	context.selection_changed.connect(func(_id: String) -> void:
		_submit_name()
		_refresh())
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active: _refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	context.documents_changed.connect(_refresh)
	context.edit_rejected.connect(func(_issues: Array[Diagnostic]) -> void: _refresh(true))
	context.diagnostics.changed.connect(_refresh)
	context.commit_pending_requested.connect(_submit_name)
	_refresh()

func _refresh(force := false) -> void:
	var node := _context.selected_node()
	var changed := force or node != _node or _session != _context.active
	_session = _context.active
	_node = node
	$EmptyState.visible = node == null
	$ObjectRow.visible = node != null
	$ResourcePath.visible = node != null
	$Scroll.visible = node != null
	filter_edit.editable = node != null
	$ObjectRow/Script.disabled = node == null
	$Scroll/Form/Terrain.hide()
	if node == null:
		name_edit.editable = false
		return
	var has_name := NodeTypes.has_prop(node.type, "name")
	$ObjectRow/ObjectName.text = node.props.name if has_name else node.id
	name_edit.editable = has_name
	if changed: name_edit.text = node.props.name if has_name else node.id
	var has_visibility := NodeTypes.has_prop(node.type, "visible")
	visible_check.disabled = not has_visibility
	visible_check.set_pressed_no_signal(node.props.visible if has_visibility else false)
	var fields := PackedStringArray()
	for property in NodeTypes.props(node.type): fields.append("%s: %s" % [property.name, str(node.props[property.name])])
	structured_fields.text = "\n".join(fields)
	var document := _session.document
	var grid := document.grid_size()
	var image := document.node("image")
	%MapName.text = document.display_name()
	%MapSize.text = "%d × %d" % [grid.x, grid.y]
	%CellSize.text = "%s m · %.3f px" % [str(document.node("grid").props.cell_m), document.cell_px()]
	%CellCount.text = str(grid.x * grid.y)
	%ImageSize.text = "%d × %d px" % [image.props.size.x, image.props.size.y]
	%ImageOffset.text = "(%.2f, %.2f) px" % [image.props.offset.x, image.props.offset.y]
	var path: String = _context.project_root.path_join(_session.files[node.id]) if _session.files.has(node.id) else "节点文档 · 尚未保存"
	var errors := 0
	for issue in _context.diagnostics.for_node(_session.uid, node.id):
		if issue.severity == &"error": errors += 1
	$ResourcePath.text = path + (" · %d 个错误" % errors if errors > 0 else (" (*)" if _session.is_dirty() else ""))
	$ResourcePath.tooltip_text = $ResourcePath.text
	_filter()

func _filter() -> void:
	var query := filter_edit.text.strip_edges().to_lower()
	for row in $Scroll/Form.get_children():
		var applicable := _node != null and row.name != "Terrain"
		if row.name == "NodeName": applicable = applicable and name_edit.editable
		elif row.name == "NodeVisibility": applicable = applicable and not visible_check.disabled
		elif row.name != "NodeFields": applicable = applicable and _node.id in ["map", "image", "grid"]
		row.visible = applicable and (query.is_empty() or query in str(row.get_meta("title", "")).to_lower() or (row.name == "NodeFields" and query in structured_fields.text.to_lower()))

func _submit_name() -> void:
	if _node == null or not name_edit.editable: return
	if name_edit.text.strip_edges() == _node.props.name: return
	_context.edit_in(_session, "修改名称", SceneOps.rename.bind(_node.id, name_edit.text))
