extends VerifySuite
const WorkspaceFixture = preload("res://tests/helpers/workspace_fixture.gd")

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	check(path == "res://editor/application.tscn", "F5 starts the formal project manager entry")
	var application: EditorApplication = load(path).instantiate()
	root.add_child(application)
	await frames()
	check(application.project_manager.visible and not application.project_area.visible and application.workspace.context.documents.is_empty(), "The configured main scene starts at the manager without creating a project")
	application.queue_free()
	await frames()
	path = "res://tests/scenes/workspace_preview.tscn"
	var default_preview: WorkspacePreview = load(path).instantiate()
	check(default_preview.project_root == "user://workspace_preview_v10", "Standalone development preview uses the project format version 10 directory")
	default_preview.free()
	var original := FileAccess.get_file_as_bytes("res://tests/fixtures/workspace/example.png")
	var preview := WorkspaceFixture.create_preview(self)
	var folder := preview.project_root
	var image_path := preview.image_path
	root.add_child(preview)
	await frames(16)
	var workspace := preview.application.workspace
	var context := workspace.context
	var document := context.active.document
	check(preview.startup_error.is_empty() and not preview.application.project_manager.visible and context.documents.size() == 1, "Preview enters one active map in a v10 project without selection/calibration dialogs")
	check(document.display_name() == "example" and document.node("image").props.size == Vector2i(1080, 1080) and workspace.map_view.texture != null, "The example image reaches the retained canvas")
	check(document.grid_size() == Vector2i(45, 45) and document.node("grid").props.cell_m == 20.0 and workspace.map_view.has_measurement(), "Preview retains its grid, calibration and ruler data")
	check(workspace.inspector.get_node("%MapSize").text == "45 × 45" and workspace.map_view.top_ruler.visible, "Inspector and rulers show the initialized dimensions")
	var f := UIFixture.new(self)
	var tabs := workspace.viewport_workspace.map_tabs
	await f.pointer(tabs.global_position + tabs.get_tab_rect(1).get_center())
	check(workspace.new_map_dialog.visible and context.active.document == document, "The + entry preserves the example while creating another map")
	workspace.new_map_dialog.dismiss()
	context.edit("Saved preview", SceneOps.rename.bind("map", "Saved preview"))
	check(workspace.project_controller.save(), "A preview saves a real v10 project")
	preview.application.request_project_manager()
	check(preview.application.project_manager.visible and context.documents.is_empty(), "Back clears development sessions normally")
	preview.queue_free()
	await frames()
	preview = load(path).instantiate()
	preview.project_root = folder
	preview.image_path = image_path
	root.add_child(preview)
	await frames()
	check(preview.application.workspace.context.active.display_name() == "Saved preview" and not preview.application.workspace.context.is_project_dirty(), "A saved preview wins over the demo defaults on restart")
	preview.queue_free()
	await frames()
	var invalid_ok := true
	for missing in [true, false]:
		preview = WorkspaceFixture.create_preview(self)
		if missing: preview.image_path = "res://tests/fixtures/workspace/missing.png"
		else: preview.cell_length_m = 0.01
		root.add_child(preview)
		await frames()
		invalid_ok = invalid_ok and not preview.startup_error.is_empty() and preview.application.project_manager.visible and preview.application.workspace.context.documents.is_empty()
		preview.queue_free()
		await frames()
	check(invalid_ok and FileAccess.get_file_as_bytes("res://tests/fixtures/workspace/example.png") == original, "Invalid preview inputs create no partial documents and preserve the fixture")
	finish("Workspace preview")
