## A shared reference picker; navigation remains available during simulation.
class_name NodeReferenceEditor extends HBoxContainer

signal value_changed(id: String)
signal reference_requested(id: String)
signal create_requested(type: StringName)
@onready var button: Button = $Choose
@onready var menu: PopupMenu = $Choose/Menu
@onready var go_button: Button = $Go
var _document: SceneDocument
var _spec: PropertySpec
var _value := ""
var _creation := false

func _ready() -> void:
	button.pressed.connect(show_menu)
	go_button.pressed.connect(func() -> void: reference_requested.emit(_value))
	menu.index_pressed.connect(func(index: int) -> void:
		var item: Dictionary = menu.get_item_metadata(index)
		if item.has("create"): create_requested.emit(item.create)
		else: value_changed.emit(item.id))

func bind_value(document: SceneDocument, spec: PropertySpec, value: String, enabled: bool, creation := false) -> void:
	close_popup()
	_document = document
	_spec = spec
	_value = value
	_creation = creation
	button.text = UiText.t("<empty>") if value.is_empty() else document.node(value).props.name
	button.disabled = not enabled
	go_button.disabled = value.is_empty()
	if not enabled: menu.hide()

static func targets(document: SceneDocument, spec: PropertySpec) -> PackedStringArray:
	var result := PackedStringArray()
	for id in document.ids():
		var node := document.node(id)
		if node.type in spec.targets and (not spec.loaded or not node.props.kind.is_empty()): result.append(id)
	return result

func show_menu() -> void:
	menu.clear()
	if not _spec.required:
		menu.add_radio_check_item(UiText.t("<clear>"))
		menu.set_item_metadata(0, {"id": ""})
		menu.set_item_checked(0, _value.is_empty())
	for id in targets(_document, _spec):
		menu.add_radio_check_item(_document.node(id).props.name)
		menu.set_item_metadata(menu.item_count - 1, {"id": id})
		menu.set_item_checked(menu.item_count - 1, _value == id)
	if _creation:
		for type in NodeTypes.signal_types():
			if type not in _spec.targets: continue
			var reason := SceneRules.creation_error(_document, StringName(type))
			menu.add_item(UiText.t("New ") + NodeTypes.item_label(StringName(type)))
			menu.set_item_metadata(menu.item_count - 1, {"create": StringName(type)})
			menu.set_item_disabled(menu.item_count - 1, not reason.is_empty())
			menu.set_item_tooltip(menu.item_count - 1, reason)
	menu.reset_size()
	var transform := button.get_global_transform_with_canvas() if menu.is_embedded() else button.get_screen_transform()
	menu.position = Vector2i(transform * Vector2(0, button.size.y))
	menu.popup()

func close_popup() -> void:
	menu.hide()
	menu.clear()
