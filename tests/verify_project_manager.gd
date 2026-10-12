## Folder creation/opening, application navigation and persistence checks.
extends SceneTree
var checks := 0
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _frames(count := 6) -> void:
	for i in count:
		await process_frame

func _click_button(button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _click_add_tab(tabs: TabBar) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = tabs.global_position + tabs.get_tab_rect(tabs.tab_count - 1).get_center()
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _remove_fixture(path: String) -> void:
	for child in DirAccess.get_directories_at(path):
		_remove_fixture(path.path_join(child))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

func _init() -> void:
	var fixture := ProjectSettings.globalize_path("user://project_manager_checks_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(fixture)
	var app: EditorApplication = load("res://editor/application.tscn").instantiate()
	root.add_child(app)
	await _frames(12)
	var manager := app.project_manager
	var ed := app.workspace
	_check(app.scene_file_path == "res://editor/application.tscn", "Project manager checks use the normal application entry")
	_check(manager.is_visible_in_tree() and not app.project_area.visible and app.current_project.is_empty(), "Startup shows only the project manager")
	_check(not ed.can_process() and ed.map_view.map.is_empty(), "Hidden workspace is empty and does not process input")
	_check(ed.window_controller == app.window_controller and not ed.get_node("WindowController").enabled, "Application and workspace use a single window controller")
	for size in [Vector2i(960, 600), Vector2i(1024, 768), Vector2i(1440, 900), Vector2i(1080, 1920)]:
		root.size = size
		await _frames()
		var viewport := root.get_visible_rect().grow(1)
		_check(viewport.encloses(manager.get_node("Layout/Content/Main").get_global_rect()), "Manager cards fit at %s" % size)
	root.size = Vector2i(1440, 900)
	manager.get_node("%CreateButton").pressed.emit()
	await _frames(20)
	var dialog_size := manager.create_dialog.size
	await _frames(20)
	_check(manager.create_dialog.size == dialog_size and dialog_size.y <= 460, "Creation dialog stays compact and does not grow each frame")
	_check(manager.create_dialog.visible and manager.create_dialog.get_ok_button().disabled, "Create button opens a form with invalid confirmation disabled")
	manager.name_edit.text = "Cancelled project"
	manager.set_parent_folder(fixture)
	manager.create_dialog.get_cancel_button().pressed.emit()
	manager.create_dialog.hide()
	_check(not DirAccess.dir_exists_absolute(fixture.path_join("Cancelled project")) and app.current_project.is_empty(), "Cancelling creation writes no folder and stays on the manager")
	for name in ["", ".", "..", "../escaped", "a/b", "a\\b", "bad:name", "line\nbreak"]:
		var result := ProjectFolders.create(fixture, name)
		_check(not result.ok, "Invalid project name is rejected: %s" % name)
	var missing := fixture.path_join("missing-parent")
	_check(not ProjectFolders.create(missing, "Project").ok and not DirAccess.dir_exists_absolute(missing), "Missing parents are rejected without creating parent folders")
	var collision_file := FileAccess.open(fixture.path_join("Taken"), FileAccess.WRITE)
	collision_file.store_string("keep this file")
	collision_file.close()
	_check(not ProjectFolders.create(fixture, "Taken").ok and FileAccess.get_file_as_string(fixture.path_join("Taken")) == "keep this file", "File-name collision is rejected without overwriting a file")
	manager.show_create_dialog()
	manager.name_edit.text = "战棋 Project"
	manager.name_edit.text_changed.emit(manager.name_edit.text)
	manager.get_node("%BrowseButton").pressed.emit()
	_check(manager.parent_dialog.visible and manager.parent_dialog.file_mode == FileDialog.FILE_MODE_OPEN_DIR, "Browse opens a folder picker inside the creation form")
	manager.parent_dialog.dir_selected.emit(fixture)
	manager.parent_dialog.hide()
	var project_path := fixture.path_join("战棋 Project")
	_check(manager.target_label.text == project_path and not manager.create_dialog.get_ok_button().disabled, "Folder selection previews the final path and enables creation")
	manager.create_dialog.confirmed.emit()
	await _frames()
	_check(DirAccess.dir_exists_absolute(project_path) and DirAccess.get_files_at(project_path).is_empty(), "Creation makes a real empty project folder without a manifest or saved data")
	_check(app.project_area.is_visible_in_tree() and not manager.visible and app.current_project.path == project_path, "Successful creation enters the project workspace")
	_check(ed.project_path == project_path and ed.fs_panel.project_root == project_path and ed.fs_panel.tree.get_root().get_metadata(0) == project_path, "Workspace browses the selected project's root")
	_check(ed.map_view.map.is_empty() and ed.tree_panel.tree.get_root() == null and ed.inspector._selected_id.is_empty(), "New project opens with no map or selected object")
	_check(ed.toolbar.zoom_btn.disabled and ed.viewport_workspace.map_tabs.tab_count == 1 and ed.viewport_workspace.map_tabs.current_tab == -1, "New project keeps map editing controls disabled and shows only the + tab")
	_check(ed.status_bar.msg_lbl.text == "Project open · No map open" and ed.map_view.get_node("EmptyState/Content/Hint").text == "No map open in this project.", "Workspace empty state distinguishes an open project from no project")
	_check(app.get_node("%ProjectTitle").text == "战棋 Project" and app.get_node("%ProjectPath").text == project_path and "战棋 Project" in root.title, "Project name and path appear in the header and window title")
	_check(not ProjectFolders.create(fixture, "战棋 Project").ok, "Existing project folders cannot be overwritten by creation")
	var tabs := ed.viewport_workspace.map_tabs
	var canvas_create := ed.map_view.create_map_button
	var map_dialog := ed.new_map_dialog
	_check(tabs.is_visible_in_tree() and canvas_create.is_visible_in_tree() and not tabs.is_tab_disabled(0) and not canvas_create.disabled, "Both creation entries are available in a project's initial workspace")
	for size in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = size
		await _frames()
		_check(ed.map_view.get_global_rect().encloses(canvas_create.get_global_rect()) and ed.viewport_workspace.get_node("SceneHeader").get_global_rect().encloses(tabs.get_global_rect()), "Creation entries fit their canvas and header at %s" % size)
	_click_add_tab(tabs)
	await _frames(20)
	_check(map_dialog.visible and map_dialog.image_dialog.filters[0].begins_with("*.png"), "Tab entry opens PNG basemap options")
	map_dialog.dismiss()
	await _frames()
	_check(ed.map_view.map.is_empty() and not ed._dirty and DirAccess.get_files_at(project_path).is_empty(), "Cancelling options leaves the project untouched")
	_click_button(canvas_create)
	await _frames()
	_check(map_dialog.visible, "Canvas entry opens the same basemap options")
	map_dialog.dismiss()
	app.get_node("%SaveButton").pressed.emit()
	_check(FileAccess.file_exists(project_path.path_join("project.sim.json")) and not ed.has_unsaved_changes(), "Save button commits a real empty project manifest")
	ed.menu_bar.project_menu.id_pressed.emit(1)
	_check(not app.unsaved_dialog.visible and not ed.has_unsaved_changes(), "Project menu saves without a placeholder")
	app.get_node("%BackButton").pressed.emit()
	await _frames()
	_check(manager.visible and not ed.can_process() and app.current_project.is_empty(), "Back button returns to the manager and disables workspace input")
	_check(ed.project_path.is_empty() and ed.fs_panel.tree.get_root() == null and not ed._dirty, "Closing a project clears its context")
	manager.get_node("%OpenButton").pressed.emit()
	_check(manager.open_dialog.visible and manager.open_dialog.file_mode == FileDialog.FILE_MODE_OPEN_DIR and manager.open_dialog.access == FileDialog.ACCESS_FILESYSTEM, "Open button selects an existing filesystem folder")
	manager.open_dialog.hide()
	_check(manager.visible and app.current_project.is_empty(), "Cancelling open leaves the manager unchanged")
	_check(not manager.open_project(missing) and manager.error_dialog.visible and app.current_project.is_empty(), "Missing folders show an error without entering the workspace")
	manager.error_dialog.hide()
	var resource_file := FileAccess.open(project_path.path_join("notes.txt"), FileAccess.WRITE)
	resource_file.store_string("existing project content")
	resource_file.close()
	manager.open_dialog.dir_selected.emit(project_path + "/")
	await _frames()
	_check(app.current_project.path == project_path and ed.map_view.map.is_empty(), "An existing folder reopens into the initial workspace without auto-loading maps")
	_check(FileAccess.get_file_as_string(project_path.path_join("notes.txt")) == "existing project content", "Opening a project preserves its existing files")
	_check(ed.fs_panel.tree.get_root().get_child_count() == 2, "Opened project files appear in FileSystem")
	_check(tabs.is_visible_in_tree() and canvas_create.is_visible_in_tree() and tabs.tab_count == 1, "Reopening a project restores both map creation entries")
	for size in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = size
		await _frames()
		var viewport := root.get_visible_rect().grow(1)
		_check(viewport.encloses(ed.get_global_rect()) and viewport.encloses(app.get_node("%SaveButton").get_global_rect()), "Project header and workspace fit at %s" % size)
	root.size = Vector2i(960, 600)
	await _frames()
	_click_button(canvas_create)
	await _frames()
	_check(map_dialog.visible and root.get_visible_rect().grow(1).encloses(Rect2(map_dialog.position, map_dialog.size)), "Basemap options fit inside the smallest application window")
	ed.menu_bar.project_menu.id_pressed.emit(2)
	_check(manager.visible and app.current_project.is_empty(), "Close Project menu returns to the manager")
	_check(not map_dialog.visible and ed.map_view.map.is_empty(), "Closing the project dismisses an unfinished map creation form")
	_remove_fixture(fixture)
	print("Project manager verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
