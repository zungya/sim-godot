## Current-scene and project diagnostics, grouped by their stable node identity.
class_name ValidationPanel extends VBoxContainer

@onready var tree: Tree = $Issues
@onready var summary: Label = $Tools/Summary
var _context: EditorContext
const COLORS := {&"error": Color("f08b8b"), &"warning": Color("e6b47c")}

func _ready() -> void:
	for filter in [$Tools/Error, $Tools/Warning]:
		filter.toggled.connect(func(_on: bool) -> void: _refresh())
	tree.cell_selected.connect(func() -> void:
		var issue: Diagnostic = tree.get_selected().get_metadata(0)
		_context.reveal(issue.scene_uid, issue.node_id, issue.line))
	tree.set_column_expand(1, false)
	tree.set_column_custom_minimum_width(1, 140)

func bind(context: EditorContext) -> void:
	_context = context
	context.active_document_changed.connect(_refresh)
	context.diagnostics.changed.connect(_refresh)
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active: _refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	_refresh()

func _scoped_diagnostics() -> Array[Diagnostic]:
	var uid := "" if _context.active == null else _context.active.uid
	return _context.diagnostics.all().filter(func(issue: Diagnostic) -> bool:
		return issue.scene_uid.is_empty() or issue.scene_uid == uid)

func visible_diagnostics() -> Array[Diagnostic]:
	return _scoped_diagnostics().filter(func(issue: Diagnostic) -> bool:
		return $Tools/Error.button_pressed if issue.severity == &"error" else $Tools/Warning.button_pressed)

func _refresh() -> void:
	var issues := visible_diagnostics()
	var errors := 0
	var scoped := _scoped_diagnostics()
	for issue in scoped:
		if issue.severity == &"error": errors += 1
	summary.text = UiText.t("%d errors - %d warnings") % [errors, scoped.size() - errors]
	$EmptyState.text = UiText.t("No map open.") if _context.active == null and _context.diagnostics.all().is_empty() else UiText.t("No diagnostics match the current filters.")
	$EmptyState.visible = issues.is_empty()
	tree.visible = not issues.is_empty()
	tree.clear()
	var root := tree.create_item()
	var groups := {}
	for issue in issues:
		var key := "project" if issue.scene_uid.is_empty() else "node:" + issue.node_id
		if not groups.has(key):
			var group := tree.create_item(root)
			group.set_text(0, UiText.t("Project") if issue.scene_uid.is_empty() else (UiText.t("Scene") if issue.node_id.is_empty() else issue.node_id))
			for column in 2: group.set_selectable(column, false)
			groups[key] = group
		var item := tree.create_item(groups[key])
		item.set_text(0, "[%s · %s] %s" % [UiText.t("Error") if issue.severity == &"error" else UiText.t("Warning"), issue.code, UiText.render(issue.text)])
		item.set_text(1, "%s:%d" % [issue.file.get_file(), issue.line] if not issue.file.is_empty() else issue.field)
		item.set_metadata(0, issue)
		item.set_metadata(1, issue)
		for column in 2:
			item.set_custom_color(column, COLORS[issue.severity])
			item.set_tooltip_text(column, "%s\n%s:%d\n%s" % [UiText.render(issue.text), issue.file, issue.line, issue.field])
			item.set_selectable(column, not issue.scene_uid.is_empty() and not issue.node_id.is_empty())
			item.set_text_overrun_behavior(column, TextServer.OVERRUN_TRIM_ELLIPSIS)
