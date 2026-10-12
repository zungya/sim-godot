## Menu entries, icons and window preset popups are authored in the scene.
class_name MenuBarPanel
extends PanelContainer
signal help_requested
signal grid_toggled(on: bool)
signal coords_toggled(on: bool)
signal fullscreen_toggled
signal window_mode_requested(mode: int)
signal window_size_requested(size: Vector2i)
signal project_manager_requested
signal save_project_requested
signal discard_project_requested
signal quit_requested
signal new_map_requested
signal script_requested
signal canvas_requested
const WINDOW_PRESETS := [Vector2i(1280, 720), Vector2i(1440, 900), Vector2i(1024, 768), Vector2i(1680, 720)]
@onready var file_menu: PopupMenu = $HBox/Menus/Scene
@onready var project_menu: PopupMenu = $HBox/Menus/Project
@onready var edit_menu: PopupMenu = $HBox/Menus/Edit
@onready var view_menu: PopupMenu = $HBox/Menus/View
@onready var run_menu: PopupMenu = $HBox/Menus/Run
@onready var help_menu: PopupMenu = $HBox/Menus/Help
@onready var edit_tab: Button = $HBox/WorkspaceBox/EditTab
@onready var script_tab: Button = $HBox/WorkspaceBox/ScriptTab
@onready var _window_menu: PopupMenu = $HBox/Menus/View/WindowMode
@onready var _size_menu: PopupMenu = $HBox/Menus/View/WindowSize

func _ready() -> void:
	project_menu.id_pressed.connect(func(id: int) -> void:
		if id == 1:
			save_project_requested.emit()
		elif id == 2:
			project_manager_requested.emit()
		elif id == 3:
			discard_project_requested.emit())
	file_menu.id_pressed.connect(func(id: int) -> void:
		if id == 1:
			new_map_requested.emit()
		elif id == 3:
			save_project_requested.emit()
		elif id == 9:
			quit_requested.emit())
	var popup := view_menu
	popup.set_item_submenu_node(popup.get_item_index(4), _window_menu)
	popup.set_item_submenu_node(popup.get_item_index(5), _size_menu)
	popup.id_pressed.connect(_on_view_item)
	popup.about_to_popup.connect(func() -> void: set_window_mode(get_window().mode))
	_window_menu.id_pressed.connect(func(mode: int) -> void: window_mode_requested.emit(mode))
	_size_menu.id_pressed.connect(func(i: int) -> void: window_size_requested.emit(WINDOW_PRESETS[i]))
	help_menu.id_pressed.connect(func(_id: int) -> void: help_requested.emit())
	edit_tab.pressed.connect(func() -> void: canvas_requested.emit())
	script_tab.pressed.connect(func() -> void: script_requested.emit())
	# Register native menu shortcuts and synchronize checked state.
	var primary_modifier := KEY_MASK_META if OS.get_name() == "macOS" else KEY_MASK_CTRL
	for binding in [[project_menu,1,primary_modifier | KEY_S], [file_menu,1,primary_modifier | KEY_N], [file_menu,2,primary_modifier | KEY_O],
		[file_menu,3,primary_modifier | KEY_S], [file_menu,5,primary_modifier | KEY_E], [file_menu,9,primary_modifier | KEY_Q],
		[edit_menu,1,primary_modifier | KEY_Z], [edit_menu,2,primary_modifier | KEY_MASK_SHIFT | KEY_Z],
		[edit_menu,3,KEY_DELETE], [view_menu,1,KEY_G], [view_menu,2,KEY_C], [view_menu,3,KEY_F11], [run_menu,1,KEY_F5]]:
		var p: PopupMenu = binding[0]
		p.set_item_accelerator(p.get_item_index(binding[1]), binding[2])
	set_window_mode(get_window().mode)

func _on_view_item(id: int) -> void:
	var p := view_menu
	if id == 1:
		grid_toggled.emit(not p.is_item_checked(0))
	elif id == 2:
		coords_toggled.emit(not p.is_item_checked(1))
	elif id == 3:
		fullscreen_toggled.emit()

func set_view_checks(grid: bool, coords: bool) -> void:
	var p := view_menu
	p.set_item_checked(0, grid)
	p.set_item_checked(1, coords)

func set_map_active(active: bool) -> void:
	script_tab.disabled = not active
	for id in [1, 2]:
		view_menu.set_item_disabled(view_menu.get_item_index(id), not active)

func set_workspace_mode(script_active: bool) -> void:
	edit_tab.set_pressed_no_signal(not script_active)
	script_tab.set_pressed_no_signal(script_active)
	# Plain letters belong to the text editor while Script is active.
	view_menu.set_item_accelerator(view_menu.get_item_index(1), 0 if script_active else KEY_G)
	view_menu.set_item_accelerator(view_menu.get_item_index(2), 0 if script_active else KEY_C)

func set_project_active(active: bool) -> void:
	for id in [1, 3]:
		file_menu.set_item_disabled(file_menu.get_item_index(id), not active)
	for i in project_menu.item_count:
		if not project_menu.is_item_separator(i):
			project_menu.set_item_disabled(i, not active)

func set_window_mode(mode: int) -> void:
	var fullscreen := mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	var p := view_menu
	p.set_item_checked(p.get_item_index(3), fullscreen)
	for i in _window_menu.item_count:
		_window_menu.set_item_checked(i, _window_menu.get_item_id(i) == (Window.MODE_FULLSCREEN if fullscreen else mode))
