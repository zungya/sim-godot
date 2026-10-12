## Document UI must preserve drafts/caret and live diagnostics without owning the model.
extends SceneTree

const WorkspaceFixture = preload("res://tests/helpers/workspace_fixture.gd")

var checks := 0
var failures: Array[String] = []

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func _frames(count := 8) -> void:
	for frame in count: await process_frame

func _type_letter(key: int, unicode_value: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.unicode = unicode_value
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	await _frames(2)

func _init() -> void:
	var panel: NodeScriptPanel = load("res://editor/ui/scene/node_script_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	_check(bool(panel.editor.get("gutters_draw_line_numbers")), "Document text has visible line numbers")
	var edits: Array[String] = []
	panel.text_edited.connect(func(text: String) -> void: edits.append(text))
	var diagnostics: Array[Dictionary] = [{"severity": "error", "code": "JSON_SYNTAX", "message": "Invalid JSON", "node_id": "map", "file": "/scene/map.json", "line": 2}]
	panel.set_document("/scene/map.json", "{\n  \"name\": \"Map\"\n}", true, diagnostics)
	_check(edits.is_empty(), "Binding document text does not emit an edit")
	panel.editor.set_caret_line(1)
	panel.editor.set_caret_column(4)
	panel.set_document("/scene/map.json", panel.editor.text, true, diagnostics)
	_check(panel.editor.get_caret_line() == 1 and panel.editor.get_caret_column() == 4, "Refreshing unchanged text preserves the caret")
	_check(panel.status_label.text == "1 个错误" and panel.editor.get_line_background_color(1).a > 0, "Errors are reported and the diagnostic line is colored")
	panel.focus_diagnostic(2)
	_check(panel.editor.get_caret_line() == 1, "Output diagnostic navigation uses one-based document lines")
	panel.clear_context()
	_check(not panel.editor.editable and panel.save_button.disabled and panel.editor.text.is_empty(), "Closing context disables editing and clears its text")
	var output: OutputPanel = load("res://editor/ui/panels/output_panel.tscn").instantiate()
	root.add_child(output)
	await process_frame
	output.output_label.append_text("Legacy editor ready\n")
	output.set_diagnostics(diagnostics)
	_check("Legacy editor ready" in output.output_label.get_parsed_text() and "Invalid JSON" in output.output_label.get_parsed_text(), "The first structured render retains legacy output")
	output.log_message("Project saved")
	output.clear_log()
	_check("Invalid JSON" in output.output_label.get_parsed_text() and "Project saved" not in output.output_label.get_parsed_text() and "Legacy editor ready" not in output.output_label.get_parsed_text(), "Clearing activity logs retains current errors")
	output.get_node("Tools/Error").button_pressed = false
	_check("Invalid JSON" not in output.output_label.get_parsed_text(), "Error filtering only hides diagnostic display")
	output.get_node("Tools/Error").button_pressed = true
	_check("Invalid JSON" in output.output_label.get_parsed_text(), "Showing errors restores retained diagnostics")
	var selected: Array[Dictionary] = []
	output.diagnostic_selected.connect(func(entry: Dictionary) -> void: selected.append(entry))
	output.output_label.meta_clicked.emit(diagnostics[0])
	_check(selected.size() == 1 and selected[0].node_id == "map", "Clicking a diagnostic forwards its structured location")
	output.set_diagnostics([])
	_check("Invalid JSON" not in output.output_label.get_parsed_text(), "Resolved diagnostics disappear")
	var tree_panel: SceneTreePanel = load("res://editor/ui/panels/scene_tree_panel.tscn").instantiate()
	root.add_child(tree_panel)
	await process_frame
	var m := {"name": "Map", "w": 4, "h": 4, "cell_m": 1, "image_path": "", "scene_items": [], "visibility": {}}
	tree_panel.refresh(m)
	var root_row := tree_panel.tree.get_root()
	_check(root_row.get_button_count(0) == 2 and tree_panel._find_by_meta(root_row, "trigger").get_button_count(0) == 1, "Every node offers text while nonvisual rows omit visibility")
	tree_panel.set_node_diagnostics(diagnostics)
	MapLayers.set_visible(m, "map", false)
	tree_panel.update_visibility()
	_check(root_row.get_custom_color(0) == SceneTreePanel.ERROR_COLOR and "Invalid JSON" in root_row.get_tooltip_text(0), "Hidden errored nodes remain red and expose errors")
	tree_panel.set_node_diagnostics([])
	_check(root_row.get_custom_color(0) != SceneTreePanel.ERROR_COLOR and "Invalid JSON" not in root_row.get_tooltip_text(0), "Resolving an error restores visibility styling and tooltip")
	var script_ids: Array[String] = []
	tree_panel.script_requested.connect(func(id: String) -> void: script_ids.append(id))
	tree_panel._on_visibility_button(root_row, 0, SceneTreePanel.SCRIPT_BUTTON, MOUSE_BUTTON_LEFT)
	_check(script_ids == [""], "Root text button preserves the scene selection key")
	panel.queue_free()
	output.queue_free()
	tree_panel.queue_free()
	await _frames()
	var native := "--native" in OS.get_cmdline_user_args()
	var preview: WorkspacePreview = WorkspaceFixture.create_preview()
	root.add_child(preview)
	await _frames(20)
	if native:
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	await _frames()
	var workspace := preview.application.workspace
	var viewport := workspace.viewport_workspace
	var view := workspace.map_view
	var menu := workspace.menu_bar
	var original_map := view.map
	var original_texture: Texture2D = view.map.image_texture
	var view_id := view.get_instance_id()
	workspace.select_entity("")
	var manual_view := view.capture_view_state()
	manual_view.fit = false
	manual_view.cam = Vector2(72, -18)
	manual_view.zoom = 0.85
	view.restore_view_state(manual_view)
	await _frames()
	var camera := view.capture_view_state()
	var mode_events: Array[bool] = []
	viewport.workspace_mode_changed.connect(func(active: bool) -> void: mode_events.append(active))
	var bottom_height := viewport.bottom_dock.size.y
	menu.script_tab.pressed.emit()
	await _frames()
	_check(viewport.is_script_active() and viewport.script_panel.is_visible_in_tree() and not view.is_visible_in_tree(), "The top Script button switches the center from canvas to text")
	_check(menu.script_tab.button_pressed and not menu.edit_tab.button_pressed and mode_events == [true], "Script mode synchronizes top button state and reports its mode")
	_check(view.get_instance_id() == view_id and is_same(view.map, original_map) and view.map.image_texture == original_texture, "Entering Script retains the canvas instance, map dictionary and loaded texture")
	_check(view.capture_view_state() == camera and is_equal_approx(viewport.bottom_dock.size.y, bottom_height), "Entering Script preserves camera, selection, view flags and bottom dock height")
	_check(view.is_processing() and view.can_process(), "The hidden canvas remains able to process")
	view.show_terrain_conflict({"cell": Vector2i(1, 1), "layer": 1, "other_name": "Process probe"})
	var notice_time: float = view._terrain_notice_time
	await _frames()
	_check(view._terrain_notice_time < notice_time and not view.navigation_hint.tooltip_text.is_empty(), "The hidden canvas actually advances its process timer")
	view.clear_terrain_notice()
	_check(menu.view_menu.get_item_accelerator(menu.view_menu.get_item_index(1)) == 0 and menu.view_menu.get_item_accelerator(menu.view_menu.get_item_index(2)) == 0, "Script disables the plain G and C menu accelerators")
	var editor := viewport.script_panel.editor
	editor.set_caret_line(editor.get_line_count() - 1)
	editor.set_caret_column(editor.get_line(editor.get_caret_line()).length())
	editor.grab_focus()
	var old_text := editor.text
	await _type_letter(KEY_G, 103)
	await _type_letter(KEY_C, 99)
	_check(editor.text == old_text + "gc" and view.show_grid == camera.show_grid and view.show_coords == camera.show_coords, "Typing g and c reaches CodeEdit without toggling the background grid or coordinates")
	var draft := editor.text
	var caret := Vector2i(editor.get_caret_column(), editor.get_caret_line())
	menu.edit_tab.pressed.emit()
	await _frames()
	_check(not viewport.is_script_active() and view.is_visible_in_tree() and not viewport.script_panel.visible and menu.edit_tab.button_pressed and not menu.script_tab.button_pressed, "The top 2D button returns to the retained canvas")
	_check(view.get_instance_id() == view_id and view.capture_view_state() == camera and is_same(view.map, original_map) and view.map.image_texture == original_texture, "Returning to 2D restores the same instance, camera, map and texture without rebuilding")
	_check(editor.text == draft and Vector2i(editor.get_caret_column(), editor.get_caret_line()) == caret and root.gui_get_focus_owner() != editor, "Leaving Script preserves its draft and caret while releasing text focus")
	_check(menu.view_menu.get_item_accelerator(menu.view_menu.get_item_index(1)) == KEY_G and menu.view_menu.get_item_accelerator(menu.view_menu.get_item_index(2)) == KEY_C and mode_events == [true, false], "2D restores the grid and coordinate menu accelerators")
	viewport.show_script()
	await _frames()
	_check(editor.text == draft and Vector2i(editor.get_caret_column(), editor.get_caret_line()) == caret, "Returning to Script keeps its unapplied text and caret")
	workspace.scene_documents.discard_active()
	if native:
		DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	var canvas_resized := false
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600), Vector2i(1280, 720)]:
		var before_resize := view.capture_view_state()
		var world_center := (Vector2(before_resize.canvas_size) * 0.5 - Vector2(before_resize.cam)) / float(before_resize.zoom)
		root.size = dimensions
		await _frames(12)
		var bounds := viewport.script_panel.get_global_rect()
		var main_workspace: Control = viewport.script_panel.get_parent()
		for button in viewport.script_panel.get_node("Actions").get_children():
			_check(bounds.grow(1).encloses(button.get_global_rect()), "Script actions fit at " + str(dimensions))
		_check(viewport.script_panel.editor.size.y >= 120, "Script editor has usable center height at " + str(dimensions))
		_check(main_workspace.get_global_rect().grow(1).encloses(bounds) and not bounds.intersects(viewport.bottom_dock.get_global_rect()), "Script occupies the center and leaves bottom diagnostics independent at " + str(dimensions))
		var resized_view := view.capture_view_state()
		canvas_resized = canvas_resized or resized_view.canvas_size != before_resize.canvas_size
		var resized_world_center := (Vector2(resized_view.canvas_size) * 0.5 - Vector2(resized_view.cam)) / float(resized_view.zoom)
		_check(view.get_instance_id() == view_id and is_same(view.map, original_map) and view.map.image_texture == original_texture and world_center.is_equal_approx(resized_world_center) and view.zoom == camera.zoom, "Resizing in Script retains the canvas and the manual camera's map center at " + str(dimensions))
		_check(absf(view.size.x - main_workspace.size.x) < 1 and absf(view.size.y + viewport.toolbar.size.y - main_workspace.size.y) < 1, "The hidden canvas follows central workspace dimensions at " + str(dimensions))
		if native:
			root.get_texture().get_image().save_png("res://.godot/previews/node-script-%d.png" % dimensions.x)
	_check(canvas_resized, "A different window aspect ratio changes the hidden canvas layout while Script is active")
	root.size = Vector2i(1440, 900)
	await _frames()
	viewport.output_panel.set_diagnostics(diagnostics)
	workspace.tree_panel.set_node_diagnostics(diagnostics)
	viewport.show_output()
	await _frames()
	_check(viewport.is_script_active() and viewport.script_panel.is_visible_in_tree() and viewport.output_panel.is_visible_in_tree() and viewport.bottom_dock.get_page_count() == 3, "Output remains visible alongside Script without changing the central mode")
	if native:
		root.get_texture().get_image().save_png("res://.godot/previews/node-output-1440.png")
	var before_2d := view.capture_view_state()
	viewport.show_2d()
	await _frames()
	_check(view.capture_view_state() == before_2d and view.is_visible_in_tree() and viewport.output_panel.is_visible_in_tree(), "Returning to 2D after resizing preserves the updated camera and independent Output")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	print("Document UI verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
