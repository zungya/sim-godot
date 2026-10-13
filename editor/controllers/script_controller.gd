## Source binding and debounce; validation and application stay in EditorContext.
class_name ScriptController extends Node

var _context: EditorContext
var _panel: NodeScriptPanel
var _timer: Timer
var _pending: DocumentSession

func setup(context: EditorContext, script_panel: NodeScriptPanel) -> void:
	_context = context
	_panel = script_panel
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 0.35
	add_child(_timer)
	_timer.timeout.connect(_validate_pending)
	context.project_changed.connect(func() -> void:
		_timer.stop()
		_pending = null
		_refresh())
	context.active_document_changed.connect(func() -> void:
		_validate_pending()
		_refresh())
	context.selection_changed.connect(func(_id: String) -> void: _refresh())
	context.project_saved.connect(_refresh)
	context.documents_changed.connect(_refresh_actions)
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active: _refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	context.diagnostics.changed.connect(_refresh)
	context.source_requested.connect(func(line: int) -> void:
		_refresh()
		if line > 0: _panel.focus_diagnostic(line))
	_panel.visibility_changed.connect(_refresh)
	_panel.text_edited.connect(_edited)
	_panel.apply_requested.connect(apply)
	_panel.discard_requested.connect(discard)
	_refresh()

func _refresh() -> void:
	if _context.active == null:
		_panel.clear_context()
		return
	if not _panel.is_visible_in_tree(): return
	var session := _context.active
	var id := session.selection
	if not session.is_broken() and not session.document.has(id): return
	if session.is_broken() and not session.disk_texts.has(id):
		_panel.clear_context()
		return
	var path: String = _context.project_root.path_join(session.files[id]) if session.files.has(id) else ""
	_panel.set_document(path, session.source_text(id), session.is_dirty(), _context.diagnostics.for_node(session.uid, id), not session.is_broken())
	_refresh_actions()

func _refresh_actions() -> void:
	if _context.active == null: return
	var session := _context.active
	_panel.set_draft_actions(not session.is_broken() and not session.drafts.is_empty(), session.drafts.has(session.selection))

func _edited(text: String) -> void:
	var session := _context.active
	var id := session.selection
	session.drafts.set_text(id, text, NodeCodec.text(session.document.node(id)))
	_context.documents_changed.emit()
	_pending = session
	_timer.start()

func _validate_pending() -> void:
	_timer.stop()
	if _pending == null: return
	var session := _pending
	_pending = null
	if session in _context.documents: _context.validate_drafts(session)

func apply() -> void:
	_validate_pending()
	var errors := _context.apply_drafts(_context.active)
	if not errors.is_empty():
		_context.notice.emit(errors[0].message)
		_context.output_requested.emit()
	_refresh()

func discard() -> void:
	var session := _context.active
	session.history.seal()
	session.drafts.remove(session.selection)
	_context.validate_drafts(session)
	_context.documents_changed.emit()
	_refresh()
