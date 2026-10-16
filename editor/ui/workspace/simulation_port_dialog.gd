class_name SimulationPortDialog extends ConfirmationDialog
@onready var port_edit: LineEdit = $Form/Port
@onready var message_label: Label = $Form/Message
var _context: EditorContext

func _ready() -> void:
	confirmed.connect(_apply)
	port_edit.text_submitted.connect(func(_text: String) -> void: _apply())
	close_requested.connect(hide)

func begin(context: EditorContext) -> void:
	_context = context
	port_edit.text = str(context.simulation_port)
	message_label.text = "只监听本机 127.0.0.1；设置保存在本机，不写入项目。"
	popup_centered(Vector2i(440, 180))
	port_edit.grab_focus()
	port_edit.select_all()

func _apply() -> void:
	var parsed := StrictJson.parse(port_edit.text)
	if not parsed.ok or typeof(parsed.value) != TYPE_INT or parsed.value < 1 or parsed.value > 65535:
		message_label.text = "端口必须是 1–65535 的整数。"
		return
	var message := _context.set_simulation_port(parsed.value)
	if message.is_empty(): hide()
	else: message_label.text = message
