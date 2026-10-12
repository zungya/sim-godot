## Full portable persistence, transactional failures and repairable disk corruption.
## godot --headless --path . -s res://tests/verify_project_store.gd
extends SceneTree

var checks := 0
var failures: Array[String] = []
var sandbox := ""

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _has_code(result: Dictionary, code: String) -> bool:
	for diagnostic in result.get("diagnostics", []):
		if diagnostic.get("code") == code:
			return true
	return false

func _make_map(source: String, name: String) -> Dictionary:
	var decoded := BasemapLoader.load_image(source)
	var m := GridCalibration.make_draft(source, ImageTexture.create_from_image(decoded.image))
	m.name = name
	m.w = 8
	m.h = 6
	m.cell = 4.0
	m.cell_m = 2.0
	m.meters_per_pixel = 0.5
	m.grid_visible = true
	m.image_offset = Vector2(2.5, -1.0)
	m.visibility = {"semantic": false, "image": true}
	for layer in MapLayers.ITEM_LAYERS:
		for type_name in MapLayers.NODE_TYPES[layer]:
			MapLayers.add_item(m, layer, type_name)
	var terrain := MapLayers.find_item(m, "item:terrain")
	TerrainRegion.set_preset(terrain, "ground_preset", m)
	TerrainRegion.apply_cells(terrain, m, [Vector2i(0, 0), Vector2i(7, 5)])
	TerrainRegion.set_attribute(terrain, "color", Color(0.3, 0.5, 0.8), m)
	TerrainRegion.set_attribute(terrain, "collision_layer", 1 << 31, m)
	TerrainRegion.set_attribute(terrain, "destroy_event_trigger", "eventTrigger", m)
	return m

func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for file in directory.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	for child in directory.get_directories():
		if directory.is_link(child):
			DirAccess.remove_absolute(path.path_join(child))
		else:
			_remove_tree(path.path_join(child))
	DirAccess.remove_absolute(path)

func _init() -> void:
	sandbox = ProjectSettings.globalize_path("user://store_check_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(sandbox)
	var project := sandbox.path_join("portable project")
	DirAccess.make_dir_absolute(project)
	var empty := ProjectStore.load_project(project)
	_check(empty.ok and empty.maps.is_empty() and not empty.fingerprint.is_empty(), "Folder-only project loads as empty with a conflict fingerprint")
	var source := sandbox.path_join("source.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.25, 0.5, 0.7, 0.5))
	image.save_png(source)
	var original_bytes := FileAccess.get_file_as_bytes(source)
	var first := _make_map(source, "Primary 场景")
	var second := _make_map(source, "Second 场景")
	second.w = 5
	second.h = 3
	var maps: Array[Dictionary] = [first, second]
	var saved := ProjectStore.save_project(project, maps, 1, empty.fingerprint)
	_check(saved.ok, "Multiple maps save together: " + str(saved.get("error", "")))
	if not saved.ok:
		_remove_tree(sandbox)
		quit(1)
		return
	_check(FileAccess.get_file_as_bytes(source) == original_bytes, "Saving leaves the external original image unchanged")
	_check(saved.node_paths[first.scene_uid].size() == SceneCodec.node_keys(first).size(), "Every fixed and item node receives a separate scene document")
	var manifest_path := project.path_join(ProjectStore.MANIFEST)
	var original_manifest := FileAccess.get_file_as_string(manifest_path)
	var manifest: Dictionary = JSON.parse_string(original_manifest)
	_check(manifest.version == 1 and manifest.scenes.size() == 2 and manifest.current_index == 1, "Versioned manifest retains scene order and selected tab")
	_check(manifest.assets.size() == 1 and not str(manifest.assets[0]).is_absolute_path(), "Matching basemaps are deduplicated into project-relative assets")
	var copied_image: String = saved.asset_paths[first.scene_uid]
	_check(FileAccess.get_file_as_bytes(copied_image) == original_bytes, "Project image is copied byte-for-byte")
	var image_document: Dictionary = JSON.parse_string(saved.raw_documents[first.scene_uid].image)
	_check(not JSON.stringify(image_document).contains(source), "Node documents do not retain an external absolute image path")
	DirAccess.remove_absolute(source)
	var loaded := ProjectStore.load_project(project)
	_check(loaded.ok and loaded.maps.size() == 2 and loaded.current_index == 1, "Project reopens all maps after original image deletion")
	if loaded.ok and loaded.maps.size() == 2:
		var restored: Dictionary = loaded.maps[0]
		_check(restored.name == first.name and restored.image_offset == first.image_offset and restored.image_texture is Texture2D, "Restored runtime map has original geometry and decoded image texture")
		_check(restored.image_path == copied_image and FileAccess.file_exists(restored.image_path), "Runtime image path resolves to the portable project copy")
		_check(restored.scene_items.size() == first.scene_items.size() and not MapLayers.is_visible(restored, "semantic") and MapLayers.is_visible(restored, "image"), "All layer item types and inherited visibility survive disk roundtrip")
		var terrain := MapLayers.find_item(restored, "item:terrain")
		_check(terrain.terrain_cells.has(Vector2i(7, 5)) and TerrainRegion.attributes(terrain).collision_layer == 1 << 31, "Terrain coordinates outside a resized map and collision bit 32 survive")
		_check(TerrainRegion.attributes(terrain).destroy_event_trigger == "eventTrigger", "Scene references survive separate node files")
	var stable_fingerprint: String = loaded.fingerprint
	var size_mismatch_maps: Array[Dictionary] = loaded.maps.duplicate(true)
	size_mismatch_maps[0].image_size = Vector2(99, 24)
	var size_mismatch := ProjectStore.save_project(project, size_mismatch_maps, 0, stable_fingerprint)
	_check(not size_mismatch.ok and _has_code(size_mismatch, "IMAGE_SIZE") and FileAccess.get_file_as_string(manifest_path) == original_manifest, "Saving a basemap with changed dimensions preserves the previous commit")
	var tracked_grid: String = project.path_join(saved.node_paths[first.scene_uid].grid)
	var grid_text := FileAccess.get_file_as_string(tracked_grid)
	_write(tracked_grid, grid_text.strip_edges().trim_suffix("}") + ",\n}\n")
	_check(_has_code(ProjectStore.load_project(project), "JSON_SYNTAX"), "Load rejects trailing commas instead of relying on Godot's permissive JSON parser")
	_write(tracked_grid, grid_text.replace("\"version\": 1", "\"version\": 1,\n\"version\": 1"))
	_check(_has_code(ProjectStore.load_project(project), "JSON_SYNTAX"), "Load rejects duplicate JSON object keys before decoding")
	_write(tracked_grid, grid_text)
	_write(tracked_grid, grid_text + "\n")
	var conflicted := ProjectStore.save_project(project, loaded.maps, 0, stable_fingerprint)
	_check(not conflicted.ok and _has_code(conflicted, "EXTERNAL_CHANGE"), "External node edits block save even when JSON remains valid")
	_check(FileAccess.get_file_as_string(manifest_path) == original_manifest and FileAccess.get_file_as_string(tracked_grid) == grid_text + "\n", "Conflict preserves both saved manifest and external edit")
	_write(tracked_grid, grid_text)
	var invalid_maps: Array[Dictionary] = loaded.maps.duplicate(true)
	invalid_maps[0].image_path = sandbox.path_join("missing.png")
	var missing_source := ProjectStore.save_project(project, invalid_maps, 0, stable_fingerprint)
	_check(not missing_source.ok and FileAccess.get_file_as_string(manifest_path) == original_manifest, "Missing source image fails without changing the last committed project")
	var new_map: Dictionary = loaded.maps[0].duplicate(true)
	new_map.erase("scene_uid")
	SceneCodec.ensure_identity(new_map)
	var blocked_uid: String = new_map.scene_uid
	_write(project.path_join("scenes").path_join(blocked_uid), "This file deliberately blocks a scene directory.")
	var blocked_maps: Array[Dictionary] = [loaded.maps[0], new_map]
	var blocked_save := ProjectStore.save_project(project, blocked_maps, 0, stable_fingerprint)
	_check(not blocked_save.ok and FileAccess.get_file_as_string(manifest_path) == original_manifest, "A staged node IO failure cannot switch the manifest to incomplete scenes")
	_check(ProjectStore.load_project(project).ok, "Last saved project remains usable after staging failure")
	DirAccess.remove_absolute(project.path_join("scenes").path_join(blocked_uid))
	# Syntax and IO corruption are reported together while the other scene loads.
	_write(tracked_grid, "{\n  \"broken\": [\n")
	var tracked_item: String = project.path_join(saved.node_paths[first.scene_uid]["item:terrain"])
	var item_text := FileAccess.get_file_as_string(tracked_item)
	DirAccess.remove_absolute(tracked_item)
	var corrupt := ProjectStore.load_project(project)
	_check(not corrupt.ok and corrupt.maps.size() == 1 and _has_code(corrupt, "JSON_SYNTAX") and _has_code(corrupt, "READ_NODE"), "Load reports multiple corrupted files and retains another valid scene")
	_check(corrupt.raw_documents[first.scene_uid].grid == "{\n  \"broken\": [\n" and corrupt.raw_documents[first.scene_uid]["item:terrain"] == "", "Broken text and missing document identities remain available for repair")
	_check(corrupt.scene_entries.size() == 2 and corrupt.recoverable_scenes.size() == 1, "Recovery metadata retains corrupt scene topology")
	_write(tracked_grid, grid_text)
	_write(tracked_item, item_text)
	DirAccess.remove_absolute(copied_image)
	var absent_image := ProjectStore.load_project(project)
	_check(not absent_image.ok and absent_image.diagnostics.size() >= 2, "Missing shared basemap reports errors for each affected scene")
	var copied_file := FileAccess.open(copied_image, FileAccess.WRITE)
	copied_file.store_buffer(original_bytes)
	copied_file.close()
	manifest.version = 999
	_write(manifest_path, JSON.stringify(manifest))
	_check(_has_code(ProjectStore.load_project(project), "PROJECT_VERSION"), "Unsupported project versions cannot be loaded silently")
	_write(manifest_path, "{ broken manifest")
	var malformed_manifest := ProjectStore.load_project(project)
	_check(_has_code(malformed_manifest, "JSON_SYNTAX") and malformed_manifest.manifest_text == "{ broken manifest" and not malformed_manifest.fingerprint.is_empty(), "Malformed manifest retains raw text and a fingerprint for repair without parser console errors")
	_write(manifest_path, original_manifest.strip_edges().trim_suffix("}") + ",\n}\n")
	_check(_has_code(ProjectStore.load_project(project), "JSON_SYNTAX"), "Manifest uses the same strict JSON grammar as node documents")
	manifest.version = 1
	manifest.scenes[0].nodes.grid = "../outside.simnode.json"
	_write(manifest_path, JSON.stringify(manifest))
	_check(_has_code(ProjectStore.load_project(project), "UNSAFE_PATH"), "Manifest traversal paths are rejected")
	_write(manifest_path, original_manifest)
	if OS.get_name() in ["macOS", "Linux"]:
		var link_project := sandbox.path_join("symlink project")
		DirAccess.make_dir_absolute(link_project)
		var link_output: Array = []
		OS.execute("/bin/ln", PackedStringArray(["-s", project.path_join("assets"), link_project.path_join("assets")]), link_output, true)
		var symlink_save := ProjectStore.save_project(link_project, loaded.maps)
		_check(not symlink_save.ok and not FileAccess.file_exists(link_project.path_join(ProjectStore.MANIFEST)), "Managed asset writes cannot follow symlinks outside the project")
		var link_node := project.path_join(saved.node_paths[first.scene_uid].grid)
		DirAccess.remove_absolute(link_node)
		OS.execute("/bin/ln", PackedStringArray(["-s", project.path_join(saved.node_paths[second.scene_uid].grid), link_node]), link_output, true)
		_check(_has_code(ProjectStore.load_project(project), "UNSAFE_PATH"), "Managed document reads cannot follow symlinks")
		DirAccess.remove_absolute(link_node)
		_write(link_node, grid_text)
	var second_saved := ProjectStore.save_project(project, loaded.maps, 0, stable_fingerprint)
	_check(second_saved.ok and second_saved.revision != saved.revision, "A subsequent save commits a new immutable scene revision")
	_check(FileAccess.file_exists(tracked_grid) and FileAccess.get_file_as_string(tracked_grid) == grid_text, "Successful save also preserves previous scene revisions for recovery")
	var first_save_project := sandbox.path_join("new external project")
	DirAccess.make_dir_absolute(first_save_project)
	var before_external := ProjectStore.load_project(first_save_project)
	_write(first_save_project.path_join(ProjectStore.MANIFEST), "{}")
	_check(_has_code(ProjectStore.save_project(first_save_project, [], -1, before_external.fingerprint), "EXTERNAL_CHANGE"), "New manifest created after opening an empty folder conflicts with first save")
	var resource_project := sandbox.path_join("resource image project")
	DirAccess.make_dir_absolute(resource_project)
	var resource_map := _make_map("res://tests/fixtures/workspace/example.png", "Repository fixture")
	var resource_maps: Array[Dictionary] = [resource_map]
	var resource_saved := ProjectStore.save_project(resource_project, resource_maps)
	_check(resource_saved.ok and ProjectStore.load_project(resource_project).ok, "Resource URI basemaps copy into ordinary portable project assets")
	_remove_tree(sandbox)
	print("Project store verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
