## Static composition root. Documents and history belong to EditorContext.
class_name EditorWorkspace extends Control

signal discard_project_requested
signal settings_requested(category: StringName)
@export var window_controller_path: NodePath = ^"WindowController"
@onready var context: EditorContext = $EditorContext
@onready var actions: EditorActions = $EditorActions
@onready var project_controller: ProjectController = $ProjectController
@onready var script_controller: ScriptController = $ScriptController
@onready var analysis_controller: AnalysisController = $AnalysisController
@onready var analysis_panel: AnalysisPanel = %InspectorDock.get_node("%AnalysisPanel")
@onready var simulation_controller: SimulationController = $SimulationController
@onready var gateway_controller: GatewayController = $GatewayController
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
@onready var simulation_panel: SimulationPanel = inspector_dock.get_node("%SimulationPanel")
@onready var new_map_dialog: NewMapDialog = $NewMapDialog
@onready var grid_init_window: GridInitWindow = $GridInitWindow
@onready var grid_size_dialog: GridSizeDialog = $GridSizeDialog
@onready var delete_map_dialog: ConfirmationDialog = $DeleteMapDialog
@onready var export_dialog: FileDialog = $ExportDialog
var _analysis_return_page: Control
var _analysis_left_return_page: Control
var _analysis_ui_active := false
var _simulation_return_index := 0
var _simulation_ui_active := false
var _focus_mode := false
var _export_initialized := false

func _ready() -> void:
	RenderingServer.set_default_clear_color(EditorStyle.WINDOW)
	context.actions = actions
	project_controller.setup(context)
	simulation_controller.setup(context)
	gateway_controller.setup(context, simulation_controller.start_simulation, simulation_controller.refuse_simulation)
	actions.scope_active = func(scope: StringName) -> bool:
		return scope == &"global" or (scope == &"script" if viewport_workspace.is_script_active() else scope == &"canvas")
	actions.blocked = _modal_open
	actions.scene_read_only = func() -> bool: return context.analysis_active
	_register_actions()
	viewport_workspace.bind(context)
	map_view.bind(context)
	toolbar.bind(context)
	fs_panel.bind(context)
	viewport_workspace.terrain_panel.bind(context)
	viewport_workspace.map_overview.bind(context)
	viewport_workspace.validation_panel.bind(context)
	tree_panel.bind(context)
	inspector.bind(context)
	simulation_panel.bind(context)
	analysis_controller.setup(context, analysis_panel)
	analysis_panel.bind(context)
	left_dock.timeline_panel.seek_requested.connect(analysis_controller.set_breakpoint)
	left_dock.timeline_panel.steps_requested.connect(analysis_controller.set_show_steps)
	left_dock.timeline_panel.bind(context)
	viewport_workspace.output_panel.bind(context)
	status_bar.bind(context)
	script_controller.setup(context, viewport_workspace.script_panel)
	menu_bar.bind(actions)
	_wire()
	context.load_settings()
	clear_workspace()

func _wire() -> void:
	context.project_changing.connect(simulation_controller.stop_simulation)
	context.active_document_changing.connect(simulation_controller.stop_simulation)
	simulation_panel.action_requested.connect(simulation_controller.submit_simulation_action)
	context.canvas_requested.connect(func() -> void:
		if viewport_workspace.is_script_active(): viewport_workspace.show_2d())
	context.placement_changed.connect(actions.refresh)
	context.simulation_changed.connect(actions.refresh)
	context.simulation_changed.connect(_update_simulation_dock)
	gateway_controller.state_changed.connect(func() -> void:
		simulation_panel.set_gateway_notice(gateway_controller.notice())
		actions.refresh())
	gateway_controller.settings_requested.connect(settings_requested.emit)
	context.simulation_input_requested.connect(func() -> void:
		inspector_dock.set_current_index(inspector_dock.get_page_index(simulation_panel)))
	viewport_workspace.workspace_mode_changed.connect(actions.refresh)
	viewport_workspace.workspace_mode_changed.connect(_update_analysis_dock)
	viewport_workspace.script_panel.reload_requested.connect(func() -> void: actions.trigger(&"project.revert"))
	viewport_workspace.script_panel.save_requested.connect(func() -> void: actions.trigger(&"project.save"))
	menu_bar.window_mode_requested.connect(window_controller.set_window_mode)
	menu_bar.window_size_requested.connect(window_controller.set_window_size)
	window_controller.mode_changed.connect(func(mode: int) -> void:
		menu_bar.set_window_mode(mode)
		actions.refresh())
	viewport_workspace.info_requested.connect(_show_map_info)
	map_view.new_map_requested.connect(func() -> void: actions.trigger(&"map.new"))
	new_map_dialog.image_selected.connect(grid_init_window.begin)
	new_map_dialog.black_requested.connect(func(columns: Variant, rows: Variant, cell_m: Variant) -> void:
		var error := project_controller.create_black_map(columns, rows, cell_m)
		if error.is_empty(): new_map_dialog.hide()
		else: new_map_dialog.show_error(error))
	grid_init_window.map_created.connect(project_controller.create_map)
	map_view.hover_changed.connect(status_bar.set_hover)
	map_view.zoom_changed.connect(func(value: float) -> void:
		status_bar.set_zoom(value)
		toolbar.set_zoom_text(value))
	context.selection_changed.connect(func(_id: String) -> void:
		context.set_tool(CanvasTools.default_for(context.cell_target(), context.tool))
		actions.refresh())
	context.frame_selection_changed.connect(func() -> void:
		context.set_tool(CanvasTools.default_for(context.cell_target(), context.tool))
		actions.refresh())
	context.tool_changed.connect(func(_tool: StringName) -> void: actions.refresh())
	grid_size_dialog.size_confirmed.connect(func(columns: int, rows: int) -> void:
		context.edit(UiText.t("Resize grid"), SceneOps.resize_grid.bind(columns, rows)))
	tree_panel.context_action_requested.connect(func(id: String, action: String) -> void:
		if action == "delete_node": context.select(id)
		actions.trigger({"delete_map": &"map.delete", "resize_grid": &"grid.resize", "delete_node": &"node.delete"}[action]))
	delete_map_dialog.confirmed.connect(func() -> void: project_controller.delete_map(context.active))
	export_dialog.file_selected.connect(func(path: String) -> void: project_controller.export_scene(context.active, path))
	context.active_document_changed.connect(func() -> void:
		grid_size_dialog.hide()
		delete_map_dialog.hide()
		export_dialog.hide()
		actions.refresh())
	context.project_changed.connect(_project_changed)
	context.documents_changed.connect(actions.refresh)
	fs_panel.resource_selected.connect(left_dock.show_resource)
	get_window().focus_entered.connect(project_controller.check_external_changes)

func _project_changed() -> void:
	if context.project_root.is_empty(): gateway_controller.stop()
	if _focus_mode: toggle_focus_mode()
	new_map_dialog.dismiss()
	grid_init_window.cancel()
	left_dock.scene_dock.set_current_index(0)
	inspector_dock.set_current_index(0)
	bottom_dock.set_current_index(2)
	left_dock.resource_hint.text = UiText.t("No project open.") if context.project_root.is_empty() else UiText.t("Select a file in FileSystem to view its resource type and path.")
	actions.refresh()

func show_new_map_dialog() -> void:
	context.commit_pending_requested.emit()
	new_map_dialog.show_form()

func _delete_map() -> void:
	delete_map_dialog.dialog_text = UiText.t("Delete map \"%s\"?\nBasemap files will be retained.") % context.active.display_name()
	delete_map_dialog.popup_centered()

func _export_scene() -> void:
	if not _export_initialized:
		export_dialog.current_dir = context.project_root.get_base_dir()
		_export_initialized = true
	export_dialog.current_file = context.active.display_name().validate_filename() + ".simscene.json"
	export_dialog.popup_centered()

func _show_map_info() -> void:
	var session := context.active
	if session.is_broken():
		_show_info(UiText.t("Map"), session.display_name() + UiText.t("\nScene is damaged; repair it in Script"))
	else:
		var document := session.document
		var size := document.grid_size()
		_show_info(UiText.t("Map"), UiText.t("%s\n%d x %d cells - %s m per cell\nBasemap: %s") % [document.display_name(), size.x, size.y, document.node("grid").props.cell_m, document.node("image").props.path])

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

func _show_canvas_help() -> void:
	var modifier := MapView.navigation_modifier_name()
	var lines := PackedStringArray([UiText.t("%s + left drag: pan camera") % modifier, UiText.t("%s + scroll: zoom") % modifier])
	for id in [&"view.fit", &"view.toggle_grid", &"view.toggle_coords", &"view.focus_mode", &"view.maximize", &"view.fullscreen", &"edit.undo", &"edit.redo", &"script.apply", &"project.save"]:
		lines.append(actions.shortcut_text(id) + ": " + actions.title(id))
	_show_info(UiText.t("Canvas shortcuts"), "\n".join(lines))

func _modal_open() -> bool:
	for window: Window in get_window().find_children("*", "Window", true, false):
		if window.visible and window.exclusive and not window is Popup: return true
	return false

func _register_actions() -> void:
	var project := func() -> bool: return not context.project_root.is_empty()
	var normal := func() -> bool: return context.active != null and not context.active.is_broken()
	var editable := func() -> bool: return normal.call() and context.can_edit()
	var editable_project := func() -> bool: return project.call() and context.simulation == null
	actions.add(&"simulation.settings", func() -> void: settings_requested.emit(&"run"), null, &"global", Callable(), Callable(), false, UiText.t("Run Settings..."))
	actions.add(&"gateway.open", gateway_controller.open_panel, null, &"global", func() -> bool: return project.call() and gateway_controller.can_open(), Callable(), false, UiText.t("Monitoring Panel"))
	actions.add(&"gateway.stop", gateway_controller.stop, null, &"global", gateway_controller.is_active, Callable(), false, UiText.t("Stop Monitoring Panel"))
	actions.add(&"simulation.run", func() -> void:
		viewport_workspace.show_2d()
		gateway_controller.run_simulation(), null, &"global", func() -> bool: return context.simulation == null or context.simulation.paused, Callable(), false, UiText.t("Run / Resume"))
	actions.add(&"simulation.pause", simulation_controller.pause_simulation, null, &"global", func() -> bool: return context.simulation != null and not context.simulation.paused, Callable(), false, UiText.t("Pause"))
	actions.add(&"simulation.stop", simulation_controller.stop_simulation, null, &"global", func() -> bool: return context.simulation != null, Callable(), false, UiText.t("End"))
	actions.add(&"project.save", project_controller.save, EditorActions.key_shortcut(KEY_S, true), &"global", project, Callable(), true, UiText.t("Save Project"))
	actions.add(&"project.revert", func() -> void: discard_project_requested.emit(), null, &"global", editable_project, Callable(), false, UiText.t("Revert Project to Saved"))
	actions.add(&"map.new", show_new_map_dialog, EditorActions.key_shortcut(KEY_N, true), &"global", editable_project, Callable(), false, UiText.t("New Map…"), true)
	actions.add(&"map.delete", _delete_map, null, &"global", func() -> bool: return context.active != null and context.can_edit(), Callable(), false, UiText.t("Delete Map…"), true)
	actions.add(&"grid.resize", func() -> void: grid_size_dialog.begin(context.active.document), null, &"global", editable, Callable(), false, UiText.t("Resize Grid…"), true)
	actions.add(&"scene.export", _export_scene, EditorActions.key_shortcut(KEY_E, true), &"global", normal, Callable(), true, UiText.t("Export Scene…"))
	actions.add(&"edit.undo", context.undo, EditorActions.key_shortcut(KEY_Z, true), &"global",
		func() -> bool: return editable.call() and context.active.history.can_undo(), Callable(), false, UiText.t("Undo"), true)
	actions.add(&"edit.redo", context.redo, EditorActions.key_shortcut(KEY_Z, true, true), &"global",
		func() -> bool: return editable.call() and context.active.history.can_redo(), Callable(), false, UiText.t("Redo"), true)
	actions.add(&"node.delete", context.delete_selected, EditorActions.key_shortcut(KEY_DELETE, false, false, [KEY_BACKSPACE]), &"global",
		func() -> bool: return editable.call() and context.selected_node() != null and NodeTypes.is_item_type(context.selected_node().type), Callable(), false, UiText.t("Delete Object"), true)
	actions.add(&"view.toggle_grid", func() -> void:
		if context.analysis_active:
			map_view.analysis_grid = not map_view.show_grid
			map_view.scene.queue_redraw()
		else: context.edit(UiText.t("Change grid visibility"), SceneOps.set_visible.bind("grid", not map_view.show_grid)),
		EditorActions.key_shortcut(KEY_G), &"canvas", func() -> bool: return normal.call() and context.simulation == null, func() -> bool: return map_view.show_grid, false, UiText.t("Show Grid"))
	actions.add(&"view.toggle_coords", func() -> void: map_view.set_show_coords(not map_view.show_coords), EditorActions.key_shortcut(KEY_C), &"canvas",
		normal, func() -> bool: return map_view.show_coords, false, UiText.t("Show Coords"))
	actions.add(&"view.fit", map_view.reset_view, EditorActions.key_shortcut(KEY_HOME), &"canvas", normal, Callable(), false, UiText.t("Fit Map to Viewport"))
	actions.add(&"view.zoom_in", map_view.zoom_step.bind(1.15), null, &"canvas", normal, Callable(), false, UiText.t("Zoom In"))
	actions.add(&"view.zoom_out", map_view.zoom_step.bind(1.0 / 1.15), null, &"canvas", normal, Callable(), false, UiText.t("Zoom Out"))
	actions.add(&"view.focus_mode", toggle_focus_mode, EditorActions.key_shortcut(KEY_TAB), &"global", editable_project,
		func() -> bool: return _focus_mode, false, UiText.t("Distraction Free"))
	actions.add(&"view.fullscreen", window_controller.toggle_fullscreen, EditorActions.key_shortcut(KEY_F11), &"global", Callable(),
		func() -> bool: return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN], true, UiText.t("Fullscreen"))
	actions.add(&"view.maximize", window_controller.toggle_maximize, EditorActions.key_shortcut(KEY_F10), &"global", Callable(), Callable(), true, UiText.t("Maximize"))
	actions.add(&"mode.canvas", viewport_workspace.show_2d, null, &"global", Callable(), viewport_workspace.is_2d_active, false, "2D")
	actions.add(&"mode.script", viewport_workspace.show_script, null, &"global", func() -> bool: return context.active != null,
		viewport_workspace.is_script_active, false, "Script")
	actions.add(&"mode.analyse", viewport_workspace.show_analyse, null, &"global", viewport_workspace.can_analyse,
		viewport_workspace.is_analyse_active, false, "Analyse")
	actions.add(&"script.apply", script_controller.apply, EditorActions.key_shortcut(KEY_ENTER, true), &"script",
		func() -> bool: return viewport_workspace.is_script_active() and context.can_edit() and context.active != null and not context.active.drafts.is_empty(), Callable(), true, UiText.t("Apply Node Text"), true)
	actions.add(&"script.discard", script_controller.discard, null, &"script",
		func() -> bool: return viewport_workspace.is_script_active() and context.can_edit() and context.active != null and context.active.drafts.has(context.selected_id()), Callable(), false, UiText.t("Discard Node Draft"), true)
	actions.add(&"help.canvas", _show_canvas_help, null, &"global", Callable(), Callable(), false, UiText.t("Shortcuts"))
	for id in CanvasTools.toolbar_ids():
		actions.add(StringName("tool." + id), context.set_tool.bind(id), null, &"canvas",
			func() -> bool: return normal.call() and (context.can_edit() or id == &"select") and CanvasTools.is_enabled_for(id, context.cell_target(), context.active.document),
			func() -> bool: return context.tool == id, false, CanvasTools.title(id), true)

func _update_simulation_dock() -> void:
	var running := context.simulation != null
	if running == _simulation_ui_active: return
	_simulation_ui_active = running
	if running:
		if _focus_mode: toggle_focus_mode()
		_simulation_return_index = inspector_dock.current_index
		viewport_workspace.show_2d()
		inspector_dock.set_page_enabled(simulation_panel, true)
		inspector_dock.set_current_index(inspector_dock.get_page_index(simulation_panel))
	else:
		inspector_dock.set_page_enabled(simulation_panel, false)
		inspector_dock.set_current_index(_simulation_return_index)

func _update_analysis_dock() -> void:
	var active := viewport_workspace.is_analyse_active()
	if active == _analysis_ui_active: return
	_analysis_ui_active = active
	analysis_controller.set_active(active)
	var scene_dock := left_dock.scene_dock
	var timeline := left_dock.timeline_panel
	if active:
		map_view.cancel_gestures()
		tree_panel.dismiss_context_menu()
		_analysis_return_page = inspector_dock.get_page(inspector_dock.current_index)
		_analysis_left_return_page = scene_dock.get_page(scene_dock.current_index)
		inspector_dock.set_page_enabled(analysis_panel, true)
		for page in [inspector, inspector_dock.get_node("Body/NodePage")]: inspector_dock.set_page_enabled(page, false)
		inspector_dock.set_current_index(inspector_dock.get_page_index(analysis_panel))
		scene_dock.set_page_enabled(timeline, true)
		scene_dock.set_page_enabled(tree_panel, false)
		scene_dock.set_page_enabled(scene_dock.get_node("Body/ImportPage"), false)
		scene_dock.set_current_index(scene_dock.get_page_index(timeline))
	else:
		map_view.cancel_gestures()
		map_view.analysis_grid = null
		for page in [inspector, inspector_dock.get_node("Body/NodePage")]: inspector_dock.set_page_enabled(page, true)
		inspector_dock.set_page_enabled(analysis_panel, false)
		inspector_dock.set_current_index(inspector_dock.get_page_index(_analysis_return_page))
		scene_dock.set_page_enabled(tree_panel, true)
		scene_dock.set_page_enabled(scene_dock.get_node("Body/ImportPage"), true)
		scene_dock.set_page_enabled(timeline, false)
		scene_dock.set_current_index(scene_dock.get_page_index(_analysis_left_return_page))
	actions.refresh()
