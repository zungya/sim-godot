## One retained, fixed-width map tab; its status slot never changes layout.
class_name MapTab extends PanelContainer
signal selected
signal information_requested
var uid := ""
var active := false
var dirty := false
@onready var title: Label = $Content/Title
@onready var information: Button = $Content/Status/Information
@onready var marker: Label = $Content/Status/Dirty
func _ready() -> void:
	information.pressed.connect(information_requested.emit)
	mouse_entered.connect(func() -> void: _style(true))
	mouse_exited.connect(func() -> void: _style(false))
func present(name: String, hint: String, is_active: bool, is_dirty: bool) -> void:
	title.text = name
	tooltip_text = hint
	active = is_active
	dirty = is_dirty
	information.visible = active
	marker.visible = dirty and not active
	_style(false)
func _style(hovered: bool) -> void:
	add_theme_stylebox_override("panel", get_theme_stylebox("selected" if active else "hover" if hovered else "normal"))
func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_SPACE]):
		selected.emit()
		accept_event()
