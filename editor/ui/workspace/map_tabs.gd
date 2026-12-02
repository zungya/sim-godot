## Browser-style document tabs. Rows retain identity; scrolling never owns selection.
class_name MapTabs extends Control
signal tab_selected(index: int)
signal tab_button_pressed(index: int)
signal create_requested
const TAB := preload("res://editor/ui/workspace/map_tab.tscn")
const MAX_WIDTH := 200
const MIN_WIDTH := 96
const BUTTON_WIDTH := 28
var tab_count: int:
	get: return _rows.size()
var current_tab := -1
var tab_width := MAX_WIDTH
var _rows: Array[MapTab] = []
@onready var scroll: ScrollContainer = $Scroll
@onready var row: HBoxContainer = $Scroll/Row
@onready var add_button: Button = $Add
func _ready() -> void:
	add_button.pressed.connect(create_requested.emit)
	$Back.pressed.connect(func() -> void: scroll.scroll_horizontal -= tab_width)
	$Forward.pressed.connect(func() -> void: scroll.scroll_horizontal += tab_width)
	resized.connect(_layout)
	_layout()
func present(documents: Array[DocumentSession], active: DocumentSession, can_create: bool) -> void:
	var wanted: Array[MapTab] = []
	var previous := current_tab
	var old_active := "" if current_tab < 0 else _rows[current_tab].uid
	for session in documents:
		var tab: MapTab = null
		for candidate in _rows:
			if candidate.uid == session.uid: tab = candidate; break
		if tab == null:
			tab = TAB.instantiate()
			tab.uid = session.uid
			row.add_child(tab)
			tab.selected.connect(func() -> void: tab_selected.emit(_rows.find(tab)))
			tab.information_requested.connect(func() -> void: tab_button_pressed.emit(_rows.find(tab)))
		var hint := session.display_name()
		if not session.is_broken():
			var dimensions := session.document.grid_size()
			hint += UiText.t("\n%d × %d - %s m per cell") % [dimensions.x, dimensions.y, session.document.node("grid").props.cell_m]
		tab.present(session.display_name(), hint, session == active, session.is_dirty())
		wanted.append(tab)
		if row.get_child(wanted.size() - 1) != tab: row.move_child(tab, wanted.size() - 1)
	for tab in _rows:
		if tab not in wanted:
			row.remove_child(tab)
			tab.queue_free()
	var structural := _rows != wanted
	_rows = wanted
	current_tab = documents.find(active)
	add_button.disabled = not can_create
	if structural: _layout()
	if current_tab != previous or (active != null and active.uid != old_active) or structural: ensure_tab_visible.call_deferred(current_tab)
func _layout() -> void:
	var available := maxi(0, floori(size.x) - BUTTON_WIDTH)
	var overflow := tab_count * MIN_WIDTH > available
	$Back.visible = overflow
	$Forward.visible = overflow
	if overflow: available = maxi(0, available - BUTTON_WIDTH * 2)
	tab_width = clampi(available / maxi(1, tab_count), MIN_WIDTH, MAX_WIDTH)
	for tab in _rows:
		tab.custom_minimum_size.x = tab_width
		tab.size.x = tab_width
	var used := mini(tab_count * tab_width, available)
	scroll.position = Vector2(BUTTON_WIDTH if overflow else 0, 0)
	scroll.size = Vector2(used, size.y)
	add_button.position = Vector2(scroll.position.x + used + (BUTTON_WIDTH if overflow else 0), 0)
	add_button.size = Vector2(BUTTON_WIDTH, size.y)
	$Back.position = Vector2.ZERO
	$Back.size = Vector2(BUTTON_WIDTH, size.y)
	$Forward.position = Vector2(scroll.position.x + used, 0)
	$Forward.size = Vector2(BUTTON_WIDTH, size.y)
	ensure_tab_visible.call_deferred(current_tab)
func ensure_tab_visible(index: int) -> void:
	if index < 0 or index >= tab_count: return
	var start := index * tab_width
	if start < scroll.scroll_horizontal: scroll.scroll_horizontal = start
	elif start + tab_width > scroll.scroll_horizontal + scroll.size.x: scroll.scroll_horizontal = start + tab_width - int(scroll.size.x)
func get_tab_rect(index: int) -> Rect2:
	return Rect2(_rows[index].global_position - global_position, _rows[index].size)
func get_tab_title(index: int) -> String: return _rows[index].title.text
func get_tab_tooltip(index: int) -> String: return _rows[index].tooltip_text
func get_tab_button_icon(index: int) -> Texture2D: return _rows[index].information.icon if _rows[index].active else null
func tab_control(index: int) -> MapTab: return _rows[index]
func is_tab_dirty(index: int) -> bool: return _rows[index].dirty
