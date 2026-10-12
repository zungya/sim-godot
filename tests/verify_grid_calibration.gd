## Real PNG import, input-driven measurement, preview gating, alignment and handoff.
extends SceneTree
var checks := 0
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _frames(count := 6) -> void:
	for index in count:
		await process_frame

func _set_length(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)

func _point(view: MapView, image_point: Vector2) -> Vector2:
	return MapView.ORIGIN + view.cam + (image_point + Vector2(view.map.image_offset)) * view.zoom

func _pixel(window: Window, view: MapView, image_point: Vector2) -> Vector2i:
	return Vector2i(window.get_final_transform() * (view.global_position + _point(view, image_point)))

func _navigation_key() -> int:
	return KEY_META if OS.get_name() == "macOS" else KEY_CTRL

func _set_navigation_modifier(event: InputEventWithModifiers, pressed: bool) -> void:
	if OS.get_name() == "macOS":
		event.meta_pressed = pressed
	else:
		event.ctrl_pressed = pressed

func _navigate(window: Window, view: MapView, context: String) -> void:
	var point := MapView.ORIGIN + view.canvas.size * 0.5
	var position := view.global_position + point
	var camera := view.cam
	var offset: Vector2 = view.map.image_offset
	var measurement := [view.measure_start, view.measure_end, view.has_measurement()]
	var mode := view.interaction
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	_set_navigation_modifier(press, true)
	press.position = position
	window.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	_set_navigation_modifier(motion, true)
	motion.relative = Vector2(28, -16)
	motion.position = position + motion.relative
	window.push_input(motion, true)
	_check(view.cam.is_equal_approx(camera + motion.relative), context + ": platform modifier + left drag moves the camera")
	_check(view.map.image_offset == offset and [view.measure_start, view.measure_end, view.has_measurement()] == measurement and view.interaction == mode, context + ": camera movement preserves image alignment and measurement mode")
	var control := InputEventKey.new()
	control.keycode = _navigation_key()
	control.pressed = false
	window.push_input(control, true)
	camera = view.cam
	_set_navigation_modifier(motion, false)
	motion.relative = Vector2(5, 7)
	motion.position += motion.relative
	window.push_input(motion, true)
	_check(view.cam == camera and not view._panning, context + ": releasing the navigation modifier stops movement even while the mouse is held")
	press.pressed = false
	_set_navigation_modifier(press, false)
	press.position = Vector2.ZERO
	window.push_input(press, true)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = position
	var zoom := view.zoom
	window.push_input(wheel, true)
	_check(view.zoom == zoom, context + ": an unmodified wheel does not zoom")
	var anchor := view.canvas_to_world(view.screen_to_canvas(point))
	_set_navigation_modifier(wheel, true)
	window.push_input(wheel, true)
	_check(is_equal_approx(view.zoom, zoom * 1.15) and view.canvas_to_world(view.screen_to_canvas(point)).is_equal_approx(anchor), context + ": platform modifier + wheel zooms around the pointer without moving the world point beneath it")
	_check(view.map.image_offset == offset and [view.measure_start, view.measure_end, view.has_measurement()] == measurement, context + ": zoom preserves image offset and pixel measurements")
	view.reset_view()

func _native_navigation(window: Window, view: MapView, context: String) -> void:
	var point := MapView.ORIGIN + view.canvas.size * 0.5
	var position := view.global_position + point
	var offset: Vector2 = view.map.image_offset
	var measurement := [view.measure_start, view.measure_end, view.has_measurement()]
	var camera := view.cam
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = true
	mouse.position = position
	window.push_input(mouse, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(18, 12)
	motion.position = position + motion.relative
	window.push_input(motion, true)
	_check(view.cam == camera, context + ": an unmodified right click does not pan")
	mouse.pressed = false
	window.push_input(mouse, true)
	if OS.get_name() == "macOS":
		var old_control := InputEventKey.new()
		old_control.keycode = KEY_CTRL
		old_control.pressed = true
		window.push_input(old_control, true)
		mouse.pressed = true
		mouse.ctrl_pressed = true
		window.push_input(mouse, true)
		motion.ctrl_pressed = true
		window.push_input(motion, true)
		_check(view.cam == camera and not view._panning, context + ": macOS Control + right-click no longer navigates the camera")
		mouse.pressed = false
		mouse.ctrl_pressed = false
		window.push_input(mouse, true)
		var old_wheel := InputEventMouseButton.new()
		old_wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		old_wheel.pressed = true
		old_wheel.ctrl_pressed = true
		old_wheel.position = position
		var old_zoom := view.zoom
		window.push_input(old_wheel, true)
		old_control.pressed = false
		window.push_input(old_control, true)
		_check(view.zoom == old_zoom and not view._navigation_down, context + ": macOS Control key and Control-wheel do not activate navigation")
	var control := InputEventKey.new()
	control.keycode = _navigation_key()
	control.physical_keycode = _navigation_key()
	control.pressed = true
	window.push_input(control, true)
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	window.push_input(mouse, true)
	motion.ctrl_pressed = false
	window.push_input(motion, true)
	_check(view.cam.is_equal_approx(camera + motion.relative), context + ": held platform modifier pans even when mouse events omit modifier flags")
	mouse.pressed = false
	mouse.position = Vector2.ZERO
	window.push_input(mouse, true)
	_check(not view._panning, context + ": left-button release ends pan outside the canvas")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = position
	wheel.factor = 0.5
	var zoom := view.zoom
	var anchor := view.canvas_to_world(view.screen_to_canvas(point))
	window.push_input(wheel, true)
	_check(is_equal_approx(view.zoom, zoom * sqrt(1.15)) and view.canvas_to_world(view.screen_to_canvas(point)).is_equal_approx(anchor), context + ": native wheel strength and held platform modifier work even without mouse-event modifier flags")
	wheel.pressed = false
	window.push_input(wheel, true)
	_check(view._navigation_down, context + ": modifier-free native wheel release does not erase the held navigation modifier")
	var gesture := InputEventPanGesture.new()
	gesture.position = position
	gesture.delta = Vector2(0, -1.5)
	zoom = view.zoom
	window.push_input(gesture, true)
	_check(is_equal_approx(view.zoom, zoom * pow(1.15, 1.5)) and view.canvas_to_world(view.screen_to_canvas(point)).is_equal_approx(anchor), context + ": phased scrolling / trackpad gesture zooms around the pointer with the platform modifier held")
	control.pressed = false
	window.push_input(control, true)
	zoom = view.zoom
	window.push_input(gesture, true)
	_check(view.zoom == zoom, context + ": trackpad scrolling without the navigation modifier does not zoom")
	_set_navigation_modifier(gesture, true)
	window.push_input(gesture, true)
	_check(is_equal_approx(view.zoom, zoom * pow(1.15, 1.5)), context + ": native trackpad modifier flags also activate zoom without a separate key event")
	_check(view.map.image_offset == offset and [view.measure_start, view.measure_end, view.has_measurement()] == measurement, context + ": macOS native inputs preserve image alignment and measurement")
	view.reset_view()

func _measure(window: GridInitWindow, a: Vector2, b: Vector2) -> void:
	window.measure_button.button_pressed = true
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = window.map_view.global_position + _point(window.map_view, a)
	window.push_input(event, true)
	var motion := InputEventMouseMotion.new()
	motion.position = window.map_view.global_position + _point(window.map_view, b)
	window.push_input(motion, true)
	event.pressed = false
	event.position = motion.position
	window.push_input(event, true)

func _init() -> void:
	var folder := ProjectSettings.globalize_path("user://calibration_check_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_absolute(folder)
	var path := folder.path_join("floor-plan.png")
	var source := Image.create(641, 481, false, Image.FORMAT_RGBA8)
	source.fill(Color(0.1, 0.12, 0.15, 1))
	source.fill_rect(Rect2i(40, 40, 500, 350), Color(0.3, 0.34, 0.38, 1))
	_check(source.save_png(path) == OK, "PNG fixture is created outside the project")
	var app: EditorApplication = load("res://editor/application.tscn").instantiate()
	root.add_child(app)
	await _frames(12)
	var ed := app.workspace
	_check(ed.map_view.map.is_empty() and not ed.grid_init_window.visible, "Startup has no image or grid")
	ed.show_new_map_dialog()
	_check(not ed.new_map_dialog.visible, "No-project creation remains disabled")
	app.project_manager.open_project(folder)
	ed.show_new_map_dialog()
	_check(ed.new_map_dialog.visible, "Creation opens the source-image options")
	_check(not ed.new_map_dialog.load_basemap(folder.path_join("missing.jpg")) and ed.new_map_dialog.visible and not ed.new_map_dialog.error_label.text.is_empty(), "Unreadable files show an error without entering calibration")
	_check(ed.new_map_dialog.load_basemap(path), "External PNG can be loaded without importing a Godot resource")
	var window := ed.grid_init_window
	await _frames()
	_check(window.visible and not ed.new_map_dialog.visible and ed.map_view.map.is_empty(), "PNG selection opens the independent window and leaves the workspace uncommitted")
	_check(window.force_native and window.map_view.scene_file_path == ed.map_view.scene_file_path and window.map_view.scene_file_path == "res://editor/ui/canvas/map_view.tscn", "Native preview instances exactly the main canvas packed scene")
	if "--native" in OS.get_cmdline_user_args():
		_check(not window.is_embedded() and window.get_window_id() != root.get_window_id(), "Calibration is a separate operating-system window")
	_check(not window.real_length.editable and window.cell_length.text == "1" and window.preview_button.disabled and window.offset_button.disabled and window.create_button.disabled, "Initial calibration control states match the workflow")
	_check(window.map_view.map.image_size == Vector2(641, 481) and not window.map_view.has_grid(), "Initial canvas shows just the selected image")
	window.cell_length.grab_focus()
	window.measure_button.button_pressed = true
	_navigate(window, window.map_view, "Calibration")
	_native_navigation(window, window.map_view, "Calibration")
	_check(window._measured_px == 0 and not window.real_length.editable, "Camera navigation does not start a measurement or enable real length")
	_measure(window, Vector2(50, 50), Vector2(150, 50))
	_check(window.map_view.has_measurement() and is_equal_approx(window._measured_px, 100) and not window.measure_button.button_pressed, "Dragging creates a persistent image-pixel measurement and exits measurement mode")
	_check(window.real_length.editable and window.preview_button.disabled and window.offset_button.disabled, "A completed line enables only the real-length input")
	_set_length(window.real_length, "10")
	_set_length(window.cell_length, "0")
	_check(window.preview_button.disabled and not window.map_view.has_grid(), "Zero cell length cannot preview")
	_set_length(window.cell_length, "0.01")
	_check(window.preview_button.disabled and "10,000" in window.message.text and not window.map_view.has_grid(), "Excessive cell count warns without drawing a grid")
	_set_length(window.cell_length, "1")
	_check(not window.preview_button.disabled and not window.map_view.has_grid() and window.offset_button.disabled, "Valid lengths only precompute until preview is explicitly clicked")
	window.preview_button.pressed.emit()
	_check(window.map_view.has_grid() and window.map_view.map.w == 65 and window.map_view.map.h == 49 and is_equal_approx(window.map_view.map.cell, 10), "Preview produces calibrated cells rounded up to cover the entire image")
	_check(window.map_view.top_ruler.visible and window.map_view.left_ruler.visible and not window.offset_button.disabled, "Preview enables discrete rulers and image alignment")
	var grid_rect := window.map_view.grid_canvas_rect()
	_check(grid_rect.position == window.map_view.cam and grid_rect.size.is_equal_approx(Vector2(650, 490) * window.map_view.zoom), "Dark map rectangle covers the fixed rounded grid extent")
	for index in [-5, 0, 17, 65]:
		_check(is_equal_approx(window.map_view.grid_axis_position(index, true), MapView.ORIGIN.x + grid_rect.position.x + index * 10 * window.map_view.zoom), "Ruler and grid share X positions, including negative coordinates")
		_check(is_equal_approx(window.map_view.grid_axis_position(index, false), MapView.ORIGIN.y + grid_rect.position.y + index * 10 * window.map_view.zoom), "Ruler and grid share Y positions, including negative coordinates")
	if "--native" in OS.get_cmdline_user_args():
		await _frames()
		await RenderingServer.frame_post_draw
		var preview := window.get_texture().get_image()
		var outside := _pixel(window, window.map_view, Vector2(-15, -15))
		var inside := _pixel(window, window.map_view, Vector2(645, 485))
		_check(preview.get_pixelv(outside).is_equal_approx(EditorStyle.VIEWPORT_BG), "Outside grid renders the original Godot-style canvas color")
		_check(preview.get_pixelv(inside).is_equal_approx(EditorStyle.GRID_BG), "Uncovered grid cells render a black rectangle")
	window.offset_button.button_pressed = true
	_navigate(window, window.map_view, "Image alignment")
	_native_navigation(window, window.map_view, "Image alignment")
	var camera := window.map_view.cam
	var cell: float = window.map_view.map.cell
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_LEFT
	drag.pressed = true
	drag.position = window.map_view.global_position + _point(window.map_view, Vector2(100, 100))
	window.push_input(drag, true)
	var motion := InputEventMouseMotion.new()
	motion.position = drag.position + Vector2(-20, -15)
	motion.relative = Vector2(-20, -15)
	window.push_input(motion, true)
	drag.pressed = false
	window.push_input(drag, true)
	var offset: Vector2 = window.map_view.map.image_offset
	_check(offset.is_equal_approx(Vector2(-20, -15) / window.map_view.zoom) and window.map_view.cam == camera and window.map_view.map.cell == cell, "Image drag moves only the image while grid and camera remain fixed")
	if "--native" in OS.get_cmdline_user_args():
		await _frames()
		await RenderingServer.frame_post_draw
		var preview := window.get_texture().get_image()
		var cropped := _pixel(window, window.map_view, Vector2.ZERO)
		_check(preview.get_pixelv(cropped).is_equal_approx(EditorStyle.VIEWPORT_BG), "A negatively offset image is clipped to the grid rectangle")
	_measure(window, Vector2(50, 70), Vector2(250, 70))
	_check(is_equal_approx(window._measured_px, 200) and window.real_length.text.is_empty() and window.cell_length.text == "1", "Redrawing replaces the one line and resets length inputs")
	_check(not window.map_view.has_grid() and window.preview_button.disabled and window.offset_button.disabled and not window.offset_button.button_pressed and window.real_length.editable, "Redrawing invalidates preview, rulers and alignment state")
	_set_length(window.real_length, "20")
	window.preview_grid()
	_set_length(window.real_length, "30")
	_check(not window.map_view.has_grid() and window.offset_button.disabled and window.create_button.disabled and not window.preview_button.disabled, "Editing a length invalidates an existing preview and requires a fresh preview")
	_set_length(window.real_length, "20")
	window.preview_grid()
	var expected_cell: float = window.map_view.map.cell
	window.create_button.pressed.emit()
	await _frames()
	var m := ed.map_view.map
	_check(not window.visible and not m.is_empty() and m.image_path == path and m.cell == expected_cell and m.image_offset == offset, "Confirmed calibration transfers the same image, spacing and alignment to the main canvas")
	_check(not m.has("terrain") and not m.has("statics") and not m.has("actors") and MapValidation.check(m).is_empty(), "Created map contains no preset terrain or entities")
	_check(ed._dirty and ed.maps.size() == 1 and ed.viewport_workspace.map_tabs.current_tab == 0 and ed.viewport_workspace.map_tabs.tab_count == 2 and ed.map_view.has_grid(), "Creation activates the map tab and unsaved state while keeping the + tab")
	ed.inspector.filter_edit.grab_focus()
	_navigate(root, ed.map_view, "Workspace")
	_native_navigation(root, ed.map_view, "Workspace")
	_check(ed.has_unsaved_changes() and DirAccess.get_files_at(folder) == PackedStringArray(["floor-plan.png"]), "Calibration remains unsaved until an explicit project save")
	app.show_project_manager()
	app.project_manager.open_project(folder)
	ed.new_map_dialog.load_basemap(path)
	await _frames()
	window.close_requested.emit()
	_check(not window.visible and ed.map_view.map.is_empty(), "Closing the calibration window cancels without creating a map")
	ed.new_map_dialog.load_basemap(path)
	app.show_project_manager()
	_check(not window.visible and ed.map_view.map.is_empty() and not ed.can_process(), "Project close also dismisses the native preview")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	print("Grid calibration verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
