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
	menu_bar.help_requested.connect(func() -> void: _show_info("画布操作", "选择场景节点查看属性与节点文本。"))
	viewport_workspace.focus_requested.connect(toggle_focus_mode)
	viewport_workspace.info_requested.connect(func() -> void: _show_info("地图", context.active.display_name()))
	tree_panel.context_action_requested.connect(func(_id: String, action: String) -> void:
		if action == "delete_map":
			delete_map_dialog.dialog_text = "删除地图「%s」？\n底图文件将保留。" % context.active.display_name()
			delete_map_dialog.popup_centered())
	delete_map_dialog.confirmed.connect(func() -> void: project_controller.delete_map(context.active))
	context.active_document_changed.connect(func() -> void:
		grid_size_dialog.hide()
		delete_map_dialog.hide())
	context.project_changed.connect(_project_changed)
	context.documents_changed.connect(_sync_menu)
	context.active_document_changed.connect(_sync_menu)
	context.project_saved.connect(func() -> void: fs_panel.set_project_root(context.project_root))
	fs_panel.resource_selected.connect(_resource_selected)
	get_window().focus_entered.connect(project_controller.check_external_changes)

func _project_changed() -> void:
	if _focus_mode: toggle_focus_mode()
	new_map_dialog.dismiss()
	grid_init_window.cancel()
	left_dock.scene_dock.set_current_index(0)
	inspector_dock.set_current_index(0)
	bottom_dock.set_current_index(2)
	fs_panel.set_project_root(context.project_root)
	left_dock.resource_hint.text = "No project open." if context.project_root.is_empty() else "Select a file in FileSystem to view its resource type and path."
	# Canvas document binding follows after checkpoint 4a.
	map_view.setup({})
	toolbar.set_map_active(false)
	_sync_menu()

func _sync_menu() -> void:
	menu_bar.set_project_active(not context.project_root.is_empty())
	menu_bar.set_map_active(false)
	menu_bar.script_tab.disabled = context.active == null
	menu_bar.file_menu.set_item_disabled(menu_bar.file_menu.get_item_index(1), true)
	menu_bar.edit_menu.set_item_disabled(menu_bar.edit_menu.get_item_index(1), not actions.is_enabled(&"edit.undo"))
	menu_bar.edit_menu.set_item_disabled(menu_bar.edit_menu.get_item_index(2), not actions.is_enabled(&"edit.redo"))
	actions.refresh()

func _resource_selected(path: String) -> void:
	left_dock.show_resource(path)
	status_bar.flash(path)
	for session in context.documents:
		for id in session.files:
			if context.project_root.path_join(session.files[id]) == path:
				context.reveal(session.uid, id)
				return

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
	if event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed() and event.keycode == KEY_TAB:
		toggle_focus_mode()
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
