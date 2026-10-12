## Editable source buffers and saved baselines. Invalid source never replaces live data.
## UI/controllers supply maps; this service contains no UI nodes or file writes.
class_name SceneDocumentSession
extends RefCounted

var project_root := ""
var fingerprint := ""
var node_paths := {}
var disk_sources := {}
var drafts := {}
var source_diagnostics := {}
var io_diagnostics: Array[Dictionary] = []
var load_diagnostics := {}
var _saved_maps: Array[Dictionary] = []
var _saved_sources := {}
var _saved_order: Array[String] = []

func reset(root := "") -> void:
	project_root = root
	fingerprint = ""
	node_paths.clear()
	disk_sources.clear()
	drafts.clear()
	source_diagnostics.clear()
	io_diagnostics.clear()
	load_diagnostics.clear()
	_saved_maps.clear()
	_saved_sources.clear()
	_saved_order.clear()

func canonical(m: Dictionary, key: String) -> String:
	var document := SceneCodec.encode_node(m, normalize_key(key))
	if normalize_key(key) == "image" and not document.is_empty():
		var path := str(document.properties.image_path)
		if not project_root.is_empty() and path.begins_with(project_root + "/"):
			document.properties.image_path = path.trim_prefix(project_root + "/")
	return JSON.stringify(document, "\t", false, true) + "\n"

static func normalize_key(key: String) -> String:
	return "map" if key.is_empty() else key

func token(m: Dictionary, key: String) -> String:
	SceneCodec.ensure_identity(m)
	return str(m.scene_uid) + "|" + normalize_key(key)

func path_for(m: Dictionary, key: String) -> String:
	key = normalize_key(key)
	var relative := str(node_paths.get(m.get("scene_uid", ""), {}).get(key, ""))
	if not relative.is_empty():
		return relative if relative.is_absolute_path() else project_root.path_join(relative)
	return "未保存 · %s/%s.simnode.json" % [str(m.get("name", "scene")), key.replace(":", "_")]

func source_for(m: Dictionary, key: String) -> String:
	return str(drafts.get(token(m, key), {}).get("text", canonical(m, key)))

func set_source(m: Dictionary, key: String, source: String) -> void:
	var id := token(m, key)
	var current := canonical(m, key)
	if source == current:
		drafts.erase(id)
		source_diagnostics.erase(id)
		return
	if not drafts.has(id):
		drafts[id] = {"base": current, "node_id": normalize_key(key), "scene_uid": str(m.scene_uid)}
	drafts[id].text = source

func discard_source(m: Dictionary, key: String) -> void:
	var id := token(m, key)
	drafts.erase(id)
	source_diagnostics.erase(id)

func validate_source(m: Dictionary, key: String) -> Dictionary:
	var id := token(m, key)
	var result := SceneCodec.compile_node(source_for(m, key), m, normalize_key(key), path_for(m, key))
	var diagnostics: Array[Dictionary] = []
	for entry in result.get("diagnostics", []):
		var issue: Dictionary = entry.duplicate()
		issue.scene_uid = str(m.scene_uid)
		if str(issue.get("file", "")).is_empty(): issue.file = path_for(m, str(issue.get("node_id", key)))
		diagnostics.append(issue)
	if drafts.has(id) and str(drafts[id].base) != canonical(m, key):
		diagnostics.append({"severity": "error", "code": "SOURCE_CONFLICT", "message": "Inspector 已修改此节点。请先放弃文本草稿，再基于最新属性编辑。", "node_id": normalize_key(key), "file": path_for(m, key), "line": 1, "scene_uid": str(m.scene_uid)})
	source_diagnostics[id] = diagnostics
	result.diagnostics = diagnostics
	result.ok = diagnostics.is_empty()
	return result

func node_diagnostics(m: Dictionary, key: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for issue in all_diagnostics():
		if str(issue.get("scene_uid", "")) == str(m.get("scene_uid", "")) and normalize_key(str(issue.get("node_id", ""))) == normalize_key(key):
			result.append(issue)
	return result

func all_diagnostics() -> Array[Dictionary]:
	var result: Array[Dictionary] = io_diagnostics.duplicate(true)
	for entries in load_diagnostics.values():
		for entry in entries: result.append(entry)
	for entries in source_diagnostics.values():
		for entry in entries:
			result.append(entry)
	return result

func mark_saved(maps: Array[Dictionary], paths: Dictionary = {}, disk_fingerprint := "", raw_documents: Dictionary = {}) -> void:
	_saved_maps = maps.duplicate(true)
	node_paths = paths.duplicate(true)
	disk_sources = raw_documents.duplicate(true)
	fingerprint = disk_fingerprint
	_saved_sources.clear()
	_saved_order.clear()
	for m in maps:
		SceneCodec.ensure_identity(m)
		_saved_order.append(str(m.scene_uid))
		for key in SceneCodec.node_keys(m):
			_saved_sources[token(m, key)] = canonical(m, key)
	drafts.clear()
	source_diagnostics.clear()
	io_diagnostics.clear()
	load_diagnostics.clear()

func restored_maps() -> Array[Dictionary]:
	return _saved_maps.duplicate(true)

func map_dirty(m: Dictionary) -> bool:
	var uid := str(m.get("scene_uid", ""))
	if uid not in _saved_order:
		return true
	var count := 0
	for id in _saved_sources:
		if str(id).begins_with(uid + "|"):
			count += 1
	var keys := SceneCodec.node_keys(m)
	if count != keys.size():
		return true
	for key in keys:
		var id := token(m, key)
		if drafts.has(id) or canonical(m, key) != str(_saved_sources.get(id, "")):
			return true
	return false

func project_dirty(maps: Array[Dictionary]) -> bool:
	if maps.size() != _saved_order.size():
		return true
	for index in maps.size():
		if str(maps[index].get("scene_uid", "")) != _saved_order[index] or map_dirty(maps[index]):
			return true
	return not drafts.is_empty()

func reconcile(maps: Array[Dictionary]) -> void:
	var live := {}
	for m in maps:
		SceneCodec.ensure_identity(m)
		for key in SceneCodec.node_keys(m):
			live[token(m, key)] = true
	for id in drafts.keys():
		if not live.has(id):
			drafts.erase(id)
			source_diagnostics.erase(id)
	for id in source_diagnostics.keys():
		if not live.has(id): source_diagnostics.erase(id)
	for id in load_diagnostics.keys():
		if not live.has(id): load_diagnostics.erase(id)
	for m in maps:
		for key in SceneCodec.node_keys(m):
			if drafts.has(token(m, key)):
				validate_scene(m)
				break


func validate_scene(m: Dictionary) -> Dictionary:
	var sources := {}
	var paths := {}
	var conflicts: Array[Dictionary] = []
	for key in SceneCodec.node_keys(m):
		var id := token(m, key)
		paths[key] = path_for(m, key)
		source_diagnostics.erase(id)
		if not drafts.has(id): continue
		sources[key] = drafts[id].text
		if str(drafts[id].base) != canonical(m, key):
			conflicts.append({"severity": "error", "code": "SOURCE_CONFLICT", "message": "Inspector 已修改此节点。请先放弃文本草稿，再基于最新属性编辑。", "node_id": key, "file": paths[key], "line": 1, "scene_uid": str(m.scene_uid)})
	var result := SceneCodec.compile_scene(sources, m, paths, project_root)
	result.diagnostics.append_array(conflicts)
	result.ok = result.ok and conflicts.is_empty()
	for issue in result.diagnostics:
		var id := token(m, str(issue.get("node_id", "map")))
		if not source_diagnostics.has(id): source_diagnostics[id] = [] as Array[Dictionary]
		source_diagnostics[id].append(issue)
	return result
