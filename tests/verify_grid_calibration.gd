## Real image/measurement input, display gating, navigation and transactional handoff.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _pixel(window: Window, view: MapView, world: Vector2) -> Color:
	var point := view.global_position + MapView.ORIGIN + view.cam + world * view.zoom
	return window.get_texture().get_image().get_pixelv(Vector2i(window.get_final_transform() * point))

func _drag_image(f: UIFixture, view: MapView, start: Vector2, end: Vector2, restart := false) -> void:
	var window := view.get_window()
	var offset: Vector2 = view.document.node("image").props.offset
	var a := view.global_position + MapView.ORIGIN + view.cam + (start + offset) * view.zoom
	var b := view.global_position + MapView.ORIGIN + view.cam + (end + offset) * view.zoom
	await f.move(a, window)
	f.mouse_button(a, true, window)
	if restart:
		check(not view.grid_enabled and not view.measurement_enabled and f.workspace.grid_init_window.create_button.disabled, "Starting another measurement hides the old line and grid")
	await f.move(b, window, b - a, true)
	f.mouse_button(b, false, window)
	await frames()

func _navigation(f: UIFixture, view: MapView) -> bool:
	var window := view.get_window()
	var point := view.global_position + MapView.ORIGIN + view.canvas.size * 0.5
	var cam := view.cam
	var calibration := NodeCodec.encode(view.document.node("image"))
	var key := InputEventKey.new()
	key.keycode = KEY_META if OS.get_name() == "macOS" else KEY_CTRL
	key.pressed = true
	f.send_event(key.duplicate(), window)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = point
	f.send_event(press.duplicate(), window)
	await f.move(point + Vector2(28, -16), window, Vector2(28, -16), true)
	var good := view.cam.is_equal_approx(cam + Vector2(28, -16))
	key.pressed = false
	f.send_event(key.duplicate(), window)
	cam = view.cam
	await f.move(point + Vector2(33, -9), window, Vector2(5, 7), true)
	good = good and view.cam == cam
	press.pressed = false
	press.position = view.global_position + Vector2(view.size.x + 40, view.size.y * 0.5)
	f.send_event(press.duplicate(), window)
	var wheel := InputEventMouseButton.new()
	wheel.position = point
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var zoom := view.zoom
	f.send_event(wheel.duplicate(), window)
	wheel.pressed = false
	f.send_event(wheel.duplicate(), window)
	wheel.pressed = true
	good = good and view.zoom == zoom
	key.pressed = true
	f.send_event(key.duplicate(), window)
	wheel.factor = 0.5
	var anchor := view.canvas_to_world(view.screen_to_canvas(point - view.global_position))
	f.send_event(wheel.duplicate(), window)
	wheel.pressed = false
	f.send_event(wheel.duplicate(), window)
	wheel.pressed = true
	good = good and is_equal_approx(view.zoom, zoom * sqrt(1.15)) and view.canvas_to_world(view.screen_to_canvas(point - view.global_position)).is_equal_approx(anchor)
	var gesture := InputEventPanGesture.new()
	gesture.position = point
	gesture.delta = Vector2(0, -1.5)
	zoom = view.zoom
	f.send_event(gesture.duplicate(), window)
	good = good and is_equal_approx(view.zoom, zoom * pow(1.15, 1.5))
	key.pressed = false
	f.send_event(key.duplicate(), window)
	zoom = view.zoom
	f.send_event(gesture.duplicate(), window)
	good = good and view.zoom == zoom and NodeCodec.encode(view.document.node("image")) == calibration
	gesture.meta_pressed = OS.get_name() == "macOS"
	gesture.ctrl_pressed = OS.get_name() != "macOS"
	f.send_event(gesture.duplicate(), window)
	good = good and is_equal_approx(view.zoom, zoom * pow(1.15, 1.5))
	var camera := view.cam
	press.position = point
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	f.send_event(press.duplicate(), window)
	await f.move(point + Vector2(18, 12), window, Vector2(18, 12))
	press.pressed = false
	f.send_event(press.duplicate(), window)
	good = good and view.cam == camera
	if OS.get_name() == "macOS":
		key.keycode = KEY_CTRL
		key.pressed = true
		f.send_event(key.duplicate(), window)
		zoom = view.zoom
		wheel.ctrl_pressed = true
		f.send_event(wheel.duplicate(), window)
		wheel.pressed = false
		f.send_event(wheel.duplicate(), window)
		key.pressed = false
		f.send_event(key.duplicate(), window)
		good = good and view.zoom == zoom
	view.reset_view()
	return good

func _cancel_measurement(f: UIFixture, view: MapView) -> void:
	var window := f.workspace.grid_init_window
	var before := f.snapshot(view.document)
	await f.click(window.measure_button)
	var a := view.global_position + MapView.ORIGIN + view.image_to_canvas(Vector2(50, 50))
	var b := view.global_position + MapView.ORIGIN + view.image_to_canvas(Vector2(150, 50))
	await f.move(a, window)
	f.mouse_button(a, true, window)
	await f.move(b, window, b - a, true)
	await frames()
	var preview_visible := true
	var pixel := Color.TRANSPARENT
	if f.native:
		pixel = _pixel(window, view, Vector2(100, 50))
		preview_visible = pixel.b > 0.95 and pixel.g > 0.7
	check(view.tool.active and f.snapshot(view.document) == before and preview_visible,
		"MeasureTool preview/draft: active=%s unchanged=%s pixel=%s" % [view.tool.active, f.snapshot(view.document) == before, pixel])
	f.key(KEY_ESCAPE, 0, false, window)
	f.mouse_button(b, false, window)
	check(not view.tool.active and f.snapshot(view.document) == before and not view.measurement_enabled
		and not window.real_length.editable and window.message.text.begins_with("Measure a straight line on the basemap first"), "Esc cancels measurement without returning endpoints or changing the draft")
	await f.click(window.measure_button)
	await f.click(window.measure_button)
	await f.move(a, window)
	f.mouse_button(a, true, window)
	var outside := view.global_position + Vector2(view.size.x + 20, a.y - view.global_position.y)
	f.mouse_button(outside, false, window)
	await frames()
	check(not view.tool.active and view.document.node("image").props.measure_end.x == view.document.node("image").props.size.x
		and view.measurement_enabled, "Releasing measurement outside the canvas clamps the image endpoint and finishes once")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false, Vector2i(641, 481))
	var original := FileAccess.get_file_as_bytes(f.image_path)
	var window := f.workspace.grid_init_window
	check(f.workspace.map_view.document == null and not window.visible, "An empty project has no draft or calibration")
	f.workspace.show_new_map_dialog()
	check(not f.workspace.new_map_dialog.load_basemap(f.image_path + ".missing") and not f.workspace.new_map_dialog.error_label.text.is_empty(), "Unreadable image input reports an error and stays in options")
	check(f.workspace.new_map_dialog.load_basemap(f.image_path), "A filesystem PNG loads without a Godot import")
	await frames()
	var view := window.map_view
	check(window.visible and window.force_native and view.scene_file_path == f.workspace.map_view.scene_file_path and f.context.documents.is_empty(), "Calibration uses a separate copy of the same canvas without committing a document")
	if f.native: check(not window.is_embedded() and window.get_window_id() != root.get_window_id(), "Calibration is an independent OS window")
	check(not view.grid_enabled and not view.measurement_enabled and not window.real_length.editable and window.preview_button.disabled and window.create_button.disabled, "Placeholder calibration is valid data but neither grid nor measurement is displayed")
	check(await _navigation(f, view), "Held platform navigation, modifier release, outside release, fractional wheel and gestures preserve calibration")
	await _cancel_measurement(f, view)
	await f.click(window.measure_button)
	await _drag_image(f, view, Vector2(50, 50), Vector2(150, 50))
	check(view.measurement_enabled and window.real_length.editable and not window.measure_button.button_pressed and view.document.node("image").props.measure_start.is_equal_approx(Vector2(50, 50)), "A completed image-pixel line is committed through the draft transaction")
	await f.type_text(window.real_length, "10")
	await f.type_text(window.cell_length, "0")
	check(window.preview_button.disabled and not view.grid_enabled, "Nonpositive lengths cannot preview")
	await f.type_text(window.cell_length, "0.01")
	check(window.preview_button.disabled and window.message.text.contains("10,000"), "An excessive cell count is rejected before preview")
	await f.type_text(window.cell_length, "1")
	check(not window.preview_button.disabled and not view.grid_enabled, "Valid lengths remain undisplayed until Preview")
	await f.click(window.preview_button)
	check(view.grid_enabled and view.document.grid_size() == Vector2i(65, 49) and is_equal_approx(view.document.cell_px(), 10.0) and not window.offset_button.disabled, "Preview commits rounded dimensions, calibrated spacing and ruler visibility")
	var positions := true
	for index in [-2, 0, 3]:
		positions = positions and is_equal_approx(view.grid_axis_position(index, true), MapView.ORIGIN.x + view.cam.x + index * view.document.cell_px() * view.zoom)
	check(positions and view.top_ruler.visible and view.left_ruler.visible, "Rulers and grid use the same positive and negative axis positions")
	if f.native:
		await frames()
		check(_pixel(window, view, Vector2(-15, -15)).is_equal_approx(EditorStyle.VIEWPORT_BG) and _pixel(window, view, Vector2(645, 485)).is_equal_approx(EditorStyle.GRID_BG), "Native preview keeps the canvas color outside the grid and black uncovered rounded cells")
	var cam := view.cam
	var cell := view.document.cell_px()
	await f.click(window.offset_button)
	await _drag_image(f, view, Vector2(200, 200), Vector2(180, 185))
	check(view.document.node("image").props.offset.is_equal_approx(Vector2(-20, -15)) and view.cam == cam and is_equal_approx(view.document.cell_px(), cell), "Image dragging updates the draft offset while retaining camera and spacing")
	if f.native:
		await frames()
		check(_pixel(window, view, Vector2(-10, -10)).is_equal_approx(EditorStyle.VIEWPORT_BG), "A negatively offset image is clipped at the grid boundary")
	await f.click(window.measure_button)
	await _drag_image(f, view, Vector2(50, 50), Vector2(250, 50), true)
	check(window.real_length.text.is_empty() and window.cell_length.text == "1" and not view.grid_enabled, "Redrawing replaces the measurement and resets length inputs")
	await f.type_text(window.real_length, "20")
	await f.click(window.preview_button)
	await f.type_text(window.cell_length, "2")
	check(not view.grid_enabled and window.create_button.disabled and not window.preview_button.disabled, "Editing lengths invalidates an existing preview")
	await f.click(window.preview_button)
	var expected := f.snapshot(view.document)
	await f.click(window.create_button)
	check(not window.visible and f.context.documents.size() == 1 and f.context.is_project_dirty() and f.workspace.map_view.has_grid(), "Confirmation activates one unsaved document and closes the draft")
	check(f.context.active.document.node("image").props.measure_end.is_equal_approx(Vector2(250, 50)) and f.context.active.document.node("image").props.offset.is_equal_approx(Vector2(-20, -15))
		and f.context.active.document.ids().size() == NodeTypes.FIXED_NODES.size() and f.context.active.document.node("image").props.path.begins_with("assets/"), "Handoff retains calibration and alignment and immediately imports a portable asset")
	check(FileAccess.get_file_as_bytes(f.image_path) == original and not FileAccess.file_exists(f.folder.path_join(ProjectStorage.MANIFEST)), "Creation preserves the source and leaves the manifest unsaved")
	f.workspace.new_map_dialog.load_basemap(f.image_path)
	await frames()
	window.cancel()
	check(f.context.documents.size() == 1 and not window.visible, "Cancel drops only the new draft")
	check(await _navigation(f, f.workspace.map_view), "The main canvas shares calibration navigation semantics")
	await f.finish("Grid calibration")
