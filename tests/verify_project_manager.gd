## Folder boundaries and navigation through the authored manager.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var app := f.application
	app.show_project_manager()
	var manager := app.project_manager
	check(manager.visible and not app.project_area.visible and not f.workspace.can_process() and f.context.documents.is_empty(), "Startup/navigation shows only the manager and stops the empty workspace")
	check(f.workspace.window_controller == app.window_controller and not f.workspace.get_node("WindowController").enabled, "The application has one active window controller")
	var fits := true
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		await frames()
		fits = fits and root.get_visible_rect().grow(1).encloses(manager.get_node("Layout/Content/Main").get_global_rect())
	check(fits, "Manager cards fit a representative and boundary window")
	root.size = Vector2i(1440, 900)
	await f.click(manager.get_node("%CreateButton"))
	check(manager.create_dialog.visible and manager.create_dialog.get_ok_button().disabled and manager.create_dialog.size.y <= 460, "Create opens a compact form with invalid confirmation disabled")
	manager.set_parent_folder(f.folder)
	await f.type_text(manager.name_edit, "Cancelled")
	await f.dialog_click(manager.create_dialog, manager.create_dialog.get_cancel_button())
	check(not DirAccess.dir_exists_absolute(f.folder.path_join("Cancelled")), "Cancel creates no folder")
	var rejected := true
	for name in ["", ".", "..", "../escape", "a/b", "a\\b", "bad:name", "line\nbreak"]:
		rejected = rejected and not ProjectFolders.create(f.folder, name).ok
	check(rejected and not ProjectFolders.create(f.folder.path_join("missing"), "Project").ok, "Invalid names and missing parents are rejected")
	var file := FileAccess.open(f.folder.path_join("Taken"), FileAccess.WRITE)
	file.store_string("keep")
	file.close()
	check(not ProjectFolders.create(f.folder, "Taken").ok and FileAccess.get_file_as_string(f.folder.path_join("Taken")) == "keep", "A file collision never overwrites data")
	await f.click(manager.get_node("%CreateButton"))
	await f.type_text(manager.name_edit, "战棋 Project")
	manager.set_parent_folder(f.folder)
	await f.dialog_click(manager.create_dialog, manager.create_dialog.get_ok_button())
	var folder := f.folder.path_join("战棋 Project")
	check(DirAccess.dir_exists_absolute(folder) and DirAccess.get_files_at(folder).is_empty() and f.context.project_root == folder, "Creation enters a real empty project without writing a manifest")
	check(app.get_node("%ProjectTitle").text == "战棋 Project" and f.workspace.fs_panel.tree.get_root().get_metadata(0) == folder and f.context.active == null, "Header and FileSystem use the project root with no selected document")
	check(not ProjectFolders.create(f.folder, "战棋 Project").ok, "An existing folder cannot be replaced")
	await f.click(f.workspace.map_view.create_map_button)
	check(f.workspace.new_map_dialog.visible and f.workspace.new_map_dialog.image_dialog.filters[0].begins_with("*.png"), "The empty canvas opens the basemap options")
	f.workspace.new_map_dialog.dismiss()
	check(not f.context.is_project_dirty() and DirAccess.get_files_at(folder).is_empty(), "Cancelling options leaves the project untouched")
	await f.click(app.get_node("%SaveButton"))
	check(ProjectStorage.load_project(folder).manifest_ok and not f.context.is_project_dirty(), "The Save button writes a real empty v2 manifest")
	await f.click(app.get_node("%BackButton"))
	check(manager.visible and f.context.project_root.is_empty() and f.workspace.fs_panel.tree.get_root() == null, "Back closes and clears the workspace")
	await f.click(manager.get_node("%OpenButton"))
	check(manager.open_dialog.visible and manager.open_dialog.file_mode == FileDialog.FILE_MODE_OPEN_DIR, "Open selects a filesystem directory")
	manager.open_dialog.hide()
	check(not manager.open_project(folder.path_join("missing")) and manager.error_dialog.visible and manager.visible, "Invalid folders show an error without entering a project")
	manager.error_dialog.hide()
	f.write(folder.path_join("notes.txt"), "keep notes")
	manager.open_project(folder + "/")
	check(f.context.project_root == folder and f.context.documents.is_empty() and FileAccess.get_file_as_string(folder.path_join("notes.txt")) == "keep notes", "Reopening normalizes the folder path and preserves its files")
	root.size = Vector2i(960, 600)
	await frames()
	await f.click(f.workspace.map_view.create_map_button)
	check(root.get_visible_rect().grow(1).encloses(Rect2(f.workspace.new_map_dialog.position, f.workspace.new_map_dialog.size)), "Basemap options fit the boundary window")
	app.request_project_manager()
	check(manager.visible and not f.workspace.new_map_dialog.visible and f.workspace.map_view.document == null, "Closing dismisses unfinished creation and clears the canvas")
	await f.finish("Project manager")
