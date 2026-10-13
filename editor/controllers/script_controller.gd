## Checkpoint 4a binds source read-only; draft editing follows after its review.
class_name ScriptController extends Node

var _context: EditorContext
var _panel: NodeScriptPanel

func setup(context: EditorContext, script_panel: NodeScriptPanel) -> void:
	_context = context
	_panel = script_panel
	context.project_changed.connect(_refresh)
	context.active_document_changed.connect(_refresh)
	context.selection_changed.connect(func(_id: String) -> void: _refresh())
	context.project_saved.connect(_refresh)
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active: _refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	context.diagnostics.changed.connect(_refresh)
	context.source_requested.connect(func(line: int) -> void:
		_refresh()
		if line > 0: _panel.focus_diagnostic(line))
	_panel.visibility_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	if _context.active == null:
		_panel.clear_context()
		return
	if not _panel.is_visible_in_tree(): return
	var session := _context.active
	var id := session.selection
	if session.is_broken() and not session.disk_texts.has(id):
		_panel.clear_context()
		return
	var path: String = _context.project_root.path_join(session.files[id]) if session.files.has(id) else ""
	_panel.set_document(path, session.source_text(id), session.is_dirty(), _context.diagnostics.for_node(session.uid, id), false)
