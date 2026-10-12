## Verify scaling, screen ratios, input coordinates and native display transitions.
## godot --headless --path . -s res://tests/verify_display.gd
## godot --path . -s res://tests/verify_display.gd -- --native
extends SceneTree
var checks := 0
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _frames(count := 8) -> void:
	for i in count:
		await process_frame

func _click_cell(ed: EditorWorkspace) -> void:
	var view := ed.map_view
	var logical := view.global_position + MapView.ORIGIN + view.cam + Vector2(5.5, 6.5) * float(view.map.cell) * view.zoom
	var screen := root.get_final_transform() * logical
	var event := InputEventMouseMotion.new()
	event.position = screen
	event.global_position = screen
	root.push_input(event)
	_check(view.scene.hover == Vector2i(5, 6), "Scaled mouse coordinates match calibrated cell indices at %s" % root.size)

func _settle_mode(ed: EditorWorkspace) -> void:
	var deadline := Time.get_ticks_msec() + 6000
	while ed.window_controller._display_transition_active and Time.get_ticks_msec() < deadline:
		await process_frame
	await create_timer(0.15).timeout
	await _frames()

func _native_modes(ed: EditorWorkspace) -> void:
	ed.window_controller.set_window_size(Vector2i(1280, 720))
	await _settle_mode(ed)
	var original := Rect2i(root.position, root.size)
	ed.window_controller.toggle_fullscreen()
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_FULLSCREEN, "Native fullscreen is entered")
	_check(ed.menu_bar.view_menu.is_item_checked(3), "Fullscreen menu reflects native mode")
	ed.window_controller.toggle_fullscreen()
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_WINDOWED, "Fullscreen returns to windowed mode")
	_check(root.size == original.size, "Exiting fullscreen restores window dimensions")
	_check(root.position == original.position, "Exiting fullscreen restores window position")
	ed.window_controller.toggle_fullscreen()
	ed.window_controller.toggle_fullscreen()
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_WINDOWED, "Rapid fullscreen toggles settle in the requested mode")
	_check(root.size == original.size and root.position == original.position, "Rapid fullscreen toggles retain window bounds")
	ed.window_controller.set_window_mode(Window.MODE_MAXIMIZED)
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_MAXIMIZED, "Native maximized mode is entered")
	ed.window_controller.toggle_fullscreen()
	await _settle_mode(ed)
	ed.window_controller.toggle_fullscreen()
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_MAXIMIZED, "Fullscreen entered from maximized returns to maximized")
	ed.window_controller.set_window_mode(Window.MODE_WINDOWED)
	await _settle_mode(ed)
	_check(root.size == original.size and root.position == original.position, "Restoring maximized mode retains the previous window bounds")
	ed.inspector.filter_edit.grab_focus()
	var event := InputEventKey.new()
	event.keycode = KEY_F11
	event.pressed = true
	root.push_input(event, true)
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_FULLSCREEN, "F11 works with a property field focused")
	ed.window_controller.toggle_fullscreen()
	ed.window_controller.toggle_fullscreen()
	ed.window_controller.set_window_size(Vector2i(1024, 768))
	await _settle_mode(ed)
	_check(root.mode == Window.MODE_WINDOWED, "Selecting a ratio preset exits fullscreen")
	_check(absf(float(root.size.x) / root.size.y - 4.0 / 3.0) < 0.005, "Native 4:3 window preset preserves its ratio")

func _init() -> void:
	var native := "--native" in OS.get_cmdline_user_args()
	var ed: EditorWorkspace = load("res://editor/workspace.tscn").instantiate()
	root.add_child(ed)
	await _frames(12)
	_check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS, "UI renders directly at target resolution")
	_check(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "Scaling preserves aspect and expands the layout")
	_check(not root.unresizable, "Native window is resizable")
	if native:
		await _native_modes(ed)
	else:
		var source := Image.create(640, 480, false, Image.FORMAT_RGBA8)
		var m := GridCalibration.make_draft("layout-check.png", ImageTexture.create_from_image(source))
		var result := GridCalibration.calculate(m.image_size, 100, 10, 1)
		for key in ["w", "h", "cell", "cell_m", "meters_per_pixel"]:
			m[key] = result[key]
		m.grid_visible = true
		ed.set_map(m)
		for dimensions in [Vector2i(960, 600), Vector2i(1024, 768), Vector2i(1280, 720),
			Vector2i(1440, 900), Vector2i(1680, 720), Vector2i(1080, 1080),
			Vector2i(1080, 1920), Vector2i(2560, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]:
			root.size = dimensions
			await _frames()
			var scale := root.get_final_transform().get_scale()
			_check(absf(scale.x - scale.y) <= maxf(scale.x, scale.y) * 0.001, "UI is not distorted at %s" % dimensions)
			var viewport := root.get_visible_rect()
			_check(ed.size.is_equal_approx(viewport.size), "Root fills the entire viewport at %s" % dimensions)
			_check(absf(viewport.size.x / viewport.size.y - float(root.size.x) / root.size.y) < 0.005,
				"There are no aspect-ratio bars at %s" % dimensions)
			for name in ["TopBar", "StatusBar", "LeftDock", "InspectorDock", "ViewportWorkspace"]:
				var rect: Rect2 = ed.get_node("%" + name).get_global_rect()
				_check(viewport.grow(1).encloses(rect), "%s is inside the viewport at %s" % [name, dimensions])
			var map_extent := Vector2(ed.map_view.map.w, ed.map_view.map.h) * float(ed.map_view.map.cell) * ed.map_view.zoom
			_check(Rect2(Vector2.ZERO, ed.map_view.canvas.size).grow(1).encloses(Rect2(ed.map_view.cam, map_extent)),
				"The fitted map stays visible at %s" % dimensions)
			_check(absf(ed.left_dock.scene_dock.size.y / (ed.get_node("%LeftDock").size.y - 6) - ed.left_dock.scene_ratio) < 0.01,
				"Scene/FileSystem split retains its ratio at %s" % dimensions)
			_click_cell(ed)
			ed.apply_tool("select")
			await _frames()
			_check(ed.toolbar.get_node("HBox").get_global_rect().end.x <= ed.map_view.get_global_rect().end.x + 1,
				"Canvas tools fit at %s" % dimensions)
			ed.apply_tool("select")
		for dimensions in MenuBarPanel.WINDOW_PRESETS:
			ed.menu_bar._size_menu.id_pressed.emit(MenuBarPanel.WINDOW_PRESETS.find(dimensions))
			await _frames()
			_check(root.size == dimensions, "Menu applies window size %s" % dimensions)
		root.size = Vector2i(1440, 900)
		await _frames()
		ed.get_node("%WorkspaceColumns").split_offset = 280
		ed.get_node("%InspectorSplit").split_offset = -350
		ed.get_node("%LeftDock").split_offset = 20
		ed.get_node("%LeftDock").dragged.emit(20)
		await _frames()
		var ratio: float = ed.left_dock.scene_ratio
		root.size = Vector2i(1024, 768)
		await _frames()
		_check(ed.get_node("%WorkspaceColumns").split_offset == 280 and ed.get_node("%InspectorSplit").split_offset == -350,
			"Resizing preserves user-adjusted sidebar widths")
		_check(absf(ed.left_dock.scene_dock.size.y / (ed.get_node("%LeftDock").size.y - 6) - ratio) < 0.01,
			"Resizing preserves the user-adjusted vertical dock ratio")
	print("Display verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	quit(0 if failures.is_empty() else 1)
