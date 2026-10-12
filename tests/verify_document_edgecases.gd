## Recovery must retain every original node, and apply must retain valid geometry.
extends SceneTree

var checks := 0
var failures: Array[String] = []
var sandbox := ""

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func _frames(count := 6) -> void:
	for index in count: await process_frame

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _remove_tree(path: String) -> void:
	for child in DirAccess.get_directories_at(path): _remove_tree(path.path_join(child))
	for file in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

func _map(image_path: String, measured := false) -> Dictionary:
	var loaded := BasemapLoader.load_image(image_path)
	var m := GridCalibration.make_draft(image_path, ImageTexture.create_from_image(loaded.image))
	m.w = 8
	m.h = 6
	m.cell = 4.0
	m.cell_m = 2.0
	m.meters_per_pixel = 0.5
	m.grid_visible = true
	if measured:
		m.measure_start = Vector2.ZERO
		m.measure_end = Vector2(10, 0)
		m.real_length_m = 5.0
	MapLayers.add_item(m, "dynamicEntity", "character")
	return m

func _source(ed: EditorWorkspace, key: String, source: String) -> void:
	ed.scene_documents.show_script(key)
	ed.viewport_workspace.script_panel.text_edited.emit(source)

func _init() -> void:
	sandbox = ProjectSettings.globalize_path("user://document_edge_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(sandbox)
	var image_path := sandbox.path_join("source.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color("597492"))
	image.save_png(image_path)
	var project := sandbox.path_join("project")
	DirAccess.make_dir_absolute(project)
	var maps: Array[Dictionary] = [_map(image_path)]
	var saved := ProjectStore.save_project(project, maps)
	_check(saved.ok, "Edgecase fixture saves")
	var app: EditorApplication = load("res://editor/application.tscn").instantiate()
	root.add_child(app)
	await _frames()
	app.project_manager.open_project(project)
	var ed := app.workspace
	var m := ed.map_view.map
	var image_document: Dictionary = JSON.parse_string(ed.scene_documents.session.source_for(m, "image"))
	image_document.properties.image_size = [64, 24]
	_source(ed, "image", JSON.stringify(image_document))
	ed.scene_documents.apply_active()
	_check(m.image_size == Vector2(32, 24), "Applying image_size at an unchanged path keeps the previous valid runtime geometry")
	_check(not ed.scene_documents.session.node_diagnostics(m, "image").is_empty(), "Image geometry mismatch is diagnosed immediately on Apply")
	ed.open_project(project)
	var first: Dictionary = ed.maps[0]
	ed.add_map(_map(image_path))
	_check(ed.save_project(), "Two-map viewport-state fixture saves")
	ed.select_map(0)
	var grid_visibility: Dictionary = JSON.parse_string(ed.scene_documents.session.source_for(first, "grid"))
	grid_visibility.properties.visible = false
	_source(ed, "grid", JSON.stringify(grid_visibility))
	ed.select_map(1)
	_check(ed.save_project() and not ed.has_unsaved_changes(), "Saving an inactive scene's grid source leaves the project clean")
	ed.select_map(0)
	_check(not ed.map_view.show_grid and not MapLayers.is_local_visible(first, "grid") and not ed.has_unsaved_changes(), "Reopening an inactive saved tab cannot restore stale grid visibility from camera state")
	var uid: String = ed.map_view.map.scene_uid
	var character_path := ed.scene_documents.session.path_for(ed.map_view.map, "item:character")
	var character_text := FileAccess.get_file_as_string(character_path)
	var broken_type: Dictionary = JSON.parse_string(character_text)
	broken_type.type = "unknownCharacterType"
	_write(character_path, JSON.stringify(broken_type))
	var original_manifest := FileAccess.get_file_as_string(project.path_join(ProjectStore.MANIFEST))
	ed.open_project(project)
	m = ed.map_view.map
	var recovered_character := MapLayers.find_item(m, "item:character")
	_check(not recovered_character.is_empty() or ed.scene_documents._unrecoverable_load, "An invalid item type remains represented or explicitly blocks project saving")
	_check(not ed.scene_documents.session.all_diagnostics().is_empty(), "An invalid item type cannot disappear from Output during recovery reconciliation")
	_check(not ed.save_project() and FileAccess.get_file_as_string(project.path_join(ProjectStore.MANIFEST)) == original_manifest, "Saving a corrupt item cannot silently omit its document from the manifest")
	_write(project.path_join(ProjectStore.MANIFEST), original_manifest)
	_write(character_path, character_text)
	# Corrupting one document must not discard otherwise valid calibration text.
	var measured_project := sandbox.path_join("measured project")
	DirAccess.make_dir_absolute(measured_project)
	var measured_maps: Array[Dictionary] = [_map(image_path, true)]
	var measured_saved := ProjectStore.save_project(measured_project, measured_maps)
	_check(measured_saved.ok, "Measured fixture saves")
	uid = measured_maps[0].scene_uid
	var grid_path: String = measured_project.path_join(measured_saved.node_paths[uid].grid)
	var grid_text := FileAccess.get_file_as_string(grid_path)
	var original_image: String = measured_saved.raw_documents[uid].image
	_write(grid_path, "{ broken grid")
	ed.open_project(measured_project)
	m = ed.map_view.map
	var restored_image: Variant = JSON.parse_string(ed.scene_documents.session.source_for(m, "image"))
	_check(restored_image is Dictionary and restored_image.get("properties", {}).has("measure_end") and restored_image.properties.image_size == [32.0, 24.0], "Grid corruption retains valid image calibration text despite fallback grid dependencies")
	var changed_image: Dictionary = JSON.parse_string(original_image)
	changed_image.properties.image_offset = [9, 9]
	_source(ed, "image", JSON.stringify(changed_image))
	ed.scene_documents.discard_active()
	var discarded_image: Variant = JSON.parse_string(ed.scene_documents.session.source_for(m, "image"))
	_check(discarded_image is Dictionary and discarded_image.get("properties", {}).has("measure_end") and discarded_image.properties.image_offset == [0.0, 0.0], "Discarding recovery edits restores original disk text rather than placeholder properties")
	_check(ed.scene_documents.session.source_for(m, "grid") == "{ broken grid", "Discarding another recovery node preserves the original corrupt document for repair")
	_source(ed, "grid", grid_text)
	_check(ed.save_project(), "Repairing only the corrupted grid can save all original valid image data")
	var reopened := ProjectStore.load_project(measured_project)
	_check(reopened.ok and not reopened.maps.is_empty() and reopened.maps[0].get("measure_end") == Vector2(10, 0) and reopened.maps[0].get("real_length_m") == 5.0, "Calibration survives corrupt-grid recovery and repair without rewriting valid image properties")
	# Native focus dispatches this API; call it directly in headless verification.
	m = ed.map_view.map
	grid_path = ed.scene_documents.session.path_for(m, "grid")
	grid_text = FileAccess.get_file_as_string(grid_path)
	_write(grid_path, "{ external broken grid")
	ed.scene_documents.check_external_changes()
	m = ed.map_view.map
	_check(ed.scene_documents.session.source_for(m, "grid") == "{ external broken grid" and not ed.scene_documents.session.node_diagnostics(m, "grid").is_empty(), "Clean project synchronizes external invalid source into a repairable errored node")
	var grid_row := ed.tree_panel._find_by_meta(ed.tree_panel.tree.get_root(), "grid")
	_check(grid_row != null and grid_row.get_custom_color(0) == SceneTreePanel.ERROR_COLOR, "External invalid source marks its scene node red")
	_write(grid_path, grid_text)
	ed.open_project(measured_project)
	m = ed.map_view.map
	ed.scene_documents._on_name_changed("map", "Local-only name")
	var changed_grid: Dictionary = JSON.parse_string(grid_text)
	changed_grid.properties.w = 9
	_write(grid_path, JSON.stringify(changed_grid))
	ed.scene_documents.check_external_changes()
	_check(m.name == "Local-only name" and m.w == 8 and ed.has_unsaved_changes(), "Dirty project preserves its model when tracked files change externally")
	var before_failed_save := FileAccess.get_file_as_string(measured_project.path_join(ProjectStore.MANIFEST))
	_check(not ed.save_project() and FileAccess.get_file_as_string(measured_project.path_join(ProjectStore.MANIFEST)) == before_failed_save and FileAccess.get_file_as_string(grid_path) == JSON.stringify(changed_grid), "Dirty external change blocks save and preserves the disk edit")
	_write(grid_path, grid_text)
	ed.open_project(measured_project)
	# Removing an intentionally deleted broken scene must retire its diagnostics.
	m = ed.map_view.map
	DirAccess.remove_absolute(m.image_path)
	ed.open_project(measured_project)
	_check(not ed.scene_documents.session.all_diagnostics().is_empty(), "Missing image creates persistent recovery diagnostics")
	ed.request_tree_action("", "delete_map")
	ed._delete_map()
	_check(ed.maps.is_empty() and ed.has_unsaved_changes(), "Deleting the broken scene is an explicit unsaved project change")
	_check(ed.save_project() and ProjectStore.load_project(measured_project).ok and ProjectStore.load_project(measured_project).maps.is_empty(), "Deleted broken scene diagnostics do not prevent saving the remaining empty project")
	app.queue_free()
	await _frames(2)
	_remove_tree(sandbox)
	print("Document edgecase verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
