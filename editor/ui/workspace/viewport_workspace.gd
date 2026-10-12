## The center switches between a retained canvas and node text; the bottom dock is independent.
@tool
class_name ViewportWorkspace
extends VBoxContainer

signal focus_requested
signal info_requested
signal new_map_requested
signal map_selected(index: int)
signal workspace_mode_changed(script_active: bool)

@onready var toolbar: ToolbarPanel = %Toolbar
@onready var map_view: MapView = %MapView
@onready var bottom_dock: DockTabs = %BottomDock
@onready var map_overview: MapOverviewPanel = bottom_dock.get_node("%MapOverviewPanel")
@onready var validation_panel: ValidationPanel = bottom_dock.get_node("%ValidationPanel")
@onready var output_panel: OutputPanel = bottom_dock.get_node("%OutputPanel")
@onready var output_label: RichTextLabel = output_panel.get_node("OutputPage")
@onready var script_panel: NodeScriptPanel = %NodeScriptPanel
@onready var terrain_panel: TerrainPanel = bottom_dock.get_node("%TerrainPanel")
@onready var map_tabs: TabBar = %MapTabs
@onready var _viewport_split: VSplitContainer = %ViewportSplit
@onready var _canvas_workspace: Control = %CanvasWorkspace
const MAP_ICON = preload("res://editor/ui/icons/file_scene.svg")
const INFO_ICON = preload("res://editor/ui/icons/help.svg")
var _bottom_height := 174.0
var _script_active := false
var _map_count := 0
var _current_map := -1
var _project_active := false
var _terrain_return_index := 2
var _terrain_return_collapsed := false

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	map_tabs.tab_selected.connect(_on_map_tab_selected)
	map_tabs.tab_button_pressed.connect(func(index: int) -> void:
		if index == _current_map:
			info_requested.emit())
	%FocusButton.pressed.connect(func() -> void: focus_requested.emit())
	bottom_dock.collapsed_changed.connect(_on_bottom_collapsed)

func set_maps(maps: Array[Dictionary], states: Array[Dictionary], current: int) -> void:
	_map_count = maps.size()
	_current_map = current
	map_tabs.set_block_signals(true)
	map_tabs.clear_tabs()
	map_tabs.deselect_enabled = maps.is_empty()
	for index in maps.size():
		map_tabs.add_tab(_tab_title(maps[index], states[index].get("dirty", false)), MAP_ICON)
		map_tabs.set_tab_icon_max_width(index, 16)
		update_map_details(index, maps[index])
		if index == current:
			map_tabs.set_tab_button_icon(index, INFO_ICON)
	map_tabs.add_tab("+")
	map_tabs.set_tab_tooltip(_map_count, "创建新地图")
	map_tabs.set_tab_disabled(_map_count, not _project_active)
	map_tabs.current_tab = current
	map_tabs.set_block_signals(false)
	if current >= 0:
		map_tabs.ensure_tab_visible(current)
	$SceneHeader/HBox/ScenePath.visible = maps.is_empty()
	if maps.is_empty():
		show_2d()

func set_project_active(active: bool) -> void:
	_project_active = active
	if map_tabs.tab_count > _map_count:
		map_tabs.set_tab_disabled(_map_count, not active)

func set_dirty(index: int, map_name: String, value: bool) -> void:
	if index >= 0 and index < _map_count:
		map_tabs.set_tab_title(index, map_name + (" (*)" if value else ""))

func update_map_details(index: int, m: Dictionary) -> void:
	if index >= 0 and index < _map_count:
		map_tabs.set_tab_tooltip(index, "%s\n%d × %d · 每格 %s m" % [m.name, m.w, m.h, str(m.cell_m)])

func _tab_title(m: Dictionary, dirty: bool) -> String:
	return str(m.get("name", "Untitled map")) + (" (*)" if dirty else "")

func _on_map_tab_selected(index: int) -> void:
	if index == _map_count:
		# The + tab is an action; it never replaces the current map selection.
		map_tabs.set_block_signals(true)
		map_tabs.current_tab = _current_map
		map_tabs.set_block_signals(false)
		if _project_active:
			new_map_requested.emit()
	elif index >= 0 and index != _current_map:
		map_selected.emit(index)

func set_distraction_free(enabled: bool) -> void:
	bottom_dock.visible = not enabled

func set_terrain_context(state: Dictionary, node_id: String) -> void:
	var terrain_index := bottom_dock.get_page_index(terrain_panel)
	if node_id.is_empty():
		var restore_page := terrain_index >= 0 and bottom_dock.current_index == terrain_index
		bottom_dock.set_page_enabled(terrain_panel, false)
		terrain_panel.set_context({}, "")
		if restore_page:
			bottom_dock.set_current_index(_terrain_return_index)
			bottom_dock.set_collapsed(_terrain_return_collapsed)
		return
	if terrain_panel.node_id == node_id and is_same(terrain_panel.selection_state, state):
		return
	if terrain_index < 0 or bottom_dock.current_index != terrain_index:
		_terrain_return_index = bottom_dock.current_index
		_terrain_return_collapsed = bottom_dock.collapsed
	terrain_panel.set_context(state, node_id)
	bottom_dock.set_page_enabled(terrain_panel, true)
	bottom_dock.set_current_index(bottom_dock.get_page_index(terrain_panel))

func show_script() -> void:
	if not _script_active:
		map_view.cancel_gestures()
	_script_active = true
	_canvas_workspace.hide()
	script_panel.show()
	workspace_mode_changed.emit(true)
	script_panel.editor.grab_focus()

func show_2d() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and script_panel.is_ancestor_of(focus):
		focus.release_focus()
	_script_active = false
	script_panel.hide()
	_canvas_workspace.show()
	workspace_mode_changed.emit(false)

func is_script_active() -> bool:
	return _script_active

func show_output() -> void:
	bottom_dock.set_current_index(bottom_dock.get_page_index(output_panel))

func _on_bottom_collapsed(collapsed: bool) -> void:
	if collapsed:
		_bottom_height = bottom_dock.size.y
		bottom_dock.custom_minimum_size.y = 32
		_viewport_split.split_offset = -32
	else:
		bottom_dock.custom_minimum_size.y = 154
		_viewport_split.split_offset = -int(_bottom_height)
