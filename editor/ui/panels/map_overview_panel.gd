class_name MapOverviewPanel extends VBoxContainer

var _context: EditorContext

func bind(context: EditorContext) -> void:
	_context = context
	context.active_document_changed.connect(_refresh)
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active: _refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	_refresh()

func _refresh() -> void:
	var session := _context.active
	$EmptyState.visible = session == null or session.is_broken()
	$Body.visible = not $EmptyState.visible
	if $EmptyState.visible: return
	var document := session.document
	var size := document.grid_size()
	$Body/Summary.text = "%d × %d 个单元格 · 每格 %s m" % [size.x, size.y, document.node("grid").props.cell_m]
	$Body/Image.text = "底图：" + document.node("image").props.path.get_file()
