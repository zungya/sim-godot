## Fixed calibration form, image-independent window sizing and fitted small images.
extends SceneTree
var checks := 0
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _frames(count := 8) -> void:
	for index in count:
		await process_frame

func _init() -> void:
	var window: GridInitWindow = load("res://editor/ui/workspace/grid_init_window.tscn").instantiate()
	root.add_child(window)
	await _frames()
	var desktop := DisplayServer.screen_get_usable_rect(root.current_screen)
	var expected_size := GridInitWindow.default_size_for_screen(desktop.size)
	_check(expected_size.x > 1100 and expected_size.y > 760, "Default calibration window is larger than the previous 1100 x 760 window")
	_check(window.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "Native window scales the UI uniformly on large and high-DPI displays")
	var baseline: Array[Rect2] = []
	var actual_size := Vector2i.ZERO
	for dimensions in [Vector2i(320, 180), Vector2i(2048, 256), Vector2i(256, 1536)]:
		var source := Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
		window.begin("layout-check.png", ImageTexture.create_from_image(source))
		await _frames()
		if actual_size == Vector2i.ZERO:
			actual_size = window.size
			if DisplayServer.get_name() != "headless":
				var rounding := (Vector2(window.size) - Vector2(expected_size)).abs()
				_check(rounding.x <= 1 and rounding.y <= 1, "Native window matches the desktop-based dimensions within Retina pixel rounding")
		_check(window.size == actual_size, "Image size does not change the window: %s" % dimensions)
		_check(is_equal_approx(window.get_node("%Sidebar").size.x, 320), "Form retains its fixed width: %s" % dimensions)
		var viewport := window.get_visible_rect()
		var nodes := [window.map_view, window.measure_button, window.real_length, window.cell_length, window.preview_button, window.offset_button, window.create_button, window.message]
		var rectangles: Array[Rect2] = []
		for node in nodes:
			var rectangle: Rect2 = node.get_global_rect()
			rectangles.append(rectangle)
			_check(viewport.grow(1).encloses(rectangle), "Form and canvas stay inside the window: " + str(node.name))
		if baseline.is_empty():
			baseline = rectangles
		else:
			_check(rectangles == baseline, "Changing image aspect does not move or resize the fields")
		var image_rect := Rect2(window.map_view.cam, Vector2(dimensions) * window.map_view.zoom)
		_check(Rect2(Vector2.ZERO, window.map_view.canvas.size).encloses(image_rect), "Fitted image remains completely visible: %s" % dimensions)
		if dimensions == Vector2i(320, 180):
			_check(window.map_view.zoom > 1, "Small images enlarge to the default fitted display size")
		window.get_node("%ActualSizeButton").pressed.emit()
		_check(is_equal_approx(window.map_view.zoom, 1), "100% restores the original pixel scale")
		window.get_node("%FitButton").pressed.emit()
		window.cancel()
	var large := Vector2i(3840, 2160)
	var suggested := GridInitWindow.default_size_for_screen(large)
	_check(absf(float(suggested.x * suggested.y) / (large.x * large.y) - 0.5) < 0.002, "Large desktops use approximately half their area")
	for desktop_size in [Vector2i(1280, 800), Vector2i(1440, 900), Vector2i(1920, 1080)]:
		var suggested_size := GridInitWindow.default_size_for_screen(desktop_size)
		_check(suggested_size.x <= desktop_size.x - 48 and suggested_size.y <= desktop_size.y - 64, "Window leaves room for system decorations on %s" % desktop_size)
	print("Grid window layout verification: ", checks, " checks, ", failures.size(), " failures · default ", expected_size)
	quit(0 if failures.is_empty() else 1)
