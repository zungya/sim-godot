## Static composition root. Documents and history belong to EditorContext.
class_name EditorWorkspace extends Control

signal discard_project_requested
@export var window_controller_path: NodePath = ^"WindowController"
@onready var context: EditorContext = $EditorContext
@onready var actions: EditorActions = $EditorActions
@onready var project_controller: ProjectController = $ProjectController
@onready var script_controller: ScriptController = $ScriptController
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
@onready var inspector: InspectorPanel = inspector_dock.get_node("%InspectorPanel")
@onready var new_map_dialog: NewMapDialog = $NewMapDialog
@onready var grid_init_window: GridInitWindow = $GridInitWindow
@onready var grid_size_dialog: GridSizeDialog = $GridSizeDialog
@onready var delete_map_dialog: ConfirmationDialog = $DeleteMapDialog
var _focus_mode := false

func _ready() -> void:
	RenderingServer.set_default_clear_color(EditorStyle.WINDOW)
	context.actions = actions
	project_controller.setup(context)
	viewport_workspace.bind(context)
	map_view.bind(context)
	toolbar.bind(context)
	fs_panel.bind(context)
	viewport_workspace.terrain_panel.bind(context)
	viewport_workspace.map_overview.bind(context)
	viewport_workspace.validation_panel.bind(context)
	tree_panel.bind(context)
	inspector.bind(context)
	viewport_workspace.output_panel.bind(context)
	status_bar.bind(context)
	script_controller.setup(context, viewport_workspace.script_panel)
	actions.scope_active = func(scope: StringName) -> bool:
		return scope == &"global" or (scope == &"script" if viewport_workspace.is_script_active() else scope == &"canvas")
	actions.blocked = _modal_open
	_register_actions()
	_wire()
	clear_workspace()

func _wire() -> void:
	menu_bar.edit_menu.id_pressed.connect(func(id: int) -> void:
		if id == 1: actions.trigger(&"edit.undo")
		elif id == 2: actions.trigger(&"edit.redo"))
	menu_bar.canvas_requested.connect(viewport_workspace.show_2d)
	menu_bar.script_requested.connect(viewport_workspace.show_script)
	viewport_workspace.workspace_mode_changed.connect(menu_bar.set_workspace_mode)
	menu_bar.discard_project_requested.connect(func() -> void: discard_project_requested.emit())
	viewport_workspace.script_panel.reload_requested.connect(func() -> void: discard_project_requested.emit())
	viewport_workspace.script_panel.save_requested.connect(func() -> void: project_controller.save())
	menu_bar.fullscreen_toggled.connect(window_controller.toggle_fullscreen)
	menu_bar.window_mode_requested.connect(window_controller.set_window_mode)
	menu_bar.window_size_requested.connect(window_controller.set_window_size)
	window_controller.mode_changed.connect(menu_bar.set_window_mode)
	menu_bar.help_requested.connect(func() -> void: _show_info("画布操作",
		"%s + 左键拖动：平移摄像头\n%s + 滚轮：缩放（以鼠标位置为中心）\nHome：适配地图\nG：网格\nC：单元格坐标\nTab：专注模式\nF10：最大化\nF11：全屏" % [MapView.navigation_modifier_name(), MapView.navigation_modifier_name()]))
	viewport_workspace.focus_requested.connect(toggle_focus_mode)
	viewport_workspace.info_requested.connect(_show_map_info)
	menu_bar.new_map_requested.connect(show_new_map_dialog)
	viewport_workspace.new_map_requested.connect(show_new_map_dialog)
	map_view.new_map_requested.connect(show_new_map_dialog)
	new_map_dialog.image_selected.connect(grid_init_window.begin)
	grid_init_window.map_created.connect(project_controller.create_map)
	menu_bar.grid_toggled.connect(_set_grid)
	menu_bar.coords_toggled.connect(map_view.set_show_coords)
	toolbar.grid_toggled.connect(_set_grid)
	toolbar.coords_toggled.connect(map_view.set_show_coords)
	toolbar.reset_view_requested.connect(map_view.reset_view)
	toolbar.zoom_step_requested.connect(map_view.zoom_step)
	map_view.hover_changed.connect(status_bar.set_hover)
	map_view.zoom_changed.connect(func(value: float) -> void:
		status_bar.set_zoom(value)
		toolbar.set_zoom_text(value))
	context.selection_changed.connect(func(_id: String) -> void:
		context.set_tool(ToolbarPanel.default_for(context.selected_node(), context.tool)))
	grid_size_dialog.size_confirmed.connect(func(columns: int, rows: int) -> void:
		context.edit("修改网格行列", SceneOps.resize_grid.bind(columns, rows)))
	tree_panel.context_action_requested.connect(func(_id: String, action: String) -> void:
		if action == "delete_map":
			delete_map_dialog.dialog_text = "删除地图「%s」？\n底图文件将保留。" % context.active.display_name()
			delete_map_dialog.popup_centered()
		elif action == "resize_grid": grid_size_dialog.begin(context.active.document))
	delete_map_dialog.confirmed.connect(func() -> void: project_controller.delete_map(context.active))
	context.active_document_changed.connect(func() -> void:
		grid_size_dialog.hide()
		delete_map_dialog.hide())
	context.project_changed.connect(_project_changed)
	context.documents_changed.connect(_sync_menu)
	context.active_document_changed.connect(_sync_menu)
	context.document_edited.connect(func(_session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void: _sync_menu())
	fs_panel.resource_selected.connect(left_dock.show_resource)
	get_window().focus_entered.connect(project_controller.check_external_changes)

func _project_changed() -> void:
	if _focus_mode: toggle_focus_mode()
	new_map_dialog.dismiss()
	grid_init_window.cancel()
	left_dock.scene_dock.set_current_index(0)
	inspector_dock.set_current_index(0)
	bottom_dock.set_current_index(2)
	left_dock.resource_hint.text = "No project open." if context.project_root.is_empty() else "Select a file in FileSystem to view its resource type and path."
	_sync_menu()

func _sync_menu() -> void:
	menu_bar.set_project_active(not context.project_root.is_empty())
	menu_bar.set_map_active(context.active != null and not context.active.is_broken())
	menu_bar.script_tab.disabled = context.active == null
	menu_bar.set_view_checks(map_view.show_grid, map_view.show_coords)
	toolbar.sync_view_toggles(map_view.show_grid, map_view.show_coords)
	menu_bar.edit_menu.set_item_disabled(menu_bar.edit_menu.get_item_index(1), not actions.is_enabled(&"edit.undo"))
	menu_bar.edit_menu.set_item_disabled(menu_bar.edit_menu.get_item_index(2), not actions.is_enabled(&"edit.redo"))
	actions.refresh()

func show_new_map_dialog() -> void:
	context.commit_pending_requested.emit()
	new_map_dialog.show_form()

func _set_grid(value: bool) -> void:
	context.edit("修改网格显隐", SceneOps.set_visible.bind("grid", value))

func _show_map_info() -> void:
	var session := context.active
	if session.is_broken():
		_show_info("地图", session.display_name() + "\n场景已损坏，请在 Script 中修复")
	else:
		var document := session.document
		var size := document.grid_size()
		_show_info("地图", "%s\n%d × %d 个单元格 · 每格 %s m\n底图：%s" % [document.display_name(), size.x, size.y, document.node("grid").props.cell_m, document.node("image").props.path])

func clear_workspace() -> void:
	context.close_project()

func open_project(path: String) -> void:
	project_controller.open(path)

func toggle_focus_mode() -> void:
	_focus_mode = not _focus_mode
	left_dock.visible = not _focus_mode
	inspector_dock.visible = not _focus_mode
	viewport_workspace.set_distraction_free(_focus_mode)

func _show_info(title_text: String, message: String) -> void:
	$InfoDialog.title = title_text
	$InfoDialog.dialog_text = message
	$InfoDialog.popup_centered()

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _modal_open(): return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return
	if not event is InputEventKey or not event.pressed or event.echo or event.is_command_or_control_pressed(): return
	if event.keycode == KEY_TAB: toggle_focus_mode()
	elif context.active == null or context.active.is_broken() or viewport_workspace.is_script_active(): return
	elif event.keycode == KEY_G: _set_grid(not map_view.show_grid)
	elif event.keycode == KEY_C:
		map_view.set_show_coords(not map_view.show_coords)
		_sync_menu()
	elif event.keycode == KEY_HOME: map_view.reset_view()
	else: return
	get_viewport().set_input_as_handled()

func _modal_open() -> bool:
	for window: Window in get_window().find_children("*", "Window", true, false):
		if window.visible and window.exclusive and not window is Popup: return true
	return false

func _register_actions() -> void:
	# Menu connections remain in place until phase 7; no duplicate shortcuts here.
	actions.add(&"project.save", project_controller.save, null, &"global",
		func() -> bool: return not context.project_root.is_empty(), Callable(), true)
	actions.add(&"project.revert", func() -> void: discard_project_requested.emit(), null, &"global",
		func() -> bool: return not context.project_root.is_empty())
	actions.add(&"edit.undo", context.undo, null, &"global",
		func() -> bool: return context.active != null and not context.active.is_broken() and context.active.history.can_undo())
	actions.add(&"edit.redo", context.redo, null, &"global",
		func() -> bool: return context.active != null and not context.active.is_broken() and context.active.history.can_redo())
