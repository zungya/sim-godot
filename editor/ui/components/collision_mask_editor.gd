## Godot-style 32-bit selector. It edits data without applying collision rules.
class_name CollisionMaskEditor
extends VBoxContainer

signal value_changed(value: int)
var value := 1
var buttons: Array[Button] = []
var editable := true

func _ready() -> void:
	for block in 4:
		var grid: GridContainer = get_node("First" if block < 2 else "More").get_child(block % 2)
		for index in 8:
			var bit := block * 8 + index
			var button := Button.new()
			button.name = "Bit%d" % (bit + 1)
			button.text = str(bit + 1)
			button.tooltip_text = UiText.t("Bit %d") % (bit + 1)
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.custom_minimum_size = Vector2(24, 25)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", 12)
			button.add_theme_stylebox_override("normal", _style(Color("293748")))
			button.add_theme_stylebox_override("hover", _style(Color("354963")))
			var selected_style := _style(Color("456f9d"))
			button.add_theme_stylebox_override("pressed", selected_style)
			button.add_theme_stylebox_override("hover_pressed", selected_style)
			button.add_theme_color_override("font_hover_pressed_color", get_theme_color("font_pressed_color", "Button"))
			button.toggled.connect(func(on: bool) -> void:
				value = (value | (1 << bit)) if on else (value & ~(1 << bit))
				value_changed.emit(value))
			grid.add_child(button)
			buttons.append(button)
	$Expand.toggled.connect(func(on: bool) -> void:
		$More.visible = on
		$Expand.icon = EIcons.tex("chevron_down" if on else "chevron_right", 12)
		$Expand.text = "17–32" if not on else UiText.t("Hide 17-32"))
	set_value(value)

func _style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(1)
	return style

func set_value(next: int) -> void:
	value = next
	for bit in buttons.size():
		buttons[bit].set_pressed_no_signal(bool(value & (1 << bit)))

func set_editable(on: bool) -> void:
	editable = on
	for button in buttons:
		button.disabled = not on
	$Expand.disabled = not on
