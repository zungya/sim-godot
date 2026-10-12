## Multiple map creation, cancellation, tab input, independent views and canvas footer.
extends VerifySuite

func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _click_tab(tabs: TabBar, index: int) -> void:
	_click(tabs.global_position + tabs.get_tab_rect(index).position + Vector2(24, tabs.size.y * 0.5))

func _create(ed: EditorWorkspace, path: String, real_m: float) -> void:
	var previous_count := ed.maps.size()
	var previous_map := ed.map_view.map
	check(ed.new_map_dialog.load_basemap(path), "Source image loads for map %d" % (previous_count + 1))
	var window := ed.grid_init_window
	await frames()
	check(window.visible and ed.maps.size() == previous_count and ed.map_view.map == previous_map, "Calibration leaves all existing maps in place")
	window.map_view.measure_start = Vector2(50, 50)
	window.map_view.measure_end = Vector2(150, 50)
	window.map_view._has_measurement = true
	window._on_measurement_finished(100)
	window.real_length.text = str(real_m)
	window.real_length.text_changed.emit(window.real_length.text)
	window.preview_button.pressed.emit()
	check(not window.create_button.disabled, "Calibration produces a valid new map")
	window.create_button.pressed.emit()
	await frames()
	check(ed.maps.size() == previous_count + 1 and ed.current_map_index == previous_count, "Confirmation appends and selects a new map")

func _init() -> void:
	var folder := temp_dir("map_tabs_check")
	var path := folder.path_join("floor-plan.png")
	var image := Image.create(640, 480, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	image.save_png(path)
	var app: EditorApplication = load("res://editor/application.tscn").instantiate()
	root.add_child(app)
	await frames(12)
	app.project_manager.open_project(folder)
	await frames()
	var ed := app.workspace
	var tabs := ed.viewport_workspace.map_tabs
	check(tabs.tab_count == 1 and tabs.current_tab == -1 and tabs.get_tab_title(0) == "+", "Empty workspace contains an unselected + tab")
	_click_tab(tabs, 0)
	await frames()
	check(ed.new_map_dialog.visible and tabs.current_tab == -1, "Clicking + opens creation without selecting a fake map")
	await _create(ed, path, 10)
	check(tabs.tab_count == 2 and tabs.get_tab_title(1) == "+" and tabs.get_tab_button_icon(0) != null, "First map has an inline info button followed by +")
	var selected_width := tabs.get_tab_rect(0).size.x
	ed.map_view.zoom_step(1.4)
	ed.map_view.cam += Vector2(27, -13)
	ed.set_grid(false)
	ed.set_coords(true)
	ed.select_entity("grid")
	ed.map_view.map.image_offset = Vector2(-12, -9)
	ed.mark_map_changed()
	var first := ed.map_view.map
	var first_view := ed.map_view.capture_view_state()
	_click_tab(tabs, 1)
	await frames()
	check(ed.new_map_dialog.visible and tabs.current_tab == 0 and ed.map_view.map == first, "+ remains usable with an open map and preserves its selection")
	ed.new_map_dialog.dismiss()
	check(ed.maps.size() == 1 and ed.map_view.cam == first_view.cam, "Cancelling source options preserves the existing map and camera")
	ed.new_map_dialog.load_basemap(path)
	await frames()
	ed.grid_init_window.close_requested.emit()
	check(ed.maps.size() == 1 and ed.map_view.map == first and ed.map_view.zoom == first_view.zoom, "Cancelling a second calibration leaves the current map untouched")
	await _create(ed, path, 15)
	check(first.cell != ed.map_view.map.cell and first.image_offset == Vector2(-12, -9), "Maps retain independent calibration and image alignment")
	check(ed.maps[0].name == "floor-plan" and ed.maps[1].name == "floor-plan (2)", "Repeated basemaps receive distinct tab names")
	check(tabs.get_tab_button_icon(0) == null and tabs.get_tab_button_icon(1) != null and tabs.get_tab_rect(0).size.x < selected_width, "Inactive tab loses its info button and becomes narrower")
	ed.map_view.zoom_step(1.2)
	ed.map_view.cam += Vector2(-33, 14)
	var second := ed.map_view.map
	var second_view := ed.map_view.capture_view_state()
	_click_tab(tabs, 0)
	await frames()
	check(ed.current_map_index == 0 and ed.map_view.map == first, "Mouse input switches back to the first map")
	_click_tab(tabs, 0)
	check(tabs.current_tab == 0 and ed.current_map_index == 0, "Clicking the active map keeps its tab selected")
	check(ed.map_view.cam.is_equal_approx(first_view.cam) and is_equal_approx(ed.map_view.zoom, first_view.zoom), "First map restores its pan and zoom")
	check(not ed.map_view.show_grid and ed.map_view.show_coords and ed.map_view.scene.selected == "grid", "First map restores view toggles and selection")
	check(ed._dirty and tabs.get_tab_title(0).ends_with("(*)") and tabs.get_tab_title(1).ends_with("(*)"), "Each map keeps its own unsaved marker")
	check(tabs.get_tab_button_icon(0) != null and tabs.get_tab_button_icon(1) == null and tabs.get_tab_rect(0).size.x > tabs.get_tab_rect(1).size.x - 40, "Only the selected tab exposes its inline info button")
	# The native TabBar uses the OS cursor for button hover; verify its action signal here.
	tabs.tab_button_pressed.emit(0)
	await frames()
	check(ed.get_node("InfoDialog").visible and ed.get_node("InfoDialog").dialog_text.begins_with(first.name), "Inline info button opens information for the selected map")
	ed.get_node("InfoDialog").hide()
	_click_tab(tabs, 1)
	await frames()
	check(ed.map_view.map == second and ed.map_view.cam.is_equal_approx(second_view.cam) and is_equal_approx(ed.map_view.zoom, second_view.zoom), "Second map restores its own independent view")
	var bar: Control = ed.map_view.get_node("NavigationBar")
	var hint: Label = bar.get_node("Row/Hint")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		check(not bar.get_global_rect().intersects(ed.map_view.canvas.get_global_rect()) and bar.get_global_rect().grow(1).encloses(hint.get_global_rect()), "Camera instructions occupy a separate footer outside the canvas at %s" % dimensions)
		check(root.get_visible_rect().grow(1).encloses(tabs.get_global_rect()), "Map tabs fit the workspace at %s" % dimensions)
		check(hint.text.contains("Command" if OS.get_name() == "macOS" else "Ctrl"), "Footer shows the correct platform modifier")
	_click_tab(tabs, 2)
	await frames()
	await _create(ed, path, 12)
	check(tabs.tab_count == 4 and tabs.get_tab_title(3) == "+" and ed.maps[2].name == "floor-plan (3)", "Third map appends before the always-last + tab")
	app.show_project_manager()
	check(ed.maps.is_empty() and ed.current_map_index == -1 and tabs.tab_count == 1 and tabs.is_tab_disabled(0), "Closing a project clears all map tabs and disables creation")
	app.project_manager.open_project(folder)
	check(ed.maps.is_empty() and tabs.current_tab == -1, "Reopening retains an empty workspace because maps were not saved")
	check(DirAccess.get_files_at(folder) == PackedStringArray(["floor-plan.png"]), "Multiple-map creation writes no project data")
	finish("Map tabs")
