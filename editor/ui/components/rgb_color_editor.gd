## Compact RGB popup; alpha is edited separately in the inspector.
class_name RGBColorEditor
extends Button

signal color_changed(color: Color)
signal editing_finished
var color := Color.WHITE
@onready var popup: PopupPanel = $Picker
var sliders: Array[HSlider] = []
var inputs: Array[SpinBox] = []

func _ready() -> void:
	for channel in ["R", "G", "B"]:
		var row := popup.get_node("Content/" + channel)
		sliders.append(row.get_node("Slider"))
		inputs.append(row.get_node("Value"))
	for channel in 3:
		sliders[channel].value_changed.connect(func(value: float) -> void: _edit_channel(channel, value))
		inputs[channel].value_changed.connect(func(value: float) -> void: _edit_channel(channel, value))
	for slider in sliders: slider.drag_ended.connect(func(_changed: bool) -> void: editing_finished.emit())
	for input in inputs:
		input.get_line_edit().text_submitted.connect(func(_text: String) -> void: editing_finished.emit())
		input.get_line_edit().focus_exited.connect(func() -> void: editing_finished.emit())
	popup.popup_hide.connect(func() -> void: editing_finished.emit())
	pressed.connect(_show_picker)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): popup.hide())
	set_color(color)

func set_color(next: Color) -> void:
	color = Color(next.r, next.g, next.b, 1)
	$Swatch.color = color
	popup.get_node("Content/Preview/Swatch").color = color
	popup.get_node("Content/Preview/Hex").text = "#" + color.to_html(false).to_upper()
	for channel in inputs.size():
		var value := roundf(color[channel] * 255.0)
		sliders[channel].set_value_no_signal(value)
		if not is_equal_approx(inputs[channel].value, value):
			inputs[channel].set_value_no_signal(value)
	tooltip_text = UiText.t("RGB %d, %d, %d - Click to change color") % [roundi(color.r * 255), roundi(color.g * 255), roundi(color.b * 255)]

func _edit_channel(channel: int, value: float) -> void:
	var next := color
	next[channel] = value / 255.0
	set_color(next)
	color_changed.emit(color)

func _show_picker() -> void:
	if disabled: return
	popup.reset_size()
	var transform := get_global_transform_with_canvas() if popup.is_embedded() else get_screen_transform()
	var point := transform * Vector2(size.x, size.y + 4)
	popup.position = Vector2i(point) - Vector2i(popup.size.x, 0)
	popup.popup()
