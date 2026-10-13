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
	editor.gui_input.connect(_on_editor_input)
	apply_button.pressed.connect(func() -> void: apply_requested.emit())
	discard_button.pressed.connect(func() -> void: discard_requested.emit())
	reload_button.pressed.connect(func() -> void: reload_requested.emit())
	save_button.pressed.connect(func() -> void: save_requested.emit())
	clear_context()

func set_document(path: String, text: String, dirty: bool = false, diagnostics: Array[Diagnostic] = [], editable := true) -> void:
	_path = path
	_updating = true
	if editor.text != text:
		var line := editor.get_caret_line()
		var column := editor.get_caret_column()
		editor.text = text
		editor.set_caret_line(mini(line, editor.get_line_count() - 1))
		editor.set_caret_column(column)
	editor.editable = editable
	_updating = false
	path_label.text = path if not path.is_empty() else "节点文档 · 尚未保存到磁盘"
	path_label.tooltip_text = path_label.text
	var errors := 0
	for diagnostic in diagnostics:
		if diagnostic.severity == "error": errors += 1
	status_label.text = "%d 个错误" % errors if errors > 0 else ("未保存 (*)" if dirty else "已同步")
	status_label.add_theme_color_override("font_color", Color("f08b8b") if errors > 0 else (Color("e6b47c") if dirty else EditorStyle.GREEN))
	status_label.tooltip_text = "文本通过校验后才会更新 Inspector；保存项目将写入全部节点文档。"
	apply_button.disabled = not editable
	discard_button.disabled = not editable or (not dirty and diagnostics.is_empty())
	reload_button.disabled = path.is_empty()
	save_button.disabled = false
	_mark_diagnostics(diagnostics)

func clear_context() -> void:
	_path = ""
	_updating = true
	editor.text = ""
	editor.editable = false
	_updating = false
	path_label.text = "选择场景节点，打开对应的文本文件"
	path_label.tooltip_text = ""
	status_label.text = "无节点"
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

func _on_editor_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.is_command_or_control_pressed():
		if event.keycode == KEY_ENTER and editor.editable:
			apply_requested.emit()
			editor.accept_event()
		elif event.keycode == KEY_S:
			save_requested.emit()
			editor.accept_event()

func set_draft_actions(can_apply: bool, can_discard: bool) -> void:
	apply_button.disabled = not can_apply
	discard_button.disabled = not can_discard
