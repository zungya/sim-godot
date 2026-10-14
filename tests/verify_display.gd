## Aggregate aspect/layout checks; native window transitions stay behind --display.
extends VerifySuite

var _settled_mode := Window.MODE_WINDOWED

func _init() -> void: call_deferred("_run")

func _settle(expected: int) -> void:
	var deadline := Time.get_ticks_msec() + 6000
	while (root.mode != expected or _settled_mode != expected) and Time.get_ticks_msec() < deadline: await process_frame
	await create_timer(0.2).timeout
	await frames(20)

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var workspace := f.workspace
	_settled_mode = root.mode
	workspace.window_controller.transition_finished.connect(func(mode: int) -> void: _settled_mode = mode)
	check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND and not root.unresizable, "The native window preserves aspect, expands and remains resizable")
	var counts := {"fullscreen": 0, "maximize": 0}
	workspace.actions.triggered.connect(func(id: StringName) -> void:
		if id == &"view.fullscreen": counts.fullscreen += 1
		elif id == &"view.maximize": counts.maximize += 1)
	if "--native" in OS.get_cmdline_user_args():
		workspace.window_controller.set_window_size(Vector2i(1280, 720))
		await _settle(Window.MODE_WINDOWED)
		var bounds := Rect2i(root.position, root.size)
		workspace.window_controller.toggle_fullscreen()
		await _settle(Window.MODE_FULLSCREEN)
		check(root.mode == Window.MODE_FULLSCREEN and workspace.menu_bar.view_menu.is_item_checked(3), "Fullscreen and its menu agree")
		workspace.window_controller.toggle_fullscreen()
		await _settle(Window.MODE_WINDOWED)
		check(Rect2i(root.position, root.size) == bounds, "Leaving fullscreen restores the window bounds")
		workspace.window_controller.toggle_fullscreen()
		workspace.window_controller.toggle_fullscreen()
		await _settle(Window.MODE_WINDOWED)
		check(root.mode == Window.MODE_WINDOWED and Rect2i(root.position, root.size) == bounds, "Rapid fullscreen toggles settle without losing bounds")
		workspace.window_controller.set_window_mode(Window.MODE_MAXIMIZED)
		await _settle(Window.MODE_MAXIMIZED)
		workspace.window_controller.toggle_fullscreen()
		await _settle(Window.MODE_FULLSCREEN)
		workspace.window_controller.toggle_fullscreen()
		await _settle(Window.MODE_MAXIMIZED)
		check(root.mode == Window.MODE_MAXIMIZED, "Fullscreen entered from maximized returns to maximized")
		workspace.window_controller.set_window_mode(Window.MODE_WINDOWED)
		await _settle(Window.MODE_WINDOWED)
		check(Rect2i(root.position, root.size) == bounds, "Leaving maximized preserves window bounds")
		workspace.inspector.filter_edit.grab_focus()
		f.key(KEY_F11)
		await _settle(Window.MODE_FULLSCREEN)
		check(root.mode == Window.MODE_FULLSCREEN and counts.fullscreen == 1, "F11 dispatches once with a property field focused")
		workspace.window_controller.set_window_size(Vector2i(1024, 768))
		await _settle(Window.MODE_WINDOWED)
		check(root.mode == Window.MODE_WINDOWED and absf(root.size.x / float(root.size.y) - 4.0 / 3.0) < 0.005, "A size preset exits fullscreen and preserves its ratio")
		f.key(KEY_F10)
		await _settle(Window.MODE_MAXIMIZED)
		check(root.mode == Window.MODE_MAXIMIZED and counts.maximize == 1, "F10 dispatches one maximize with text focus")
		f.key(KEY_F10)
		await _settle(Window.MODE_WINDOWED)
		check(root.mode == Window.MODE_WINDOWED and counts.maximize == 2, "A second F10 restores windowed mode once")
		f.application.show_project_manager()
		f.key(KEY_F11)
		await _settle(Window.MODE_FULLSCREEN)
		check(root.mode == Window.MODE_FULLSCREEN and counts.fullscreen == 2, "Global F11 works while the project workspace is disabled")
		f.key(KEY_F11)
		await _settle(Window.MODE_WINDOWED)
		check(root.mode == Window.MODE_WINDOWED and counts.fullscreen == 3, "Project Manager F11 returns to windowed mode once")
	else:
		var fits := true
		var coordinates := true
		for size in [Vector2i(960, 600), Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1440, 900), Vector2i(1680, 720), Vector2i(1080, 1080), Vector2i(1080, 1920), Vector2i(2560, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]:
			root.size = size
			await frames()
			var scale := root.get_final_transform().get_scale()
			fits = fits and absf(scale.x - scale.y) < maxf(scale.x, scale.y) * 0.001
			for name in ["TopBar", "StatusBar", "LeftDock", "InspectorDock", "ViewportWorkspace"]:
				fits = fits and root.get_visible_rect().grow(1).encloses(workspace.get_node("%" + name).get_global_rect())
			var view := workspace.map_view
			fits = fits and Rect2(Vector2.ZERO, view.canvas.size).grow(1).encloses(view.grid_canvas_rect())
			var event := InputEventMouseMotion.new()
			event.position = root.get_final_transform() * f.cell_point(view, Vector2i(5, 6))
			root.push_input(event)
			coordinates = coordinates and view.scene.hover == Vector2i(5, 6)
		check(fits and coordinates, "All screen ratios preserve fitted panels, map geometry and scaled cell input")
		var presets := true
		for size in MenuBarPanel.WINDOW_PRESETS:
			workspace.window_controller.set_window_size(size)
			await frames()
			presets = presets and root.size == size
		check(presets, "Every public size preset preserves the requested ratio")
		root.size = Vector2i(1440, 900)
		await frames()
		workspace.get_node("%WorkspaceColumns").split_offset = 280
		workspace.get_node("%InspectorSplit").split_offset = -350
		var ratio := workspace.left_dock.scene_ratio
		root.size = Vector2i(1024, 768)
		await frames()
		check(workspace.get_node("%WorkspaceColumns").split_offset == 280 and workspace.get_node("%InspectorSplit").split_offset == -350
			and absf(workspace.left_dock.scene_dock.size.y / (workspace.left_dock.size.y - 6) - ratio) < 0.01, "Resize retains sidebar widths and the vertical dock ratio")
	await f.finish("Display")
