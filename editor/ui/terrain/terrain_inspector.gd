## Inspector for a node/kind binding, with stable controls during live cell editing.
class_name TerrainInspector
extends VBoxContainer

signal property_changed(property: String, value: Variant)
signal name_submitted(value: String)
@onready var name_edit: LineEdit = $Name/Value
@onready var cells_header: Button = $Cells/Header
@onready var cells_list: ItemList = $Cells/Body/List
@onready var visible_check: CheckBox = $Visibility/Body/Visible/Value
@onready var transparency: SpinBox = $Visibility/Body/Transparency/Value
@onready var color_edit: RGBColorEditor = $Visibility/Body/Color/Value
@onready var layer_edit: CollisionMaskEditor = $Collision/Body/Layer/Value
@onready var mask_edit: CollisionMaskEditor = $Collision/Body/Mask/Value
@onready var priority: SpinBox = $Collision/Body/Priority/Value
@onready var destroy_check: CheckBox = $Destroy/Body/CanBeDestroyed/Value
@onready var destroy_timecost: SpinBox = $Destroy/Body/Timecost/Value
@onready var event_trigger: Button = $Destroy/Body/EventTrigger/Value
@onready var trigger_menu: PopupMenu = $Destroy/Body/EventTrigger/Value/Menu
@onready var empty_trigger_menu: PopupPanel = $Destroy/Body/EventTrigger/Value/EmptyMenu
var preset_id := ""
var _map := {}
var _item := {}
var _key := ""
var _revision := -1
var _dimensions := Vector2i(-1, -1)
var _cells: Array = []
var _list_dirty := true
var _query := ""

func _ready() -> void:
	for section in [$Cells, $Visibility, $Collision, $Destroy]:
		section.get_node("Header").toggled.connect(func(_on: bool) -> void:
			_fold(section)
			if section == $Cells: _refresh_cell_list())
		_fold(section)
	name_edit.text_submitted.connect(func(_text: String) -> void: _submit_name())
	name_edit.focus_exited.connect(_submit_name)
	visible_check.toggled.connect(func(on: bool) -> void: property_changed.emit("visible", on))
	transparency.value_changed.connect(func(value: float) -> void: property_changed.emit("opacity", 1.0 - value / 100.0))
	color_edit.color_changed.connect(func(color: Color) -> void: property_changed.emit("color", color))
	layer_edit.value_changed.connect(func(value: int) -> void: property_changed.emit("collision_layer", value))
	mask_edit.value_changed.connect(func(value: int) -> void: property_changed.emit("collision_mask", value))
	priority.value_changed.connect(func(value: float) -> void: property_changed.emit("priority", value))
	destroy_check.toggled.connect(func(on: bool) -> void: property_changed.emit("can_be_destroyed", on))
	destroy_timecost.value_changed.connect(func(value: float) -> void: property_changed.emit("destroy_timecost", int(value)))
	event_trigger.pressed.connect(_show_trigger_menu)
	trigger_menu.id_pressed.connect(_select_trigger)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): _dismiss_trigger_menu())

func bind(m: Dictionary, key: String) -> void:
	var item := MapLayers.find_item(m, key)
	var kind := str(item.get("terrain_preset", ""))
	var changed := not is_same(m, _map) or key != _key or kind != preset_id
	if changed:
		color_edit.popup.hide()
		_dismiss_trigger_menu()
		_revision = -1
	_map = m
	_item = item
	_key = key
	preset_id = kind
	if changed or not name_edit.has_focus():
		name_edit.text = str(item.get("name", "terrain"))
	$Binding/Content/Kind.text = kind if not kind.is_empty() else "未加载地形"
	$Binding.tooltip_text = "%s + %s" % [str(item.id), kind if not kind.is_empty() else "未加载地形"]
	$NoKind.visible = kind.is_empty()
	var attributes := TerrainRegion.attributes(item)
	var loaded := not attributes.is_empty()
	visible_check.disabled = not loaded
	transparency.editable = loaded
	color_edit.disabled = not loaded
	layer_edit.set_editable(loaded)
	mask_edit.set_editable(loaded)
	priority.editable = loaded
	destroy_check.disabled = not loaded
	destroy_timecost.editable = loaded
	event_trigger.disabled = not loaded
	visible_check.set_pressed_no_signal(bool(attributes.get("visible", MapLayers.is_local_visible(m, key))))
	transparency.set_value_no_signal((1.0 - float(attributes.get("opacity", 1))) * 100.0)
	color_edit.set_color(attributes.get("color", Color.WHITE))
	layer_edit.set_value(int(attributes.get("collision_layer", 1)))
	mask_edit.set_value(int(attributes.get("collision_mask", 1)))
	priority.set_value_no_signal(float(attributes.get("priority", 1)))
	destroy_check.set_pressed_no_signal(bool(attributes.get("can_be_destroyed", false)))
	destroy_timecost.set_value_no_signal(int(attributes.get("destroy_timecost", 5)))
	var trigger_id := str(attributes.get("destroy_event_trigger", ""))
	var trigger := MapLayers.find_item(m, "item:" + trigger_id)
	event_trigger.text = str(trigger.get("name", "引用已失效")) if not trigger_id.is_empty() else "<空>"
	event_trigger.tooltip_text = event_trigger.text if not trigger_id.is_empty() else "点击箭头选择当前地图中的 eventTrigger"
	var dimensions := Vector2i(m.w, m.h)
	var revision := int(item.get("terrain_revision", 0))
	if revision != _revision or dimensions != _dimensions:
		_revision = revision
		_dimensions = dimensions
		_cells = TerrainRegion.visible_cells(item, m).keys()
		_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		cells_header.text = "选中单元格 (%d)" % _cells.size()
		_list_dirty = true
	_refresh_cell_list()
	filter_properties(_query)

func clear_context() -> void:
	_map = {}
	_item = {}
	_key = ""
	preset_id = ""
	color_edit.popup.hide()
	_dismiss_trigger_menu()

func filter_properties(query: String) -> void:
	_query = query
	for section in [$Name, $Cells, $Visibility, $Collision, $Destroy]:
		section.visible = query.is_empty() or query in str(section.get_meta("title", "")).to_lower()
		if section.has_node("Header"): _fold(section)
	_refresh_cell_list()

func _fold(section: Control) -> void:
	var header: Button = section.get_node("Header")
	var expanded := header.button_pressed or not _query.is_empty()
	section.get_node("Body").visible = expanded
	header.icon = EIcons.tex("chevron_down" if expanded else "chevron_right", 14)
	if section == $Destroy and not section.get_node("Body").is_visible_in_tree(): _dismiss_trigger_menu()

func _dismiss_trigger_menu() -> void:
	trigger_menu.hide()
	trigger_menu.clear()
	empty_trigger_menu.hide()

func _show_trigger_menu() -> void:
	if event_trigger.disabled: return
	_dismiss_trigger_menu()
	var selected := str(TerrainRegion.attributes(_item).get("destroy_event_trigger", ""))
	for trigger in MapLayers.items(_map, "trigger"):
		if trigger.get("type") != "eventTrigger": continue
		var index := trigger_menu.item_count
		trigger_menu.add_check_item(str(trigger.get("name", trigger.id)), index)
		trigger_menu.set_item_metadata(index, str(trigger.id))
		trigger_menu.set_item_checked(index, selected == str(trigger.id))
	if not selected.is_empty():
		trigger_menu.add_separator()
		trigger_menu.add_item("清除引用", trigger_menu.item_count)
		trigger_menu.set_item_metadata(trigger_menu.item_count - 1, "")
	# PopupMenu collapses an empty list to its borders; keep an empty panel usable.
	var popup: Popup = trigger_menu
	if trigger_menu.item_count == 0:
		empty_trigger_menu.get_node("Content").custom_minimum_size = Vector2(maxf(1, event_trigger.size.x - 12), 20)
		popup = empty_trigger_menu
	popup.reset_size()
	var transform := event_trigger.get_global_transform_with_canvas() if popup.is_embedded() else event_trigger.get_screen_transform()
	popup.position = Vector2i(transform * Vector2(0, event_trigger.size.y + 2))
	popup.popup()

func _select_trigger(id: int) -> void:
	var index := trigger_menu.get_item_index(id)
	if index < 0 or event_trigger.disabled: return
	var reference := str(trigger_menu.get_item_metadata(index))
	trigger_menu.hide()
	property_changed.emit("destroy_event_trigger", reference)

func _refresh_cell_list() -> void:
	if not _list_dirty or not $Cells/Body.visible or not $Cells.visible: return
	cells_list.clear()
	for cell: Vector2i in _cells:
		cells_list.add_item("<%d, %d>" % [cell.x, cell.y])
	cells_list.visible = not _cells.is_empty()
	$Cells/Body/Empty.visible = _cells.is_empty()
	_list_dirty = false

func _submit_name() -> void:
	if not _item.is_empty() and name_edit.text != str(_item.name):
		name_submitted.emit(name_edit.text)
