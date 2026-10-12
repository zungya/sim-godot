## Workspace composition: project/maps, shared selection and cross-panel refresh.
## Terrain-specific interactions are delegated to the authored TerrainController.
class_name EditorWorkspace
extends Control

signal project_dirty_changed(dirty: bool)
signal discard_project_requested
signal reload_project_requested
@export var window_controller_path: NodePath = ^"WindowController"

@onready var menu_bar: MenuBarPanel = %TopBar
@onready var status_bar: StatusBarPanel = %StatusBar
@onready var left_dock: LeftDock = %LeftDock
@onready var viewport_workspace: ViewportWorkspace = %ViewportWorkspace
@onready var inspector_dock: DockTabs = %InspectorDock
@onready var window_controller: EditorWindowController = get_node(window_controller_path)
@onready var toolbar: ToolbarPanel = viewport_workspace.toolbar
@onready var map_view: MapView = viewport_workspace.map_view
@onready var bottom_dock: DockTabs = viewport_workspace.bottom_dock
@onready var tree_panel: SceneTreePanel = left_dock.tree_panel
@onready var fs_panel: FileSystemPanel = left_dock.filesystem_panel
@onready var map_overview: MapOverviewPanel = viewport_workspace.map_overview
@onready var inspector: InspectorPanel = inspector_dock.get_node("%InspectorPanel")
@onready var new_map_dialog: NewMapDialog = $NewMapDialog
@onready var grid_init_window: GridInitWindow = $GridInitWindow
@onready var grid_size_dialog: GridSizeDialog = $GridSizeDialog
@onready var delete_map_dialog: ConfirmationDialog = $DeleteMapDialog
@onready var terrain_controller: TerrainController = $TerrainController
@onready var scene_documents: SceneDocumentController = $SceneDocumentController
var _grid_target := {}
var _delete_target := {}
var _focus_mode := false
var _dirty := false
var project_path := ""
var maps: Array[Dictionary] = []
var current_map_index := -1
var _map_states: Array[Dictionary] = []

func _ready() -> void:
	RenderingServer.set_default_clear_color(EditorStyle.WINDOW)
	terrain_controller.setup(self)
	scene_documents.setup(self)
	_wire()
	clear_workspace()
	viewport_workspace.output_panel.log_message("Editor ready · No project or map open")

func clear_workspace() -> void:
	scene_documents.clear()
	new_map_dialog.dismiss()
	grid_init_window.cancel()
	project_path = ""
	fs_panel.set_project_root("")
	left_dock.resource_hint.text = "No project open."
	menu_bar.set_project_active(false)
	viewport_workspace.set_project_active(false)
	map_view.set_project_name("")
	status_bar.set_project_name("")
	set_map({})

func open_project(path: String) -> void:
	clear_workspace()
	if _focus_mode:
		toggle_focus_mode()
	left_dock.scene_dock.set_current_index(0)
	inspector_dock.set_current_index(0)
	bottom_dock.set_current_index(2)
	project_path = path
	fs_panel.set_project_root(path)
	left_dock.resource_hint.text = "Select a file in FileSystem to view its resource type and path."
	menu_bar.set_project_active(true)
	viewport_workspace.set_project_active(true)
	var project_name := path.get_file() if not path.get_file().is_empty() else path
	map_view.set_project_name(project_name)
	status_bar.set_project_name(project_name)
	status_bar.set_map_active(false)
	scene_documents.load_project(path)

func set_map(m: Dictionary) -> void:
	new_map_dialog.dismiss()
	grid_init_window.cancel()
	current_map_index = -1
	maps.clear()
	_map_states.clear()
	if not m.is_empty():
		SceneCodec.ensure_identity(m)
		maps.append(m)
		_map_states.append({"dirty": false})
	scene_documents.session.mark_saved(maps, scene_documents.session.node_paths, scene_documents.session.fingerprint)
	_activate_map(-1 if maps.is_empty() else 0)

func select_map(index: int) -> void:
	if index >= 0 and index < maps.size() and index != current_map_index:
		_activate_map(index)

func _activate_map(index: int) -> void:
	grid_size_dialog.hide()
	delete_map_dialog.hide()
	_grid_target = {}
	_delete_target = {}
	if current_map_index >= 0:
		_map_states[current_map_index]["view"] = map_view.capture_view_state()
	current_map_index = index
	var m: Dictionary = maps[index] if index >= 0 else {}
	_dirty = _map_states[index].get("dirty", false) if index >= 0 else false
	map_view.setup(m)
	if index >= 0 and _map_states[index].has("view"):
		var view_state: Dictionary = _map_states[index].view
		view_state.show_grid = MapLayers.is_local_visible(m, "grid")
		map_view.restore_view_state(view_state)
	tree_panel.refresh(m)
	viewport_workspace.set_maps(maps, _map_states, current_map_index)
	var active := not m.is_empty()
	toolbar.set_map_active(active)
	toolbar.sync_view_toggles(map_view.show_grid, map_view.show_coords)
	menu_bar.set_view_checks(map_view.show_grid, map_view.show_coords)
	menu_bar.set_map_active(active)
	status_bar.set_map_active(active)
	select_entity(map_view.scene.selected)
	map_overview.refresh(m)
	viewport_workspace.validation_panel.validate(m)
	if active:
		status_bar.set_dirty(_dirty)
		status_bar.set_map_size(m.w, m.h)
		toolbar.set_map_size_text(m.w, m.h)
	scene_documents.on_model_changed()

func _wire() -> void:
	menu_bar.canvas_requested.connect(viewport_workspace.show_2d)
	viewport_workspace.workspace_mode_changed.connect(menu_bar.set_workspace_mode)
	menu_bar.new_map_requested.connect(show_new_map_dialog)
	viewport_workspace.new_map_requested.connect(show_new_map_dialog)
	viewport_workspace.map_selected.connect(select_map)
	map_view.new_map_requested.connect(show_new_map_dialog)
	new_map_dialog.image_selected.connect(func(path: String, texture: Texture2D) -> void:
		if not project_path.is_empty():
			grid_init_window.begin(path, texture))
	grid_init_window.map_created.connect(add_map)
	menu_bar.grid_toggled.connect(set_grid)
	menu_bar.coords_toggled.connect(set_coords)
	menu_bar.fullscreen_toggled.connect(window_controller.toggle_fullscreen)
	menu_bar.window_mode_requested.connect(window_controller.set_window_mode)
	menu_bar.window_size_requested.connect(window_controller.set_window_size)
	window_controller.mode_changed.connect(menu_bar.set_window_mode)
	menu_bar.help_requested.connect(func() -> void: _show_info("画布操作",
		"%s + 左键拖动：平移摄像头\n%s + 滚轮：缩放（以鼠标位置为中心）\nHome：适配地图\nG：网格\nC：单元格坐标\nTab：专注模式\nF10：最大化\nF11：全屏" % [MapView.navigation_modifier_name(), MapView.navigation_modifier_name()]))
	viewport_workspace.focus_requested.connect(toggle_focus_mode)
	viewport_workspace.info_requested.connect(func() -> void:
		if not map_view.map.is_empty():
			var m := map_view.map
			_show_info("地图", "%s\n%d × %d 个单元格 · 每格 %s m\n底图：%s" % [m.name, m.w, m.h, str(m.cell_m), m.image_path]))
	toolbar.tool_changed.connect(apply_tool)
	toolbar.grid_toggled.connect(set_grid)
	toolbar.coords_toggled.connect(set_coords)
	toolbar.reset_view_requested.connect(map_view.reset_view)
	toolbar.zoom_step_requested.connect(map_view.zoom_step)
	map_view.hover_changed.connect(status_bar.set_hover)
	map_view.zoom_changed.connect(func(z: float) -> void:
		status_bar.set_zoom(z)
		toolbar.set_zoom_text(z))
	map_view.selection_changed.connect(select_entity)
	map_view.map_changed.connect(mark_map_changed.bind(false))
	tree_panel.entity_selected.connect(select_entity)
	tree_panel.visibility_toggled.connect(set_layer_visibility)
	tree_panel.context_action_requested.connect(request_tree_action)
	grid_size_dialog.size_confirmed.connect(_resize_grid)
	delete_map_dialog.confirmed.connect(_delete_map)
	fs_panel.resource_selected.connect(func(path: String) -> void:
		left_dock.show_resource(path)
		status_bar.flash(path)
		scene_documents.open_path(path))

func show_new_map_dialog() -> void:
	if project_path.is_empty() or not is_visible_in_tree() or grid_init_window.visible:
		return
	new_map_dialog.show_form()

func add_map(m: Dictionary) -> void:
	if project_path.is_empty() or m.is_empty():
		return
	var base_name := str(m.get("name", "Untitled map"))
	var used_names: Array[String] = []
	for existing in maps:
		used_names.append(str(existing.name))
	var name_suffix := 2
	while str(m.name) in used_names:
		m.name = "%s (%d)" % [base_name, name_suffix]
		name_suffix += 1
	SceneCodec.ensure_identity(m)
	maps.append(m)
	_map_states.append({"dirty": false})
	_activate_map(maps.size() - 1)
	mark_map_changed()
	viewport_workspace.output_panel.log_message("Map created · %s · %d × %d" % [m.name, m.w, m.h])

func select_entity(id: String) -> void:
	map_view.set_selection(id)
	tree_panel.select_id(id)
	inspector.inspect(map_view.map, id)
	terrain_controller.update_context(_map_states[current_map_index] if current_map_index >= 0 else {})
	scene_documents.bind_selection()

func request_tree_action(node_id: String, action: String) -> void:
	if map_view.map.is_empty() or project_path.is_empty():
		return
	if node_id.is_empty() and action == "delete_map":
		_delete_target = map_view.map
		delete_map_dialog.dialog_text = "删除地图「%s」？\n底图文件将保留。" % str(map_view.map.name)
		delete_map_dialog.popup_centered()
	elif node_id == "grid" and action == "resize_grid":
		_grid_target = map_view.map
		grid_size_dialog.begin(_grid_target)
	else:
		var item := MapLayers.add_item(map_view.map, node_id, action)
		if item.is_empty():
			return
		mark_map_changed()
		tree_panel.reveal_id(MapLayers.item_key(item))
		select_entity(MapLayers.item_key(item))

func _resize_grid(columns: int, rows: int) -> void:
	if not is_same(_grid_target, map_view.map) or columns <= 0 or rows <= 0 or float(columns) * rows > GridCalibration.MAX_CELLS:
		return
	_grid_target = {}
	if map_view.map.w == columns and map_view.map.h == rows:
		return
	map_view.map.w = columns
	map_view.map.h = rows
	map_view.scene.hover = Vector2i(-1, -1)
	map_view.refresh_grid()
	map_view.reset_view()
	mark_map_changed()

func _delete_map() -> void:
	if current_map_index < 0 or not is_same(_delete_target, map_view.map):
		return
	var index := current_map_index
	maps.remove_at(index)
	_map_states.remove_at(index)
	# The deleted map must not write a camera snapshot into its successor's slot.
	current_map_index = -1
	_activate_map(mini(index, maps.size() - 1))
	scene_documents.on_model_changed()

func mark_map_changed(refresh_tree := true) -> void:
	if map_view.map.is_empty():
		return
	_dirty = true
	_map_states[current_map_index]["dirty"] = true
	if refresh_tree:
		tree_panel.refresh(map_view.map)
		tree_panel.select_id(map_view.scene.selected)
	else:
		tree_panel.update_visibility()
	toolbar.sync_view_toggles(map_view.show_grid, map_view.show_coords)
	menu_bar.set_view_checks(map_view.show_grid, map_view.show_coords)
	inspector.inspect(map_view.map, map_view.scene.selected)
	map_overview.refresh(map_view.map)
	viewport_workspace.validation_panel.validate(map_view.map)
	status_bar.set_dirty(true)
	status_bar.set_map_size(map_view.map.w, map_view.map.h)
	toolbar.set_map_size_text(map_view.map.w, map_view.map.h)
	viewport_workspace.set_dirty(current_map_index, str(map_view.map.name), true)
	viewport_workspace.update_map_details(current_map_index, map_view.map)
	terrain_controller.refresh_tools()
	scene_documents.on_model_changed()

func apply_tool(t: String) -> void:
	if map_view.map.is_empty() or t not in ToolbarPanel.TOOL_ORDER:
		return
	if t != "select" and not TerrainRegion.is_terrain(MapLayers.find_item(map_view.map, map_view.scene.selected)):
		return
	map_view.set_tool(t)
	toolbar.set_tool(t)
	status_bar.set_tool_name(ToolbarPanel.TOOL_NAMES[t])

func set_grid(on: bool) -> void:
	if map_view.map.is_empty():
		return
	map_view.set_show_grid(on)
	tree_panel.update_visibility()
	toolbar.sync_view_toggles(on, map_view.show_coords)
	menu_bar.set_view_checks(on, map_view.show_coords)
	scene_documents.on_model_changed()

func set_layer_visibility(id: String, value: bool) -> void:
	if map_view.set_layer_visibility(id, value):
		map_view.terrain_tool.cancel()
		mark_map_changed(false)

func set_coords(on: bool) -> void:
	if map_view.map.is_empty():
		return
	map_view.set_show_coords(on)
	toolbar.sync_view_toggles(map_view.show_grid, on)
	menu_bar.set_view_checks(map_view.show_grid, on)

func toggle_focus_mode() -> void:
	_focus_mode = not _focus_mode
	left_dock.visible = not _focus_mode
	inspector_dock.visible = not _focus_mode
	viewport_workspace.set_distraction_free(_focus_mode)

func _show_info(title_text: String, message: String) -> void:
	$InfoDialog.title = title_text
	$InfoDialog.dialog_text = message
	$InfoDialog.popup_centered()

func _unhandled_key_input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or grid_init_window.visible or grid_size_dialog.visible or delete_map_dialog.visible or not ev is InputEventKey:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if map_view.map.is_empty() and ev.keycode != KEY_TAB:
		return
	if ev.ctrl_pressed or ev.alt_pressed or ev.meta_pressed:
		return
	if not ev.pressed or ev.echo:
		return
	if viewport_workspace.is_script_active() and ev.keycode != KEY_TAB:
		return
	match ev.keycode:
		KEY_TAB: toggle_focus_mode()
		KEY_G: set_grid(not map_view.show_grid)
		KEY_C: set_coords(not map_view.show_coords)
		KEY_HOME: map_view.reset_view()
		_: return
	get_viewport().set_input_as_handled()


func replace_maps(loaded: Array[Dictionary], selected := 0) -> void:
	map_view.terrain_tool.cancel()
	current_map_index = -1
	maps = loaded
	_map_states.clear()
	for m in maps:
		SceneCodec.ensure_identity(m)
		_map_states.append({"dirty": scene_documents.session.map_dirty(m)})
	_activate_map(clampi(selected, 0, maps.size() - 1) if not maps.is_empty() else -1)

func refresh_active_map() -> void:
	if current_map_index < 0:
		_activate_map(-1)
		return
	var state := map_view.capture_view_state()
	_map_states[current_map_index].view = state
	_activate_map(current_map_index)

func set_map_dirty(index: int, value: bool) -> void:
	_map_states[index].dirty = value
	viewport_workspace.set_dirty(index, str(maps[index].name), value)
	if index == current_map_index:
		_dirty = value
		status_bar.set_dirty(value)

func has_unsaved_changes() -> bool:
	return scene_documents.session.project_dirty(maps)

func save_project() -> bool:
	return scene_documents.save_project()

func discard_project() -> void:
	scene_documents.discard_project()


func map_state_for(m: Dictionary) -> Dictionary:
	for index in maps.size():
		if is_same(maps[index], m): return _map_states[index]
	return {}
