## End-to-end source/Inspector synchronization, save decisions and repairable errors.
extends VerifySuite

var sandbox := ""

func _write(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value)
	file.close()

func _source(ed: EditorWorkspace, key: String, text: String) -> void:
	ed.scene_documents.show_script(key)
	ed.viewport_workspace.script_panel.text_edited.emit(text)

func _map(path: String) -> Dictionary:
	var loaded := BasemapLoader.load_image(path)
	var m := GridCalibration.make_draft(path, ImageTexture.create_from_image(loaded.image))
	m.w = 8
	m.h = 6
	m.cell = 4.0
	m.cell_m = 2.0
	m.meters_per_pixel = 0.5
	m.grid_visible = true
	return m

func _init() -> void:
	sandbox = temp_dir("document_integration")
	var project := sandbox.path_join("project")
	DirAccess.make_dir_absolute(project)
	var path := sandbox.path_join("source.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color("445f80"))
	image.save_png(path)
	var app: EditorApplication = load("res://editor/application.tscn").instantiate()
	root.add_child(app)
	await frames()
	app.project_manager.open_project(project)
	var ed := app.workspace
	var documents := ed.scene_documents
	var panel := ed.viewport_workspace.script_panel
	ed.add_map(_map(path))
	var m := ed.map_view.map
	ed.request_tree_action("trigger", "eventTrigger")
	ed.request_tree_action("staticEntity", "terrain")
	var item := MapLayers.find_item(m, "item:terrain")
	TerrainRegion.set_preset(item, "wall_preset", m)
	TerrainRegion.apply_cells(item, m, [Vector2i(1, 1), Vector2i(2, 1)])
	TerrainRegion.set_attribute(item, "destroy_event_trigger", "eventTrigger", m)
	ed.mark_map_changed()
	check(ed.has_unsaved_changes() and ed._dirty, "Creating and editing a scene marks project and scene dirty")
	check(ed.save_project(), "Save commits a valid edited project")
	var manifest_path := project.path_join(ProjectStore.MANIFEST)
	var manifest := FileAccess.get_file_as_string(manifest_path)
	check(not ed.has_unsaved_changes() and not ed._dirty and not ed.viewport_workspace.map_tabs.get_tab_title(0).ends_with("(*)"), "Successful save clears all dirty state")
	check(m.image_path.begins_with(project + "/assets/") and m.image_texture is Texture2D, "Saved runtime scene uses the portable copied basemap")
	var uid: String = m.scene_uid
	var session := documents.session
	check(session.node_paths[uid].size() == 11, "Nine fixed nodes and both placed nodes own individual files")
	var terrain_path := session.path_for(m, "item:terrain")
	check(FileAccess.file_exists(terrain_path), "Node paths identify real saved files")
	check(ed.fs_panel.tree.get_root().get_child_count() >= 3, "FileSystem refresh exposes scene documents and assets")
	ed.inspector.terrain_name_changed.emit("item:terrain", "Wall group")
	var text: Dictionary = JSON.parse_string(session.source_for(m, "item:terrain"))
	check(text.properties.name == "Wall group", "Inspector name edits regenerate the node source")
	text.properties.name = "Text wall"
	text.properties.terrain_attributes.wall_preset.opacity = 0.4
	_source(ed, "item:terrain", JSON.stringify(text, "\t"))
	panel.apply_requested.emit()
	item = MapLayers.find_item(m, "item:terrain")
	check(item.name == "Text wall" and is_equal_approx(TerrainRegion.attributes(item).opacity, 0.4), "Valid source updates runtime properties")
	check(ed.inspector.terrain.name_edit.text == "Text wall" and is_equal_approx(ed.inspector.terrain.transparency.value, 60.0), "Valid source refreshes terrain Inspector")
	check(ed.viewport_workspace.is_script_active() and panel.is_visible_in_tree(), "Applying terrain source keeps Script open")
	check(ed.save_project(), "Applied source can be persisted")
	manifest = FileAccess.get_file_as_string(manifest_path)
	terrain_path = session.path_for(m, "item:terrain")
	var saved_terrain := FileAccess.get_file_as_string(terrain_path)
	_source(ed, "item:terrain", "{\n  invalid json\n}")
	await create_timer(0.4).timeout
	check(not session.all_diagnostics().is_empty() and session.all_diagnostics()[0].line == 2, "Debounced syntax validation retains the actual source line")
	var row := ed.tree_panel._find_by_meta(ed.tree_panel.tree.get_root(), "item:terrain")
	check(row.get_custom_color(0) == SceneTreePanel.ERROR_COLOR, "Invalid node is red in the scene tree")
	check(item.name == "Text wall" and panel.editor.text.contains("invalid json"), "Invalid source remains editable while the live scene stays valid")
	check(not ed.save_project() and FileAccess.get_file_as_string(manifest_path) == manifest and FileAccess.get_file_as_string(terrain_path) == saved_terrain, "Invalid source blocks saving without modifying the saved project")
	check(ed.viewport_workspace.is_script_active() and panel.is_visible_in_tree() and ed.viewport_workspace.output_panel.is_visible_in_tree(), "A failed save reveals Output alongside the active center Script editor")
	ed.viewport_workspace.output_panel.clear_log()
	check(ed.viewport_workspace.output_label.get_parsed_text().contains("JSON_SYNTAX"), "Clearing output retains active errors")
	ed.viewport_workspace.output_panel.diagnostic_selected.emit(session.all_diagnostics()[0])
	check(panel.editor.get_caret_line() == 1 and ed.viewport_workspace.is_script_active() and panel.is_visible_in_tree(), "Output errors navigate to source line and node")
	documents.discard_active()
	check(session.all_diagnostics().is_empty() and not ed.has_unsaved_changes(), "Discarding a bad draft restores the valid saved node and removes errors")
	text = JSON.parse_string(session.source_for(m, "item:terrain"))
	text.properties.terrain_attributes.wall_preset.destroy_event_trigger = "missing_trigger"
	_source(ed, "item:terrain", JSON.stringify(text))
	panel.apply_requested.emit()
	check(session.all_diagnostics()[0].code == "EVENT_REFERENCE" and TerrainRegion.attributes(item).destroy_event_trigger == "eventTrigger", "Invalid event references are diagnosed without changing Inspector data")
	documents.discard_active()
	var grid_doc: Dictionary = JSON.parse_string(session.source_for(m, "grid"))
	grid_doc.properties.visible = false
	_source(ed, "grid", JSON.stringify(grid_doc))
	panel.apply_requested.emit()
	check(not ed.map_view.show_grid and not MapLayers.is_local_visible(m, "grid"), "Source visibility wins over saved camera view state")
	check(ed.save_project(), "Grid visibility changes save")
	ed.select_entity("")
	ed.inspector.name_edit.grab_focus()
	ed.inspector.name_edit.text = "Keyboard map"
	var save_key := InputEventKey.new()
	save_key.keycode = KEY_S
	save_key.pressed = true
	save_key.meta_pressed = OS.get_name() == "macOS"
	save_key.ctrl_pressed = OS.get_name() != "macOS"
	app._input(save_key)
	check(m.name == "Keyboard map" and not ed.has_unsaved_changes() and ProjectStore.load_project(project).maps[0].name == "Keyboard map", "Keyboard Save commits the focused Inspector field before persistence")
	app.request_project_manager()
	check(app.project_manager.visible, "Saved project closes without an unsaved dialog")
	app.project_manager.open_project(project)
	m = ed.map_view.map
	item = MapLayers.find_item(m, "item:terrain")
	check(ed.maps.size() == 1 and item.name == "Text wall" and item.terrain_cells.size() == 2 and not ed.map_view.show_grid, "Reopening restores nodes, terrain geometry and visibility")
	check(m.image_texture is Texture2D and not ed.has_unsaved_changes(), "Reopened scene has a real basemap and clean baseline")
	ed.inspector.terrain_name_changed.emit("item:terrain", "Uncommitted")
	# Selection must be terrain for its authored inspector signal to be accepted.
	ed.select_entity("item:terrain")
	ed.inspector.terrain_name_changed.emit("item:terrain", "Uncommitted")
	app.request_project_manager()
	check(app.unsaved_dialog.visible and not app.project_manager.visible, "Closing a dirty project asks how to handle unsaved changes")
	app.unsaved_dialog.canceled.emit()
	app.unsaved_dialog.hide()
	check(ed.has_unsaved_changes() and MapLayers.find_item(m, "item:terrain").name == "Uncommitted", "Canceling close preserves the project and edits")
	app.request_revert()
	check(app.revert_dialog.visible, "Revert provides a concrete discard decision")
	app.revert_dialog.confirmed.emit()
	app.revert_dialog.hide()
	m = ed.map_view.map
	check(MapLayers.find_item(m, "item:terrain").name == "Text wall" and not ed.has_unsaved_changes(), "Revert restores the disk baseline")
	terrain_path = documents.session.path_for(m, "item:terrain")
	_write(terrain_path, "{\n broken disk node\n}")
	ed.select_entity("map")
	ed.inspector.node_name_changed.emit("map", "External conflict")
	check(not ed.save_project() and documents.session.io_diagnostics[0].code == "EXTERNAL_CHANGE", "External source edits block overwrite")
	app.show_project_manager()
	app.project_manager.open_project(project)
	m = ed.map_view.map
	check(ed.maps.size() == 1 and m.w == 8 and m.h == 6, "A damaged node leaves its scene available in recovery mode")
	check(not documents.session.all_diagnostics().is_empty(), "Corrupt disk source produces active diagnostics")
	documents.show_script("item:terrain")
	check(panel.editor.text.contains("broken disk node"), "Reopening keeps damaged original source editable")
	_source(ed, "item:terrain", saved_terrain)
	panel.apply_requested.emit()
	check(documents.session.all_diagnostics().is_empty() and MapLayers.find_item(m, "item:terrain").name == "Text wall", "Repairing damaged source restores its valid scene data")
	check(ed.save_project(), "Repaired scene persists successfully")
	app.show_project_manager()
	app.project_manager.open_project(project)
	check(not ed.has_unsaved_changes() and documents.session.all_diagnostics().is_empty(), "Repaired project reopens cleanly")
	app.queue_free()
	await frames()
	finish("Scene documents")
