class_name InspectorPropertyGroup extends VBoxContainer

@onready var header: Button = $Header
@onready var body: VBoxContainer = $Body

func _ready() -> void:
	header.toggled.connect(func(expanded: bool) -> void:
		body.visible = expanded
		header.icon = EIcons.tex("chevron_down" if expanded else "chevron_right", 12))

func set_title(title: String) -> void:
	header.text = title
	header.set_pressed_no_signal(title != "destory")
	body.visible = header.button_pressed
	header.icon = EIcons.tex("chevron_down" if header.button_pressed else "chevron_right", 12)
