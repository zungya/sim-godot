## Keeps current compiler diagnostics visible even when the activity log is cleared.
class_name OutputPanel
extends VBoxContainer

signal diagnostic_selected(entry: Dictionary)

@onready var output_label: RichTextLabel = %OutputPage
@onready var _summary: Label = $Tools/Summary
var _diagnostics: Array[Dictionary] = []
var _logs: Array[Dictionary] = []
var _legacy_text := ""
var _rendered := false
const COLORS := {"info": Color("b2c4df"), "warning": Color("e6b47c"), "error": Color("f08b8b")}

func _ready() -> void:
	for filter in [$Tools/Info, $Tools/Warning, $Tools/Error]:
		filter.toggled.connect(func(_on: bool) -> void: _render())
	$Tools/Clear.pressed.connect(clear_log)
	output_label.meta_clicked.connect(func(entry: Variant) -> void:
		if entry is Dictionary: diagnostic_selected.emit(entry))

func set_diagnostics(diagnostics: Array[Dictionary]) -> void:
	_capture_legacy()
	_diagnostics = diagnostics.duplicate(true)
	_render()

func log_message(message: String, severity: String = "info") -> void:
	_capture_legacy()
	_logs.append({"severity": severity, "message": message})
	if _logs.size() > 300: _logs.pop_front()
	_render()

func clear_log() -> void:
	_capture_legacy()
	_legacy_text = ""
	_logs.clear()
	_render()

func _capture_legacy() -> void:
	if not _rendered:
		_legacy_text = output_label.get_parsed_text()
		_rendered = true

func _render() -> void:
	_capture_legacy()
	output_label.clear()
	var errors := 0
	var warnings := 0
	for entry in _diagnostics:
		if entry.get("severity", "error") == "error": errors += 1
		elif entry.get("severity") == "warning": warnings += 1
	_summary.text = "%d 错误 · %d 警告" % [errors, warnings]
	_summary.add_theme_color_override("font_color", COLORS.error if errors > 0 else EditorStyle.TEXT_DIM)
	if $Tools/Info.button_pressed and not _legacy_text.is_empty():
		output_label.add_text(_legacy_text)
		if not _legacy_text.ends_with("\n"): output_label.newline()
	for entry in _logs: _append_entry(entry, false)
	if not _diagnostics.is_empty():
		output_label.push_color(EditorStyle.TEXT_DIM)
		output_label.add_text("── 当前诊断 ──\n")
		output_label.pop()
	for entry in _diagnostics: _append_entry(entry, true)
	if _legacy_text.is_empty() and _logs.is_empty() and _diagnostics.is_empty():
		output_label.push_color(EditorStyle.TEXT_DIM)
		output_label.add_text("没有输出。文本校验、项目保存与文件读取的结果将在这里显示。")
		output_label.pop()

func _append_entry(entry: Dictionary, clickable: bool) -> void:
	var severity := str(entry.get("severity", "error" if clickable else "info"))
	var filter: Button = $Tools/Error if severity == "error" else ($Tools/Warning if severity == "warning" else $Tools/Info)
	if not filter.button_pressed: return
	var label := "错误" if severity == "error" else ("警告" if severity == "warning" else "信息")
	var code := str(entry.get("code", ""))
	var message := str(entry.get("message", ""))
	var file := str(entry.get("file", ""))
	var line := int(entry.get("line", 0))
	var location := file + (":%d" % line if line > 0 else "")
	if location.is_empty(): location = str(entry.get("node_id", ""))
	output_label.push_color(COLORS.get(severity, COLORS.info))
	if clickable: output_label.push_meta(entry)
	output_label.add_text("[%s%s] %s" % [label, " · " + code if not code.is_empty() else "", message])
	if not location.is_empty(): output_label.add_text("  —  " + location)
	if clickable: output_label.pop()
	output_label.pop()
	output_label.newline()
