## Render the application or calibration using a caller-supplied image, with no preset map.
extends SceneTree

func _frames(count: int) -> void:
	for index in count:
		await process_frame

func _init() -> void:
	var arguments := OS.get_cmdline_user_args()
	var app: EditorApplication = null
	var preview: WorkspacePreview = null
	var ed: EditorWorkspace
	if "--startup" in arguments:
		preview = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
		root.add_child(preview)
	elif "--app" in arguments:
		app = load("res://editor/application.tscn").instantiate()
		root.add_child(app)
	else:
		ed = load("res://editor/workspace.tscn").instantiate()
		root.add_child(ed)
	await _frames(12)
	if preview != null:
		app = preview.application
		if not preview.startup_error.is_empty():
			push_error(preview.startup_error)
			quit(1)
			return
	if app != null:
		ed = app.workspace
	var output := "user://previews/workspace.png"
	var image_path := ""
	var measure_values := PackedStringArray()
	var real_m := ""
	var cell_m := "1"
	var image_offset := Vector2.ZERO
	for argument in arguments:
		if argument.begins_with("--project=") and app != null:
			if not app.project_manager.open_project(argument.trim_prefix("--project=")):
				quit(1)
				return
		elif argument.begins_with("--size="):
			var parts := argument.trim_prefix("--size=").split("x")
			if parts.size() != 2:
				quit(1)
				return
			ed.window_controller.set_window_size(Vector2i(int(parts[0]), int(parts[1])))
		elif argument.begins_with("--image="):
			image_path = argument.trim_prefix("--image=")
		elif argument.begins_with("--measure="):
			measure_values = argument.trim_prefix("--measure=").split(",")
		elif argument.begins_with("--real-length="):
			real_m = argument.trim_prefix("--real-length=")
		elif argument.begins_with("--cell-length="):
			cell_m = argument.trim_prefix("--cell-length=")
		elif argument.begins_with("--image-offset="):
			var xy := argument.trim_prefix("--image-offset=").split(",")
			if xy.size() == 2:
				image_offset = Vector2(float(xy[0]), float(xy[1]))
		elif argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	await _frames(8)
	var capture: Viewport = root
	if not image_path.is_empty():
		DirAccess.make_dir_recursive_absolute("user://render_preview")
		if ed.context.project_root.is_empty():
			if app != null:
				app.project_manager.open_project(ProjectSettings.globalize_path("user://render_preview"))
			else:
				ed.open_project(ProjectSettings.globalize_path("user://render_preview"))
		if not ed.new_map_dialog.load_basemap(image_path):
			quit(1)
			return
		var window := ed.grid_init_window
		await _frames(8)
		if measure_values.size() == 4:
			var start := Vector2(float(measure_values[0]), float(measure_values[1]))
			var end := Vector2(float(measure_values[2]), float(measure_values[3]))
			window.map_view.measurement_started.emit()
			window.map_view.measure_start = start
			window.map_view.measure_end = end
			window.map_view.measurement_finished.emit(start, end)
			window.real_length.text = real_m
			window.real_length.text_changed.emit(real_m)
			window.cell_length.text = cell_m
			window.cell_length.text_changed.emit(cell_m)
			window.preview_grid()
			window.map_view.offset_changed.emit(image_offset)
		if "--commit-grid" in arguments:
			window.finish()
		else:
			capture = window
	if "--create-dialog" in arguments and app != null:
		app.project_manager.show_create_dialog()
	if "--new-map-dialog" in arguments:
		ed.show_new_map_dialog()
	if "--focus" in arguments:
		ed.toggle_focus_mode()
	await _frames(12)
	DirAccess.make_dir_recursive_absolute("user://previews")
	var result := capture.get_texture().get_image().save_png(output)
	print("Screenshot: ", output, " · ", error_string(result))
	quit(0 if result == OK else 1)
