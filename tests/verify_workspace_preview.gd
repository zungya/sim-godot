## Verify the configured startup scene opens the real example workspace without dialogs.
extends SceneTree

const WorkspaceFixture = preload("res://tests/helpers/workspace_fixture.gd")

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

func _snapshot(path: String) -> Dictionary:
	var files := {}
	for file in DirAccess.get_files_at(path):
		files[path.path_join(file)] = FileAccess.get_sha256(path.path_join(file))
	for child in DirAccess.get_directories_at(path):
		files.merge(_snapshot(path.path_join(child)))
	return files

func _init() -> void:
	var scene_path := str(ProjectSettings.get_setting("application/run/main_scene"))
	_check(scene_path == "res://tests/scenes/workspace_preview.tscn", "F5 starts the development workspace scene")
	var scene: PackedScene = load(scene_path)
	var preview: WorkspacePreview = scene.instantiate()
	var original := FileAccess.get_file_as_bytes(preview.image_path)
	var original_folder := ProjectSettings.globalize_path(preview.image_path).get_base_dir()
	var original_files := _snapshot(original_folder)
	WorkspaceFixture.isolate(preview)
	var folder := preview.image_path.get_base_dir()
	var sandbox_image := preview.image_path
	root.add_child(preview)
	await _frames(16)
	var app := preview.application
	var ed := app.workspace
	_check(preview.startup_error.is_empty(), "Example PNG and grid initialize successfully")
	_check(app.scene_file_path == "res://editor/application.tscn", "Preview reuses the existing application packed scene")
	_check(app.project_area.is_visible_in_tree() and ed.can_process() and not app.project_manager.visible, "Startup enters the active workspace immediately")
	_check(ed.project_path == folder and app.current_project.path == folder, "The isolated example folder is the current project")
	_check(not ed.new_map_dialog.visible and not ed.grid_init_window.visible, "Quick startup skips image selection and calibration dialogs")
	_check(ed.maps.size() == 1 and ed.current_map_index == 0, "Exactly one example map is selected")
	var m := ed.map_view.map
	_check(m.get("name") == "example" and m.get("image_path") == preview.image_path, "The selected map uses the supplied example image")
	_check(m.get("image_size") == Vector2(1080, 1080) and m.get("image_texture") is Texture2D, "The real 1080 square image reaches the canvas")
	_check(m.get("w") == 45 and m.get("h") == 45 and m.get("cell_m") == 20.0, "Development grid is 45 by 45 with 20 metre cells")
	_check(ed.map_view.has_grid() and MapValidation.check(m).is_empty(), "Initialized grid passes the production validator")
	_check(ed.map_view.has_measurement() and m.get("image_offset") == Vector2.ZERO, "Calibration metadata and image alignment are retained")
	_check(ed.map_view.zoom > 0 and ed.map_view.top_ruler.visible and ed.map_view.left_ruler.visible, "The map fits the shared canvas with rulers")
	_check(ed.viewport_workspace.map_tabs.tab_count == 2 and ed.viewport_workspace.map_tabs.current_tab == 0, "Example and + tabs are present")
	_check(ed.inspector.get_node("%MapName").text == "example" and ed.inspector.get_node("%MapSize").text == "45 × 45", "Inspector shows the initialized map")
	ed.viewport_workspace.map_tabs.tab_selected.emit(1)
	await _frames()
	_check(ed.new_map_dialog.visible and ed.map_view.map == m, "Adding another map remains available and preserves the example")
	ed.new_map_dialog.dismiss()
	_check(not app.get_node("%SaveButton").disabled and not app.unsaved_dialog.visible, "Real project saving is available without an obsolete placeholder")
	app.get_node("%BackButton").pressed.emit()
	await _frames()
	_check(app.project_manager.is_visible_in_tree() and ed.maps.is_empty(), "Returning to project management clears the development map normally")
	app.project_manager.open_project(folder)
	_check(ed.maps.is_empty(), "Reopening the folder does not silently inject the development example again")
	# A saved development project must win over the demo configuration on the next startup.
	ed.add_map(m.duplicate(true))
	ed.inspector.node_name_changed.emit("map", "Saved preview project")
	_check(ed.save_project(), "The isolated preview can save a real project")
	preview.queue_free()
	await _frames()
	var restored: WorkspacePreview = scene.instantiate()
	restored.image_path = sandbox_image
	root.add_child(restored)
	await _frames(16)
	_check(restored.startup_error.is_empty() and restored.application.workspace.maps.size() == 1 and restored.application.workspace.map_view.map.name == "Saved preview project", "Preview startup restores an existing manifest instead of replacing it with the demo")
	_check(restored.application.workspace.map_view.map.image_path.begins_with(folder + "/assets/") and not restored.application.workspace.has_unsaved_changes(), "Restored preview uses portable saved assets and a clean baseline")
	restored.queue_free()
	await _frames()
	for setting in ["missing_image", "excessive_grid"]:
		var invalid: WorkspacePreview = scene.instantiate()
		if setting == "missing_image":
			invalid.image_path = "res://tests/fixtures/workspace/missing.png"
		else:
			WorkspaceFixture.isolate(invalid)
			invalid.cell_length_m = 0.01
		root.add_child(invalid)
		await _frames()
		_check(not invalid.startup_error.is_empty() and invalid.application.project_manager.is_visible_in_tree(), "Invalid preview configuration leaves project management available: " + setting)
		_check(invalid.application.workspace.maps.is_empty(), "Invalid preview does not submit a partial map: " + setting)
		invalid.queue_free()
		await _frames()
	_check(FileAccess.get_file_as_bytes("res://tests/fixtures/workspace/example.png") == original and _snapshot(original_folder) == original_files, "Preview tests preserve the repository image and any user project files")
	print("Workspace preview verification: ", checks, " checks, ", failures.size(), " failures")
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
