## The center retains a shared canvas for 2D and Analyse, and a panel for Script.
@tool
class_name ViewportWorkspace
extends VBoxContainer

signal info_requested
signal workspace_mode_changed

enum Mode { CANVAS, SCRIPT, ANALYSE }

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
var _mode := Mode.CANVAS
var _context: EditorContext
var _terrain_return_index := 2
var _terrain_return_collapsed := false

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	map_tabs.tab_selected.connect(_on_map_tab_selected)
	map_tabs.tab_button_pressed.connect(func(index: int) -> void:
		if index == _context.documents.find(_context.active):
			info_requested.emit())
	%FocusButton.pressed.connect(func() -> void: _context.actions.trigger(&"view.focus_mode"))
	bottom_dock.collapsed_changed.connect(_on_bottom_collapsed)

func bind(context: EditorContext) -> void:
	_context = context
	context.project_changed.connect(_update_tabs)
	context.documents_changed.connect(_update_tabs)
	context.simulation_changed.connect(_update_tabs)
	context.active_document_changed.connect(_update_tabs)
	context.source_requested.connect(func(_line: int) -> void: show_script())
	context.output_requested.connect(show_output)
	context.selection_changed.connect(func(_id: String) -> void: _terrain_context())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _terrain_context())
	_update_tabs()

func _update_tabs() -> void:
	map_tabs.set_block_signals(true)
	map_tabs.clear_tabs()
	map_tabs.deselect_enabled = _context.active == null
	for session in _context.documents:
		var index := map_tabs.tab_count
		map_tabs.add_tab(session.display_name() + (" (*)" if session.is_dirty() else ""), MAP_ICON)
		map_tabs.set_tab_icon_max_width(index, 16)
		var tooltip := session.display_name()
		if not session.is_broken():
			var size := session.document.grid_size()
			tooltip += UiText.t("\n%d × %d - %s m per cell") % [size.x, size.y, session.document.node("grid").props.cell_m]
		map_tabs.set_tab_tooltip(index, tooltip)
		if session == _context.active: map_tabs.set_tab_button_icon(index, INFO_ICON)
	map_tabs.add_tab("+")
	map_tabs.set_tab_tooltip(_context.documents.size(), UiText.t("New Map"))
	map_tabs.set_tab_disabled(_context.documents.size(), _context.project_root.is_empty() or not _context.actions.is_enabled(&"map.new"))
	map_tabs.current_tab = _context.documents.find(_context.active)
	map_tabs.set_block_signals(false)
	if _context.active != null: map_tabs.ensure_tab_visible(map_tabs.current_tab)
	$SceneHeader/HBox/ScenePath.visible = _context.documents.is_empty()
	if _context.active == null or (is_analyse_active() and not can_analyse()): show_2d()

func _on_map_tab_selected(index: int) -> void:
	if index == _context.documents.size():
		map_tabs.set_block_signals(true)
		map_tabs.current_tab = _context.documents.find(_context.active)
		map_tabs.set_block_signals(false)
		_context.actions.trigger(&"map.new")
	else: _context.activate(_context.documents[index])

func set_distraction_free(enabled: bool) -> void:
	bottom_dock.visible = not enabled

func _terrain_context() -> void:
	var terrain_index := bottom_dock.get_page_index(terrain_panel)
	var node := _context.selected_node()
	var active := node != null and node.type == &"terrain"
	if not active:
		var restore_page := terrain_index >= 0 and bottom_dock.current_index == terrain_index
		bottom_dock.set_page_enabled(terrain_panel, false)
		if restore_page:
			bottom_dock.set_current_index(_terrain_return_index)
			bottom_dock.set_collapsed(_terrain_return_collapsed)
		return
	if terrain_index < 0 or bottom_dock.current_index != terrain_index:
		_terrain_return_index = bottom_dock.current_index
		_terrain_return_collapsed = bottom_dock.collapsed
	bottom_dock.set_page_enabled(terrain_panel, true)
	bottom_dock.set_current_index(bottom_dock.get_page_index(terrain_panel))

func show_script() -> void:
	_context.cancel_placement()
	if not is_script_active(): map_view.cancel_gestures()
	_set_mode(Mode.SCRIPT)
	script_panel.editor.grab_focus()

func show_2d() -> void:
	_set_mode(Mode.CANVAS)

func show_analyse() -> void:
	if can_analyse():
		_context.commit_pending_requested.emit()
		_set_mode(Mode.ANALYSE)

func can_analyse() -> bool:
	return _context.active != null and not _context.active.is_broken() and _context.simulation == null

func _set_mode(mode: Mode) -> void:
	if _mode == mode: return
	if is_script_active():
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and script_panel.is_ancestor_of(focus): focus.release_focus()
	_mode = mode
	script_panel.visible = is_script_active()
	_canvas_workspace.visible = not is_script_active()
	workspace_mode_changed.emit()
	_update_tabs()

func is_2d_active() -> bool:
	return _mode == Mode.CANVAS

func is_script_active() -> bool:
	return _mode == Mode.SCRIPT

func is_analyse_active() -> bool:
	return _mode == Mode.ANALYSE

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
