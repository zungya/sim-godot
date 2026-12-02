## Current diagnostics survive clearing the activity log.
class_name OutputPanel extends VBoxContainer

@onready var output_label: RichTextLabel = %OutputPage
@onready var _summary: Label = $Tools/Summary
var _context: EditorContext
var _logs: Array[Diagnostic] = []
const COLORS := {&"info": Color("b2c4df"), &"warning": Color("e6b47c"), &"error": Color("f08b8b")}

func _ready() -> void:
	for filter in [$Tools/Info, $Tools/Warning, $Tools/Error]:
		filter.toggled.connect(func(_on: bool) -> void: _render())
	$Tools/Clear.pressed.connect(clear_log)
	output_label.meta_clicked.connect(func(issue: Diagnostic) -> void:
		_context.reveal(issue.scene_uid, issue.node_id, issue.line))

func bind(context: EditorContext) -> void:
	_context = context
	context.diagnostics.changed.connect(_render)
	context.log_message.connect(log_message)
	_render()

func log_message(message: String, severity: StringName = &"info") -> void:
	var entry := Diagnostic.create("", message)
	entry.severity = severity
	_logs.append(entry)
	if _logs.size() > 300: _logs.pop_front()
	_render()

func clear_log() -> void:
	_logs.clear()
	_render()

func visible_diagnostics() -> Array[Diagnostic]:
	return _context.diagnostics.all().filter(func(issue: Diagnostic) -> bool:
		return _severity_visible(issue.severity))

func _severity_visible(severity: StringName) -> bool:
	return ($Tools/Error if severity == &"error" else ($Tools/Warning if severity == &"warning" else $Tools/Info)).button_pressed

func _render() -> void:
	var issues := visible_diagnostics()
	output_label.clear()
	var errors := 0
	var warnings := 0
	for issue in _context.diagnostics.all():
		if issue.severity == &"error": errors += 1
		elif issue.severity == &"warning": warnings += 1
	_summary.text = UiText.t("%d errors - %d warnings") % [errors, warnings]
	_summary.add_theme_color_override("font_color", COLORS.error if errors > 0 else EditorStyle.TEXT_DIM)
	for entry in _logs: _append_entry(entry, false)
	if not issues.is_empty():
		output_label.push_color(EditorStyle.TEXT_DIM)
		output_label.add_text(UiText.t("-- Current diagnostics --\n"))
		output_label.pop()
	for issue in issues: _append_entry(issue, not issue.scene_uid.is_empty() and not issue.node_id.is_empty())
	if _logs.is_empty() and issues.is_empty():
		output_label.add_text(UiText.t("No output. Text validation, project saves and file operations appear here."))

func _append_entry(entry: Diagnostic, clickable: bool) -> void:
	if not _severity_visible(entry.severity): return
	var label := UiText.t("Error") if entry.severity == &"error" else (UiText.t("Warning") if entry.severity == &"warning" else UiText.t("Info"))
	var location := entry.file + (":%d" % entry.line if not entry.file.is_empty() and entry.line > 0 else "")
	output_label.push_color(COLORS[entry.severity])
	if clickable: output_label.push_meta(entry)
	output_label.add_text("[%s%s] %s" % [label, " · " + entry.code if not entry.code.is_empty() else "", UiText.render(entry.text)])
	if not location.is_empty(): output_label.add_text("  —  " + location)
	if clickable: output_label.pop()
	output_label.pop()
	output_label.newline()
