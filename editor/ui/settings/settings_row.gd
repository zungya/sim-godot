## One registered setting: text is saved on Enter, focus loss or a file choice; a rejection restores the stored value.
class_name SettingsRow extends VBoxContainer

signal browse_requested(row: SettingsRow)
const REJECTED_COLOR := Color(0.9, 0.7, 0.49, 1)
@onready var port_edit: LineEdit = $Port
@onready var path_edit: LineEdit = $Program/Path
@onready var browse_button: Button = $Program/Browse
@onready var message_label: Label = $Message
var category: StringName
var spec: SettingSpec
var _context: EditorContext
var _result := ""
var _rejected := false

func _ready() -> void:
	for edit: LineEdit in [port_edit, path_edit]:
		edit.text_submitted.connect(submit)
		edit.focus_exited.connect(func() -> void: submit(edit.text))
	browse_button.pressed.connect(func() -> void: browse_requested.emit(self))

func configure(context: EditorContext, p_category: StringName, setting: SettingSpec) -> void:
	_context = context
	category = p_category
	spec = setting
	$Title.text = spec.label
	$Hint.text = spec.hint
	port_edit.visible = spec.kind == &"port"
	$Program.visible = spec.kind == &"program"
	refresh()

func editor() -> LineEdit:
	return port_edit if spec.kind == &"port" else path_edit

func stored_text() -> String:
	return str(_context.settings.value(category, spec.key))

## Shows the stored value, the running lock and this row's last result; text still being typed is kept.
func refresh() -> void:
	var lock := _context.setting_lock(category, spec.key)
	if not editor().has_focus(): editor().text = stored_text()
	editor().editable = lock.is_empty()
	browse_button.disabled = not lock.is_empty()
	message_label.text = lock if not lock.is_empty() else _result
	message_label.visible = not message_label.text.is_empty()
	if _rejected and lock.is_empty(): message_label.add_theme_color_override("font_color", REJECTED_COLOR)
	else: message_label.remove_theme_color_override("font_color")

func clear_result() -> void:
	_result = ""
	_rejected = false
	refresh()

## Saves changed text at once; nothing is clamped, and a rejected value leaves the stored one in place.
func submit(text: String) -> void:
	if text == stored_text() or not editor().editable: return
	var parsed := spec.parse(text)
	var message: String = parsed.message if not parsed.ok else _context.set_setting(category, spec.key, parsed.value)
	_rejected = not message.is_empty()
	_result = message if _rejected else ("已保存：" + parsed.detail if not parsed.detail.is_empty() else "已保存。")
	editor().text = stored_text()
	refresh()
