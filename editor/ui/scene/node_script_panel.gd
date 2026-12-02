## Edits a node document; the workspace owns drafts, validation and persistence.
class_name NodeScriptPanel
extends VBoxContainer

signal text_edited(text: String)
signal apply_requested
signal discard_requested
signal reload_requested
signal save_requested

@onready var editor: CodeEdit = $Editor
@onready var path_label: Label = $Header/Path
@onready var status_label: Label = $Header/Status
@onready var apply_button: Button = $Actions/Apply
@onready var discard_button: Button = $Actions/Discard
@onready var reload_button: Button = $Actions/Reload
@onready var save_button: Button = $Actions/Save
var _path := ""
var _has_document := false
var _read_only := false
var _updating := false
var _diagnostic_lines: Array[int] = []

func _ready() -> void:
	var highlight := CodeHighlighter.new()
	highlight.number_color = Color("d4ba8a")
	highlight.symbol_color = Color("b9c5dd")
	highlight.add_color_region("\"", "\"", Color("a3cfa8"))
	for word in ["true", "false", "null"]:
		highlight.add_keyword_color(word, Color("bc9ee0"))
	editor.syntax_highlighter = highlight
	editor.text_changed.connect(func() -> void:
		if not _updating: text_edited.emit(editor.text))
	apply_button.pressed.connect(func() -> void: apply_requested.emit())
	discard_button.pressed.connect(func() -> void: discard_requested.emit())
	reload_button.pressed.connect(func() -> void: reload_requested.emit())
	save_button.pressed.connect(func() -> void: save_requested.emit())
	clear_context()

func set_document(path: String, text: String, dirty: bool = false, diagnostics: Array[Diagnostic] = []) -> void:
	_path = path
	_has_document = true
	_updating = true
	if editor.text != text:
		var line := editor.get_caret_line()
		var column := editor.get_caret_column()
		editor.text = text
		editor.set_caret_line(mini(line, editor.get_line_count() - 1))
		editor.set_caret_column(column)
	editor.editable = not _read_only
	_updating = false
	path_label.text = path if not path.is_empty() else UiText.t("Node document - Not saved to disk")
	path_label.tooltip_text = path_label.text
	var errors := 0
	for diagnostic in diagnostics:
		if diagnostic.severity == "error": errors += 1
	status_label.text = UiText.t("%d errors") % errors if errors > 0 else (UiText.t("Unsaved (*)") if dirty else UiText.t("Synchronized"))
	status_label.add_theme_color_override("font_color", Color("f08b8b") if errors > 0 else (Color("e6b47c") if dirty else EditorStyle.GREEN))
	status_label.tooltip_text = UiText.t("Inspector updates only after text passes validation; saving writes all node documents.")
	apply_button.disabled = false
	discard_button.disabled = not dirty and diagnostics.is_empty()
	reload_button.disabled = path.is_empty()
	save_button.disabled = false
	_mark_diagnostics(diagnostics)

func clear_context() -> void:
	_has_document = false
	_path = ""
	_updating = true
	editor.text = ""
	editor.editable = false
	_updating = false
	path_label.text = UiText.t("Select a scene node to open its text file")
	path_label.tooltip_text = ""
	status_label.text = UiText.t("No node")
	status_label.add_theme_color_override("font_color", EditorStyle.TEXT_DIM)
	for button in [apply_button, discard_button, reload_button, save_button]: button.disabled = true
	_diagnostic_lines.clear()

func focus_diagnostic(line: int) -> void:
	var target := clampi(line - 1, 0, editor.get_line_count() - 1)
	editor.set_caret_line(target)
	editor.set_caret_column(0)
	editor.center_viewport_to_caret()
	editor.grab_focus()

func _mark_diagnostics(diagnostics: Array[Diagnostic]) -> void:
	for line in _diagnostic_lines:
		if line < editor.get_line_count(): editor.set_line_background_color(line, Color.TRANSPARENT)
	_diagnostic_lines.clear()
	for diagnostic in diagnostics:
		var line := diagnostic.line - 1
		if line >= 0 and line < editor.get_line_count():
			editor.set_line_background_color(line, Color(0.8, 0.16, 0.16, 0.2) if diagnostic.severity == "error" else Color(0.8, 0.5, 0.16, 0.15))
			_diagnostic_lines.append(line)

func set_draft_actions(can_apply: bool, can_discard: bool) -> void:
	apply_button.disabled = not can_apply
	discard_button.disabled = not can_discard

func set_read_only(value: bool) -> void:
	_read_only = value
	editor.editable = _has_document and not value
