extends VerifySuite

func _write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _text(path: String, text: String) -> void:
	_write(path, text.to_utf8_buffer())

func _has(items: Array[Diagnostic], code: String, id := "") -> bool:
	for item in items:
		if item.code == code and (id.is_empty() or item.node_id == id): return true
	return false

func _edit(doc: SceneDocument, build: Callable) -> void:
	var tx := SceneTransaction.new(doc, "Storage fixture")
	build.call(tx)
	check(tx.validate().is_empty(), "Fixture edits use validated transactions")
	var edit := tx.commit()
	if edit != null: edit.apply(doc)

func _scene(asset: AssetImportResult, name: String) -> SceneSnapshot:
	var scene := SceneSnapshot.new()
	var doc := SceneDocument.create(name, asset.relative_path, asset.image.get_size(), Vector2.ZERO, Vector2(16, 0), 8.0, 2.0, 8, 6)
	_edit(doc, func(tx: SceneTransaction):
		for fixed in NodeTypes.FIXED_NODES:
			for type in NodeTypes.item_types_for(fixed.id): SceneOps.add_node(tx, NodeTypes.item_parent(type), type)
		SceneOps.add_node(tx, "staticEntity", &"terrain"))
	_edit(doc, func(tx: SceneTransaction):
		InteractionFixture.populate(tx)
		SceneOps.set_terrain_kind(tx, "terrain", "wall_preset")
		tx.set_value("terrain", "collision_layer", 1 << 31)
		tx.set_value("terrain", "collision_mask", 4294967295)
		tx.set_value("terrain", "destroy_event_trigger", "eventTrigger")
		tx.set_value("terrain", "pass_event", "passEvent")
		tx.set_value("eventTrigger", "events", ["signalEvent", "passEvent"])
		tx.set_value("object", "position", Vector2i(2, 2))
		tx.set_value("object", "can_be_picked", false)
		tx.set_value("object", "pickup_event_trigger", "eventTrigger")
		tx.set_value("object", "destroy_event_trigger", "eventTrigger")
		tx.set_value("object", "custom_properties", [{"key": "type", "value": "medkit"}, {"key": "uses", "value": "3"}])
		tx.set_value("area", "cells", {Vector2i.ONE: true, Vector2i(7, 5): true})
		tx.set_value("area", "collision_mask", 4294967295)
		tx.set_value("timer", "interval", 7)
		tx.set_value("timer", "events", ["passEvent", "signalEvent"])
		tx.set_value("signalEvent", "signals", [{"target": "noticeCli", "payload": {"message": "警报测试"}}, {"target": "noticeCli", "payload": {"message": "第二条"}}])
		tx.set_value("detection", "cells", {Vector2i(1, 1): true, Vector2i(7, 5): true})
		tx.set_value("detection", "collision_mask", 4294967295)
		tx.set_value("detection", "enemy_enter_event_trigger", "eventTrigger")
		tx.set_value("detection", "enemy_exit_event_trigger", "eventTrigger")
		tx.set_value("jump", "start", Vector2i(1, 1))
		tx.set_value("jump", "end", Vector2i(7, 5))
		tx.set_value("jump", "quota_cost", 100)
		tx.set_value("camera", "position", Vector2i(3, 2))
		tx.set_value("character", "position", Vector2i(4, 2))
		tx.set_value("character", "faction", "blue")
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "actions", [{"name": "jump"}, {"name": "destroy"}, {"name": "wait", "quota": 2}, {"name": "pick", "quota": 7}])
		tx.set_value("character", "quota", 3)
		tx.set_value("character", "action_priority", 7)
		BehaviorFixture.populate(tx)
		tx.set_value("character", "vision_range", 12)
		tx.set_value("character", "vision_angle", 180)
		tx.set_value("character", "awareness_range", 2)
		tx.set_value("camera", "collision_mask", 4294967295)
		tx.set_value("camera", "destroy_event_trigger", "eventTrigger")
		tx.set_value("camera", "enemy_enter_event_trigger", "eventTrigger")
		tx.set_value("camera", "enemy_exit_event_trigger", "eventTrigger")
		tx.set_value("camera", "detection_action", [{"ticks": 3, "cells": {Vector2i(2, 1): true, Vector2i.ONE: true}}, {"ticks": 2147483647, "cells": {Vector2i(7, 5): true}}])
		tx.set_value("terrain", "cells", {Vector2i(7, 5): true, Vector2i(1, 1): true})
		SceneOps.set_terrain_kind(tx, "terrain_2", "ground_preset")
		tx.set_value("terrain_2", "opacity", 0.25)
		SceneOps.set_terrain_kind(tx, "terrain_2", "")
		tx.set_value("terrain_2", "cells", {Vector2i(1, 1): true})
		tx.set_value("image", "offset", Vector2(-2.5, 1.25))
		SceneOps.set_visible(tx, "semantic", false))
	scene.document = doc
	scene.uid = doc.uid
	scene.name = name
	return scene

func _snapshot(doc: SceneDocument) -> Dictionary:
	var nodes := {}
	for id in doc.ids(): nodes[id] = NodeCodec.encode(doc.node(id))
	return nodes

func _files(root_path: String) -> Dictionary:
	var result := {}
	for name in DirAccess.get_files_at(root_path): result[root_path.path_join(name)] = FileAccess.get_sha256(root_path.path_join(name))
	for name in DirAccess.get_directories_at(root_path): result.merge(_files(root_path.path_join(name)))
	return result

func _link(target: String, destination: String) -> void:
	var output: Array = []
	check(OS.execute("/bin/ln", PackedStringArray(["-s", target, destination]), output, true) == 0, "Create temporary symlink fixture")

func _paths() -> void:
	var root_path := temp_dir("storage_paths")
	for relative in ["", "/tmp/outside", "../outside", "a/../b", "./a", "a\\b", "a:b", "a//b", "/a", "a/", "a/./b", "a?b", "a\nb"]:
		check(ProjectPaths.resolve(root_path, relative).is_empty(), "Reject unsafe relative path: " + relative)
	check(ProjectPaths.resolve(root_path, "新目录/new-file.json") == root_path.path_join("新目录/new-file.json"), "Resolve legal nonexistent paths without creating directories")
	check(not DirAccess.dir_exists_absolute(root_path.path_join("新目录")), "Resolution performs no writes")
	check(ProjectPaths.resolve("relative-root", "file").is_empty(), "Resolution cannot return a relative path")
	_text(root_path.path_join("file"), "existing file")
	check(ProjectPaths.resolve(root_path, "file/child").is_empty(), "Intermediate file is rejected")
	if OS.get_name() in ["macOS", "Linux"]:
		var outside := temp_dir("storage_path_target")
		_text(outside.path_join("sentinel"), "external content")
		_link(outside, root_path.path_join("linked-dir"))
		_link(outside.path_join("sentinel"), root_path.path_join("linked-file"))
		_link(outside.path_join("missing"), root_path.path_join("dangling"))
		for relative in ["linked-dir", "linked-dir/sentinel", "linked-file", "dangling", "dangling/child"]:
			check(ProjectPaths.resolve(root_path, relative).is_empty(), "Reject symlink segments including dangling links: " + relative)
		check(FileAccess.get_file_as_string(outside.path_join("sentinel")) == "external content", "Path checks preserve external target")

func _bmp() -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(70)
	bytes[0] = 66
	bytes[1] = 77
	bytes.encode_u32(2, 70)
	bytes.encode_u32(10, 54)
	bytes.encode_u32(14, 40)
	bytes.encode_u32(18, 2)
	bytes.encode_u32(22, 2)
	bytes.encode_u16(26, 1)
	bytes.encode_u16(28, 24)
	bytes.encode_u32(34, 16)
	for row in 2:
		for column in 2: bytes[54 + row * 8 + column * 3 + 2] = 255
	return bytes

func _assets() -> void:
	var project := temp_dir("storage_asset_project")
	var source_dir := temp_dir("storage_asset_source")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.25, 0.5, 0.75, 1))
	var cases := {"png": image.save_png_to_buffer(), "jpg": image.save_jpg_to_buffer(), "webp": image.save_webp_to_buffer(), "bmp": _bmp()}
	for extension in cases:
		var source := source_dir.path_join(extension + "-content.wrong")
		_write(source, cases[extension])
		var result := ProjectStorage.import_asset(project, source)
		check(result.ok and result.diagnostics.is_empty(), "Import actual image format despite wrong suffix: " + extension)
		check(result.relative_path == "assets/" + FileAccess.get_sha256(source) + "." + extension, "Asset extension and name follow actual format and content hash")
		check(result.image.get_size() == (Vector2i(2, 2) if extension == "bmp" else Vector2i(32, 24)), "Decoded image is returned")
		check(FileAccess.get_file_as_bytes(source) == cases[extension] and FileAccess.get_file_as_bytes(project.path_join(result.relative_path)) == cases[extension], "Asset copy preserves source and destination bytes")
		var before := _files(project)
		var duplicate := source_dir.path_join("different-name-" + extension)
		_write(duplicate, cases[extension])
		var reused := ProjectStorage.import_asset(project, duplicate)
		check(reused.ok and reused.relative_path == result.relative_path and _files(project) == before, "Identical asset content is reused")
		_text(project.path_join(result.relative_path), "external changed asset")
		var conflict := ProjectStorage.import_asset(project, source)
		check(not conflict.ok and _has(conflict.diagnostics, "ASSET_CONFLICT") and FileAccess.get_file_as_string(project.path_join(result.relative_path)) == "external changed asset", "Asset conflict never overwrites existing content")
	check(_has(ProjectStorage.import_asset(project, source_dir.path_join("missing.png")).diagnostics, "READ_ASSET"), "Missing source reports structured error")
	_text(source_dir.path_join("invalid.png"), "not an image")
	check(_has(ProjectStorage.import_asset(project, source_dir.path_join("invalid.png")).diagnostics, "IMAGE_DECODE"), "Invalid source reports decoder error")
	if OS.get_name() in ["macOS", "Linux"]:
		var link_project := temp_dir("storage_asset_links")
		_link(source_dir, link_project.path_join("assets"))
		var source_before := _files(source_dir)
		var rejected := ProjectStorage.import_asset(link_project, source_dir.path_join("png-content.wrong"))
		check(not rejected.ok and _has(rejected.diagnostics, "UNSAFE_PATH") and _files(source_dir) == source_before, "Asset import cannot follow a project symlink to source directory")

func _manifest_reject(project: String, value: Dictionary, code := "PROJECT_SCHEMA") -> void:
	_text(project.path_join(ProjectStorage.MANIFEST), JSON.stringify(value, "\t", false, true) + "\n")
	var loaded := ProjectStorage.load_project(project)
	check(not loaded.manifest_ok and loaded.scenes.is_empty() and _has(loaded.diagnostics, code), "Invalid manifest rejected: " + code)
	for issue in loaded.diagnostics:
		check(issue.scene_uid.is_empty() and issue.file == project.path_join(ProjectStorage.MANIFEST) and issue.line >= 1 and not issue.message.is_empty(), "Manifest diagnostics stay project-scoped and locatable")
	check(loaded.fingerprint == ProjectStorage.fingerprint(project), "Broken manifest baseline matches public fingerprint")

func _schema(project: String, original: String) -> void:
	var valid: Dictionary = StrictJson.parse(original).value
	for field in ["format", "version", "revision", "current_scene", "scenes"]:
		var value := valid.duplicate(true)
		value.erase(field)
		_manifest_reject(project, value)
	var value := valid.duplicate(true)
	value["unknown"] = true
	_manifest_reject(project, value)
	for version in [6, 8, 7.0, "7", null]:
		value = valid.duplicate(true)
		value.version = version
		_manifest_reject(project, value, "PROJECT_VERSION")
	value = valid.duplicate(true)
	value.format = "other"
	_manifest_reject(project, value, "PROJECT_VERSION")
	for field in ["uid", "name", "nodes"]:
		value = valid.duplicate(true)
		value.scenes[0].erase(field)
		_manifest_reject(project, value)
	value = valid.duplicate(true)
	value.scenes[0]["unknown"] = true
	_manifest_reject(project, value)
	for uid in ["bad", valid.scenes[0].uid.to_upper(), "00000000-0000-1000-8000-000000000000", null]:
		value = valid.duplicate(true)
		value.scenes[0].uid = uid
		_manifest_reject(project, value)
	value = valid.duplicate(true)
	value.scenes.append(value.scenes[0].duplicate(true))
	_manifest_reject(project, value)
	for name in ["", "line\nbreak", 1, null]:
		value = valid.duplicate(true)
		value.scenes[0].name = name
		_manifest_reject(project, value)
	for relative in ["../outside", "/tmp/outside", "scenes/%s/version/other.simnode.json" % valid.scenes[0].uid, "scenes/%s/../grid.simnode.json" % valid.scenes[0].uid, "scenes/%s/version/nodes/grid.simnode.json" % valid.scenes[0].uid, "scenes/%s/version/grid.simnode.json" % valid.scenes[1].uid, null]:
		value = valid.duplicate(true)
		value.scenes[0].nodes.grid = relative
		_manifest_reject(project, value)
	for change in [func(data: Dictionary): data.revision = "", func(data: Dictionary): data.scenes = {}, func(data: Dictionary): data.scenes[0] = null, func(data: Dictionary): data.scenes[0].nodes = [], func(data: Dictionary): data.current_scene = "missing", func(data: Dictionary): data.current_scene = null]:
		value = valid.duplicate(true)
		change.call(value)
		_manifest_reject(project, value)
	for raw in ["{ broken", original.strip_edges().trim_suffix("}") + ",}", "{\"scenes\":[],\"scenes\":[]}"]:
		_text(project.path_join(ProjectStorage.MANIFEST), raw)
		var loaded := ProjectStorage.load_project(project)
		check(not loaded.manifest_ok and loaded.scenes.is_empty() and _has(loaded.diagnostics, "JSON_SYNTAX"), "Manifest uses strict JSON without console parser errors")
	_text(project.path_join(ProjectStorage.MANIFEST), original)

func _failures(source: String, original: ProjectSnapshot) -> void:
	var blocked := temp_dir("storage_staging_failure")
	check(ProjectStorage.import_asset(blocked, source).ok, "Import asset before testing failed node staging")
	var second_uid := original.scenes[1].uid
	_text(blocked.path_join("scenes").path_join(second_uid), "blocked scene directory")
	var baselines: Array = []
	var models: Array = []
	for scene in original.scenes:
		baselines.append({"files": scene.files.duplicate(), "texts": scene.texts.duplicate()})
		models.append(_snapshot(scene.document))
	var refused := ProjectStorage.save_project(blocked, original.scenes, original.current_scene, ProjectStorage.fingerprint(blocked))
	check(not refused.ok and _has(refused.diagnostics, "UNSAFE_PATH"), "Staging refuses an intermediate file")
	check(not FileAccess.file_exists(blocked.path_join(ProjectStorage.MANIFEST)), "Failed staging cannot create a committed manifest")
	check(not _files(blocked.path_join("scenes").path_join(original.scenes[0].uid)).is_empty(), "Earlier staged versions remain available after a later scene fails")
	check(FileAccess.get_file_as_string(blocked.path_join("scenes").path_join(second_uid)) == "blocked scene directory", "Failed staging preserves the blocking file")
	for index in original.scenes.size():
		check(original.scenes[index].files == baselines[index].files and original.scenes[index].texts == baselines[index].texts and _snapshot(original.scenes[index].document) == models[index], "Failure leaves every supplied document and disk baseline unchanged")
	var empty := temp_dir("storage_empty_save")
	var saved := ProjectStorage.save_project(empty, [], "", ProjectStorage.fingerprint(empty))
	var loaded := ProjectStorage.load_project(empty)
	check(saved.ok and loaded.manifest_ok and loaded.scenes.is_empty() and loaded.current_scene.is_empty() and saved.fingerprint == loaded.fingerprint, "Empty projects have valid v6 manifests")
	var stale := loaded.fingerprint
	_text(empty.path_join(ProjectStorage.MANIFEST), "{}")
	refused = ProjectStorage.save_project(empty, [], "", stale)
	check(not refused.ok and _has(refused.diagnostics, "EXTERNAL_CHANGE") and FileAccess.get_file_as_string(empty.path_join(ProjectStorage.MANIFEST)) == "{}", "A manifest created externally after opening a folder refuses first save")
	check(not ProjectStorage.load_project("relative-project").manifest_ok and _has(ProjectStorage.import_asset(empty.path_join("missing-root"), source).diagnostics, "PROJECT_FOLDER"), "Invalid project folders fail at the IO boundary")
	var directory_manifest := temp_dir("storage_directory_manifest")
	DirAccess.make_dir_absolute(directory_manifest.path_join(ProjectStorage.MANIFEST))
	loaded = ProjectStorage.load_project(directory_manifest)
	check(not loaded.manifest_ok and _has(loaded.diagnostics, "READ_MANIFEST"), "A directory cannot be read as the manifest")
	refused = ProjectStorage.save_project(directory_manifest, [], "", ProjectStorage.fingerprint(directory_manifest))
	check(not refused.ok and _has(refused.diagnostics, "COMMIT_MANIFEST"), "Manifest directory forces an actual atomic commit failure")
	var root_files := DirAccess.open(directory_manifest)
	root_files.include_hidden = true
	check(root_files.get_files().is_empty() and DirAccess.dir_exists_absolute(directory_manifest.path_join(ProjectStorage.MANIFEST)), "Failed commit removes its temporary manifest and preserves the target")
	if OS.get_name() in ["macOS", "Linux"]:
		var project := temp_dir("storage_node_links")
		check(ProjectStorage.import_asset(project, source).ok, "Import asset before symlink read tests")
		saved = ProjectStorage.save_project(project, original.scenes, original.current_scene, ProjectStorage.fingerprint(project))
		check(saved.ok, "Save isolated symlink fixture")
		var outside := temp_dir("storage_node_link_target")
		var sentinel := outside.path_join("sentinel")
		_text(sentinel, "external secret")
		var grid := project.path_join(saved.scenes[0].files.grid)
		DirAccess.remove_absolute(grid)
		_link(sentinel, grid)
		loaded = ProjectStorage.load_project(project)
		check(loaded.manifest_ok and loaded.scenes[0].document == null and loaded.scenes[0].texts.grid == "" and _has(loaded.scenes[0].diagnostics, "UNSAFE_PATH", "grid") and loaded.scenes[1].document != null, "Node symlink is never read and keeps only the affected scene broken")
		check(loaded.fingerprint == ProjectStorage.fingerprint(project) and loaded.fingerprint != saved.fingerprint, "Symlink replacement changes the tracked fingerprint without following it")
		var manifest_before := FileAccess.get_file_as_bytes(project.path_join(ProjectStorage.MANIFEST))
		refused = ProjectStorage.save_project(project, saved.scenes, original.current_scene, saved.fingerprint)
		check(not refused.ok and _has(refused.diagnostics, "EXTERNAL_CHANGE") and FileAccess.get_file_as_bytes(project.path_join(ProjectStorage.MANIFEST)) == manifest_before, "Node symlink conflict preserves committed manifest")
		var manifest_link := temp_dir("storage_manifest_link")
		_link(sentinel, manifest_link.path_join(ProjectStorage.MANIFEST))
		loaded = ProjectStorage.load_project(manifest_link)
		check(not loaded.manifest_ok and loaded.scenes.is_empty() and _has(loaded.diagnostics, "UNSAFE_PATH") and loaded.fingerprint == ProjectStorage.fingerprint(manifest_link), "Manifest symlink is refused without reading its target")
		check(FileAccess.get_file_as_string(sentinel) == "external secret", "All failed IO preserves the external target")

func _defaults(source: String, original: ProjectSnapshot) -> void:
	var project := temp_dir("storage_default_filling")
	check(ProjectStorage.import_asset(project, source).ok, "Import image for missing-property disk fixture")
	var saved := ProjectStorage.save_project(project, original.scenes, original.current_scene, ProjectStorage.fingerprint(project))
	check(saved.ok, "Save isolated defaults fixture")
	var scene := saved.scenes[0]
	var removed := {"map": ["visible", "interaction_rule", "capture_catcher", "fps_health", "fps_attack_quota", "fps_attack_damage"], "terrain": ["opacity"]}
	for id: String in removed:
		var value := NodeCodec.encode(scene.document.node(id))
		for field: String in removed[id]: value.properties.erase(field)
		_text(project.path_join(scene.files[id]), NodeCodec.write(value))
	var loaded := ProjectStorage.load_project(project)
	check(loaded.manifest_ok and loaded.diagnostics.is_empty() and loaded.scenes[0].document != null and loaded.scenes[0].diagnostics.is_empty() and loaded.scenes[0].warnings.size() == 7, "Missing disk properties produce a normal scene with warnings only")
	check(loaded.scenes[1].warnings.is_empty() and loaded.scenes[0].texts.map != NodeCodec.text(loaded.scenes[0].document.node("map")), "Disk originals stay exact and warnings belong only to the affected scene")
	for warning in loaded.scenes[0].warnings:
		check(warning.code == "PROPERTY_DEFAULTED" and warning.severity == &"warning" and warning.scene_uid == scene.uid and warning.file == project.path_join(scene.files[warning.node_id]) and warning.field in ["properties.visible", "properties.opacity", "properties.interaction_rule", "properties.capture_catcher", "properties.fps_health", "properties.fps_attack_quota", "properties.fps_attack_damage"], "Storage preserves precise default warning metadata")
	var normalized := ProjectStorage.save_project(project, loaded.scenes, loaded.current_scene, loaded.fingerprint)
	check(normalized.ok, "Save default-filled normal documents")
	var reopened := ProjectStorage.load_project(project)
	check(reopened.scenes[0].warnings.is_empty() and reopened.scenes[0].diagnostics.is_empty() and reopened.scenes[0].document != null, "Saved canonical disk files no longer need defaults")
	for id in reopened.scenes[0].texts:
		check(reopened.scenes[0].texts[id] == NodeCodec.text(reopened.scenes[0].document.node(id)), "Saved disk text equals canonical text after normalization: " + id)
	check(normalized.scenes[0].files.map != loaded.scenes[0].files.map and normalized.scenes[0].files.terrain != loaded.scenes[0].files.terrain and normalized.scenes[0].files.grid == loaded.scenes[0].files.grid, "Default filling creates new files only for normalized nodes")

func _init() -> void:
	var controls_project := SimulationFixture.project(self, [JsonControlFixture.document()])
	var controls := ProjectStorage.load_project(controls_project)
	var manifest := FileAccess.get_file_as_string(controls_project.path_join(ProjectStorage.MANIFEST))
	check(controls.manifest_ok and controls.scenes[0].document != null and StrictJson.parse(manifest).ok, "Project manifest and nodes with controls load without corruption")
	var saved_controls := ProjectStorage.save_project(controls_project, controls.scenes, controls.current_scene, controls.fingerprint)
	var reopened_controls := ProjectStorage.load_project(controls_project)
	var before_manifest: Dictionary = StrictJson.parse(manifest).value
	var after_manifest := StrictJson.parse(FileAccess.get_file_as_string(controls_project.path_join(ProjectStorage.MANIFEST)))
	before_manifest.erase("revision")
	after_manifest.value.erase("revision")
	check(saved_controls.ok and after_manifest.ok and StrictJson.stringify(after_manifest.value) == StrictJson.stringify(before_manifest) and reopened_controls.scenes[0].texts == controls.scenes[0].texts, "Second save preserves control text and node bytes; only the manifest revision changes")
	_paths()
	_assets()
	var project := temp_dir("storage_roundtrip")
	var source_dir := temp_dir("storage_roundtrip_source")
	var source := source_dir.path_join("source.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.4, 0.6, 1))
	image.save_png(source)
	var source_bytes := FileAccess.get_file_as_bytes(source)
	var empty := ProjectStorage.load_project(project)
	check(empty.manifest_ok and empty.scenes.is_empty() and empty.current_scene.is_empty() and empty.diagnostics.is_empty(), "Folder without manifest is an empty project")
	check(empty.fingerprint == ProjectStorage.fingerprint(project) and not empty.fingerprint.is_empty(), "Missing manifest has a stable nonempty fingerprint")
	var asset := ProjectStorage.import_asset(project, source)
	check(asset.ok, "Import roundtrip basemap")
	check(ProjectStorage.fingerprint(project) == empty.fingerprint, "Unreferenced assets do not affect empty project fingerprint")
	var first := _scene(asset, "第一场景")
	var second := _scene(asset, "第二场景")
	var scenes: Array[SceneSnapshot] = [first, second]
	var saved := ProjectStorage.save_project(project, scenes, second.uid, empty.fingerprint)
	check(saved.ok and saved.diagnostics.is_empty(), "Save multiple complete scenes")
	if not saved.ok:
		finish("Project storage")
		return
	check(first.files.is_empty() and first.texts.is_empty() and FileAccess.get_file_as_bytes(source) == source_bytes, "Saving leaves supplied baselines and external source untouched")
	var loaded := ProjectStorage.load_project(project)
	check(loaded.manifest_ok and loaded.diagnostics.is_empty() and loaded.scenes.size() == 2 and loaded.current_scene == second.uid, "Restore scene list and active scene")
	check(loaded.fingerprint == saved.fingerprint and loaded.fingerprint == ProjectStorage.fingerprint(project), "Returned save/load fingerprints agree")
	for index in scenes.size():
		var before := scenes[index].document
		var after := loaded.scenes[index].document
		check(before.uid == after.uid and before.ids() == after.ids() and _snapshot(before) == _snapshot(after), "All node types, native values, identity and order roundtrip")
		check(loaded.scenes[index].files == saved.scenes[index].files and loaded.scenes[index].texts == saved.scenes[index].texts, "Disk paths and every original text restored")
		for id in before.ids():
			check(saved.scenes[index].files[id].get_file() == id + ".simnode.json" and not saved.scenes[index].files[id].is_absolute_path(), "Stable node id is the portable filename")
	var manifest_path := project.path_join(ProjectStorage.MANIFEST)
	var original_files := _files(project.path_join("scenes"))
	_edit(loaded.scenes[0].document, func(tx: SceneTransaction): SceneOps.rename(tx, "terrain", "重命名地形"))
	var second_save := ProjectStorage.save_project(project, loaded.scenes, first.uid, loaded.fingerprint)
	check(second_save.ok and second_save.fingerprint != loaded.fingerprint, "Changed scene commits a new revision")
	for index in scenes.size():
		for id in loaded.scenes[index].files:
			var changed: bool = index == 0 and id == "terrain"
			check((second_save.scenes[index].files[id] != loaded.scenes[index].files[id]) == changed, "Only edited node receives a new file")
	var after_files := _files(project.path_join("scenes"))
	check(after_files.size() == original_files.size() + 1, "Second save writes exactly one node file")
	for path in original_files: check(after_files[path] == original_files[path], "Old node revisions remain byte-identical")
	var reopened := ProjectStorage.load_project(project)
	check(reopened.manifest_ok and reopened.diagnostics.is_empty() and reopened.current_scene == first.uid and _snapshot(reopened.scenes[0].document) == _snapshot(loaded.scenes[0].document), "Mixed-revision manifest loads correctly")
	var unchanged := ProjectStorage.save_project(project, reopened.scenes, first.uid, reopened.fingerprint)
	check(unchanged.ok and _files(project.path_join("scenes")) == after_files, "Unchanged save reuses all node files")
	var stable := ProjectStorage.load_project(project)
	var manifest_bytes := FileAccess.get_file_as_bytes(manifest_path)
	var terrain_path := project.path_join(stable.scenes[0].files.terrain)
	var terrain_text: String = stable.scenes[0].texts.terrain
	_text(terrain_path, terrain_text + "\n")
	check(ProjectStorage.fingerprint(project) != stable.fingerprint, "External node bytes change fingerprint even without semantic changes")
	var refused := ProjectStorage.save_project(project, stable.scenes, first.uid, stable.fingerprint)
	check(not refused.ok and _has(refused.diagnostics, "EXTERNAL_CHANGE") and FileAccess.get_file_as_bytes(manifest_path) == manifest_bytes, "External node change refuses save and preserves manifest bytes")
	_text(terrain_path, terrain_text)
	_write(manifest_path, manifest_bytes + "\n".to_utf8_buffer())
	check(ProjectStorage.fingerprint(project) != stable.fingerprint, "External manifest bytes change fingerprint")
	refused = ProjectStorage.save_project(project, stable.scenes, first.uid, stable.fingerprint)
	check(not refused.ok and _has(refused.diagnostics, "EXTERNAL_CHANGE") and FileAccess.get_file_as_bytes(manifest_path) == manifest_bytes + "\n".to_utf8_buffer(), "External manifest change refuses save without modifying external bytes")
	_write(manifest_path, manifest_bytes)
	var asset_path := project.path_join(asset.relative_path)
	_write(asset_path, "externally modified asset".to_utf8_buffer())
	check(ProjectStorage.fingerprint(project) == stable.fingerprint, "Fingerprint never includes asset file content")
	_write(asset_path, source_bytes)
	DirAccess.remove_absolute(terrain_path)
	check(ProjectStorage.fingerprint(project) != stable.fingerprint, "Deleted node changes fingerprint")
	var missing := ProjectStorage.load_project(project)
	check(missing.manifest_ok and missing.scenes[0].document == null and missing.scenes[0].texts.terrain == "" and _has(missing.scenes[0].diagnostics, "READ_NODE", "terrain") and missing.scenes[1].document != null, "Missing node preserves its scene as pure text and other scene stays valid")
	check(missing.diagnostics.is_empty() and missing.scenes[0].diagnostics.size() == 1, "Read failure stays in the scene without redundant JSON syntax or project diagnostics")
	_text(terrain_path, "{ broken node\n")
	var broken := ProjectStorage.load_project(project)
	check(broken.manifest_ok and broken.scenes[0].document == null and broken.scenes[1].document != null, "One corrupt scene does not hide healthy scenes")
	check(broken.diagnostics.is_empty() and not broken.scenes[0].diagnostics.is_empty(), "Corrupt node diagnostics belong only to its scene")
	for id in stable.scenes[0].texts:
		check(broken.scenes[0].texts[id] == ("{ broken node\n" if id == "terrain" else stable.scenes[0].texts[id]), "Broken scene retains every exact disk text")
	check(broken.fingerprint == ProjectStorage.fingerprint(project), "Broken node snapshot fingerprint remains exact")
	_text(terrain_path, terrain_text)
	DirAccess.remove_absolute(asset_path)
	var without_asset := ProjectStorage.load_project(project)
	check(without_asset.scenes[0].document != null and without_asset.diagnostics.is_empty(), "Storage does not load or validate basemap texture")
	refused = ProjectStorage.save_project(project, stable.scenes, first.uid, stable.fingerprint)
	check(not refused.ok and _has(refused.diagnostics, "ASSET_MISSING") and FileAccess.get_file_as_bytes(manifest_path) == manifest_bytes, "Missing asset refuses save without changing manifest")
	_write(asset_path, source_bytes)
	_schema(project, FileAccess.get_file_as_string(manifest_path))
	check(ProjectStorage.load_project(project).manifest_ok, "Restored manifest reads normally")
	_failures(source, stable)
	_defaults(source, stable)
	finish("Project storage")
