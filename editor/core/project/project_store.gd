## Portable, versioned scene documents. The manifest is the sole commit point.
## Immutable revisions keep a failed write from damaging the last saved project.
class_name ProjectStore
extends RefCounted

const FORMAT := "sim-project"
const VERSION := 1
const MANIFEST := "project.sim.json"

static func save_project(root: String, maps: Array[Dictionary], current_index: int = 0,
		expected_fingerprint: String = "") -> Dictionary:
	var result := _empty_result()
	var folder := ProjectFolders.open(root)
	if not folder.ok:
		return _fail(result, "PROJECT_FOLDER", folder.error, root)
	root = folder.path
	var before := fingerprint_project(root)
	if not expected_fingerprint.is_empty() and before != expected_fingerprint:
		return _fail(result, "EXTERNAL_CHANGE", "项目文件已被外部修改，请重新载入后再保存。", root.path_join(MANIFEST))
	var manifest_path := _managed_path(root, MANIFEST)
	if not manifest_path.ok:
		return _fail(result, "UNSAFE_PATH", manifest_path.error, root.path_join(MANIFEST))
	var revision := "%d-%d-%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id(), Time.get_ticks_usec()]
	var entries: Array[Dictionary] = []
	var asset_list: Array[String] = []
	var scene_uids: Array[String] = []
	var portable_maps: Array[Dictionary] = []
	# Validate everything before staging files; successful saves never skip a scene.
	for source in maps:
		var uid := SceneCodec.ensure_identity(source)
		if not _valid_uid(uid):
			result.diagnostics.append(_diagnostic("SCENE_ID", "场景标识不能作为安全的项目目录名。", "", uid, "map"))
		if uid in scene_uids:
			result.diagnostics.append(_diagnostic("DUPLICATE_SCENE", "项目中存在重复的场景标识。", "", uid, "map"))
		scene_uids.append(uid)
		result.diagnostics.append_array(SceneCodec.validate_map(source))
		portable_maps.append(source.duplicate(true))
	if not result.diagnostics.is_empty():
		return _finish_error(result)
	for index in portable_maps.size():
		var portable := portable_maps[index]
		var uid: String = portable.scene_uid
		var asset := _stage_image(root, str(portable.get("image_path", "")), uid, portable.get("image_size", Vector2.ZERO))
		if not asset.ok:
			result.diagnostics.append(asset.diagnostic)
			continue
		portable.image_path = asset.relative_path
		result.asset_paths[uid] = asset.absolute_path
		if asset.relative_path not in asset_list:
			asset_list.append(asset.relative_path)
		var paths := {}
		var raw := {}
		for key in SceneCodec.node_keys(portable):
			var relative_path := "scenes/%s/%s/nodes/%s" % [uid, revision, _node_filename(key)]
			var text := SceneCodec.node_text(portable, key)
			var written := _write_managed(root, relative_path, text.to_utf8_buffer())
			if not written.ok:
				result.diagnostics.append(_diagnostic("WRITE_NODE", written.error, root.path_join(relative_path), uid, key))
			paths[key] = relative_path
			raw[key] = text
		result.node_paths[uid] = paths
		result.raw_documents[uid] = raw
		entries.append({"scene_uid": uid, "name": str(portable.get("name", "")), "nodes": paths, "image_path": asset.relative_path})
	if not result.diagnostics.is_empty():
		return _finish_error(result)
	var selected := clampi(current_index, 0, maps.size() - 1) if not maps.is_empty() else -1
	var manifest := {"format": FORMAT, "version": VERSION, "revision": revision,
		"current_index": selected, "scenes": entries, "assets": asset_list}
	var temporary_relative := ".project.sim.%s.tmp" % revision
	var staged := _write_managed(root, temporary_relative, (JSON.stringify(manifest, "\t") + "\n").to_utf8_buffer())
	if not staged.ok:
		return _fail(result, "WRITE_MANIFEST", staged.error, root.path_join(temporary_relative))
	# Recheck after staging, because another editor may have changed a tracked file.
	if fingerprint_project(root) != before:
		DirAccess.remove_absolute(root.path_join(temporary_relative))
		return _fail(result, "EXTERNAL_CHANGE", "保存期间项目文件发生外部修改，请重新载入后再保存。", root.path_join(MANIFEST))
	manifest_path = _managed_path(root, MANIFEST)
	if not manifest_path.ok:
		DirAccess.remove_absolute(root.path_join(temporary_relative))
		return _fail(result, "UNSAFE_PATH", manifest_path.error, root.path_join(MANIFEST))
	var error := DirAccess.rename_absolute(root.path_join(temporary_relative), manifest_path.path)
	if error != OK:
		DirAccess.remove_absolute(root.path_join(temporary_relative))
		return _fail(result, "COMMIT_MANIFEST", "无法提交项目清单：%s。" % error_string(error), manifest_path.path)
	result.ok = true
	result.maps = maps
	result.current_index = selected
	result.manifest_current_index = selected
	result.current_scene_uid = str(maps[selected].scene_uid) if selected >= 0 else ""
	result.revision = revision
	result.scene_entries = entries
	result.fingerprint = fingerprint_project(root)
	return result

static func load_project(root: String) -> Dictionary:
	var result := _empty_result()
	var folder := ProjectFolders.open(root)
	if not folder.ok:
		return _fail(result, "PROJECT_FOLDER", folder.error, root)
	root = folder.path
	result.fingerprint = fingerprint_project(root)
	var manifest_path := _managed_path(root, MANIFEST)
	if not manifest_path.ok:
		return _fail(result, "UNSAFE_PATH", manifest_path.error, root.path_join(MANIFEST))
	if not FileAccess.file_exists(manifest_path.path):
		if DirAccess.dir_exists_absolute(manifest_path.path):
			return _fail(result, "READ_MANIFEST", "项目清单路径是文件夹。", manifest_path.path)
		result.ok = true
		return result
	var loaded := _read_file(manifest_path.path)
	if not loaded.ok:
		return _fail(result, "READ_MANIFEST", loaded.error, manifest_path.path)
	result.manifest_text = loaded.text
	var parsed := _parse_json(loaded.text, manifest_path.path)
	if not parsed.ok:
		result.diagnostics.append(parsed.diagnostic)
		return _finish_error(result)
	var manifest: Dictionary = parsed.document
	if manifest.get("format") != FORMAT or manifest.get("version") != VERSION:
		return _fail(result, "PROJECT_VERSION", "不支持此项目文件格式或版本。", manifest_path.path)
	if not manifest.get("scenes") is Array:
		return _fail(result, "PROJECT_SCHEMA", "项目清单的 scenes 必须为数组。", manifest_path.path)
	if not manifest.get("current_index", -1) is float and not manifest.get("current_index", -1) is int:
		return _fail(result, "PROJECT_SCHEMA", "项目清单的 current_index 必须为整数。", manifest_path.path)
	var active_index := int(manifest.get("current_index", -1))
	if float(manifest.get("current_index", -1)) != active_index or active_index < -1 or active_index >= manifest.scenes.size():
		return _fail(result, "PROJECT_SCHEMA", "项目清单的 current_index 超出场景范围。", manifest_path.path)
	result.revision = str(manifest.get("revision", ""))
	result.manifest_current_index = active_index
	result.scene_entries = manifest.scenes.duplicate(true)
	var seen: Array[String] = []
	var selected_uid := ""
	for index in manifest.scenes.size():
		var entry = manifest.scenes[index]
		if not entry is Dictionary:
			result.diagnostics.append(_diagnostic("PROJECT_SCHEMA", "场景条目必须为对象。", manifest_path.path))
			continue
		var uid := str(entry.get("scene_uid", ""))
		if index == active_index:
			selected_uid = uid
		if not _valid_uid(uid) or uid in seen:
			result.diagnostics.append(_diagnostic("SCENE_ID", "场景标识无效或重复。", manifest_path.path, uid, "map"))
			continue
		seen.append(uid)
		if not entry.get("nodes") is Dictionary:
			result.diagnostics.append(_diagnostic("PROJECT_SCHEMA", "场景的 nodes 必须为节点路径对象。", manifest_path.path, uid, "map"))
			continue
		var paths: Dictionary = entry.nodes.duplicate(true)
		var raw := {}
		var documents: Array[Dictionary] = []
		var scene_has_errors := false
		result.node_paths[uid] = paths
		result.raw_documents[uid] = raw
		for node_key in paths:
			var key := str(node_key)
			raw[key] = ""
			if not paths[node_key] is String:
				result.diagnostics.append(_diagnostic("UNSAFE_PATH", "节点路径必须为项目相对路径。", manifest_path.path, uid, key))
				scene_has_errors = true
				continue
			var relative_path: String = paths[node_key]
			var safe := _managed_path(root, relative_path)
			if not safe.ok or not relative_path.begins_with("scenes/%s/" % uid) or not relative_path.ends_with(".simnode.json"):
				result.diagnostics.append(_diagnostic("UNSAFE_PATH", safe.get("error", "节点文件必须位于所属场景目录中。"), root.path_join(relative_path), uid, key))
				scene_has_errors = true
				continue
			var node_file := _read_file(safe.path)
			if not node_file.ok:
				result.diagnostics.append(_diagnostic("READ_NODE", node_file.error, safe.path, uid, key))
				scene_has_errors = true
				continue
			raw[key] = node_file.text
			var node_json := _parse_json(node_file.text, safe.path, uid, key)
			if not node_json.ok:
				result.diagnostics.append(node_json.diagnostic)
				scene_has_errors = true
				continue
			var document: Dictionary = node_json.document
			if document.get("id") != key:
				result.diagnostics.append(_diagnostic("NODE_ID", "节点文件的 id 与项目清单中的节点不一致。", safe.path, uid, key))
				scene_has_errors = true
			if key == "image" and document.get("properties") is Dictionary and document.properties.get("image_path") is String:
				var image_relative: String = document.properties.image_path
				var image_safe := _managed_path(root, image_relative)
				if not image_safe.ok or not image_relative.begins_with("assets/"):
					result.diagnostics.append(_diagnostic("UNSAFE_IMAGE_PATH", image_safe.get("error", "保存的底图必须位于项目 assets 目录。"), safe.path, uid, "image"))
					scene_has_errors = true
			document["_file"] = safe.path
			document["_text"] = node_file.text
			documents.append(document)
		var decoded := SceneCodec.decode_scene(documents, uid, root)
		result.diagnostics.append_array(decoded.diagnostics)
		if decoded.ok and not scene_has_errors:
			var texture := _restore_image(root, decoded.map, uid, str(paths.get("image", "")))
			if not texture.ok:
				result.diagnostics.append(texture.diagnostic)
				scene_has_errors = true
		if decoded.ok and not scene_has_errors:
			result.maps.append(decoded.map)
			result.asset_paths[uid] = str(decoded.map.get("image_path", ""))
		else:
			result.recoverable_scenes.append({"scene_uid": uid, "node_paths": paths, "raw_documents": raw})
	for index in result.maps.size():
		if result.maps[index].scene_uid == selected_uid:
			result.current_index = index
	result.current_scene_uid = selected_uid
	if result.current_index < 0 and not result.maps.is_empty():
		result.current_index = 0
	result.ok = result.diagnostics.is_empty()
	return result if result.ok else _finish_error(result)

## Fingerprints include referenced content, not mtimes; edits and deletion conflict.
## The missing-manifest sentinel also detects another process's first save.
static func fingerprint_project(root: String) -> String:
	var rows: Array[String] = []
	var manifest_path := _managed_path(root, MANIFEST)
	if not manifest_path.ok:
		return ("unsafe-manifest:" + manifest_path.error).sha256_text()
	if not FileAccess.file_exists(manifest_path.path):
		return "sim-project:manifest-missing".sha256_text()
	var loaded := _read_file(manifest_path.path)
	if not loaded.ok:
		return ("unreadable-manifest:" + loaded.error).sha256_text()
	rows.append(MANIFEST + ":" + _hash_bytes(loaded.bytes))
	var manifest_json := JSON.new()
	var parsed: Variant = manifest_json.data if manifest_json.parse(loaded.text) == OK else null
	var tracked := {}
	if parsed is Dictionary:
		for entry in parsed.get("scenes", []) if parsed.get("scenes", []) is Array else []:
			if entry is Dictionary and entry.get("nodes") is Dictionary:
				for relative in entry.nodes.values():
					if relative is String:
						tracked[relative] = true
			if entry is Dictionary and entry.get("image_path") is String:
				tracked[entry.image_path] = true
		for relative in parsed.get("assets", []) if parsed.get("assets", []) is Array else []:
			if relative is String:
				tracked[relative] = true
	var paths := tracked.keys()
	# A hand-edited image document may select another project asset that is not
	# listed in the manifest yet. Its bytes must still participate in conflicts.
	for relative in paths:
		if not str(relative).ends_with(".simnode.json"):
			continue
		var safe := _managed_path(root, relative)
		if not safe.ok:
			continue
		var content := _read_file(safe.path)
		if not content.ok:
			continue
		var node_json := JSON.new()
		if node_json.parse(content.text) != OK or not node_json.data is Dictionary:
			continue
		var doc: Dictionary = node_json.data
		if doc.get("id") == "image" and doc.get("properties") is Dictionary and doc.properties.get("image_path") is String:
			tracked[doc.properties.image_path] = true
	paths = tracked.keys()
	paths.sort()
	for relative in paths:
		var safe := _managed_path(root, relative)
		if not safe.ok:
			rows.append(relative + ":unsafe")
			continue
		var content := _read_file(safe.path, false)
		rows.append(relative + ":" + (_hash_bytes(content.bytes) if content.ok else "missing:" + content.error))
	return "\n".join(rows).sha256_text()

static func _empty_result() -> Dictionary:
	return {"ok": false, "maps": [] as Array[Dictionary], "current_index": -1,
		"manifest_current_index": -1, "current_scene_uid": "",
		"node_paths": {}, "raw_documents": {}, "asset_paths": {}, "scene_entries": [],
		"recoverable_scenes": [], "diagnostics": [] as Array[Dictionary], "fingerprint": "", "revision": ""}

static func _diagnostic(code: String, message: String, path: String = "", uid: String = "", key: String = "", line: int = 1) -> Dictionary:
	return {"severity": "error", "code": code, "message": message, "scene_uid": uid,
		"node_key": key, "node_id": key, "path": path, "file": path, "line": line, "field": ""}

static func _fail(result: Dictionary, code: String, message: String, path: String) -> Dictionary:
	result.diagnostics.append(_diagnostic(code, message, path))
	return _finish_error(result)

static func _finish_error(result: Dictionary) -> Dictionary:
	result.ok = false
	result.error = str(result.diagnostics[0].get("message", "无法读取或保存项目。")) if not result.diagnostics.is_empty() else "无法读取或保存项目。"
	return result

static func _valid_uid(uid: String) -> bool:
	if uid.is_empty() or uid.length() > 120 or uid in [".", ".."]:
		return false
	for index in uid.length():
		var character := uid.substr(index, 1)
		if not character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_":
			return false
	return true

static func _node_filename(key: String) -> String:
	if key in MapLayers.PARENTS:
		return key + ".simnode.json"
	var readable := key.replace(":", "-").validate_filename().substr(0, 48)
	return readable + "-" + key.sha256_text().substr(0, 12) + ".simnode.json"

## Only relative, non-link paths beneath the explicitly selected project root.
static func _managed_path(root: String, relative: String) -> Dictionary:
	if relative.is_empty() or relative.is_absolute_path() or relative.contains("\\") or relative.contains(":"):
		return {"ok": false, "error": "项目文件必须使用安全的相对路径。"}
	var parent := root
	var segments := relative.split("/", true)
	for index in segments.size():
		var segment: String = segments[index]
		if segment.is_empty() or segment in [".", ".."] or not segment.is_valid_filename():
			return {"ok": false, "error": "项目文件路径不能包含空目录、. 或 ..。"}
		var directory := DirAccess.open(parent)
		if directory != null and directory.is_link(segment):
			return {"ok": false, "error": "项目管理的文件不能经过符号链接。"}
		parent = parent.path_join(segment)
		if index < segments.size() - 1 and FileAccess.file_exists(parent):
			return {"ok": false, "error": "项目文件的父目录被同名文件占用。"}
	return {"ok": true, "path": parent}

static func _read_file(path: String, as_text: bool = true) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "无法读取文件：%s（%s）。" % [path.get_file(), error_string(FileAccess.get_open_error())]}
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	var error := file.get_error()
	file.close()
	if bytes.size() != length or error not in [OK, ERR_FILE_EOF]:
		return {"ok": false, "error": "文件读取不完整：%s。" % path.get_file()}
	return {"ok": true, "bytes": bytes, "text": bytes.get_string_from_utf8() if as_text else ""}

static func _write_managed(root: String, relative: String, bytes: PackedByteArray) -> Dictionary:
	var safe := _managed_path(root, relative)
	if not safe.ok:
		return safe
	var error := DirAccess.make_dir_recursive_absolute(safe.path.get_base_dir())
	if error != OK:
		return {"ok": false, "error": "无法创建项目目录：%s。" % error_string(error)}
	# Directory creation may expose preexisting symlinks; check once more before IO.
	safe = _managed_path(root, relative)
	if not safe.ok:
		return safe
	var file := FileAccess.open(safe.path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "无法写入文件：%s（%s）。" % [relative, error_string(FileAccess.get_open_error())]}
	file.store_buffer(bytes)
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		return {"ok": false, "error": "文件写入失败：%s（%s）。" % [relative, error_string(error)]}
	var verify := _read_file(safe.path, false)
	if not verify.ok or verify.bytes != bytes:
		return {"ok": false, "error": "文件写入校验失败：%s。" % relative}
	return {"ok": true, "path": safe.path}

static func _parse_json(text: String, path: String, uid: String = "", key: String = "") -> Dictionary:
	var syntax := SceneCodec.json_syntax_error(text)
	if not syntax.is_empty():
		return {"ok": false, "diagnostic": _diagnostic("JSON_SYNTAX", syntax.message, path, uid, key, syntax.line)}
	var json := JSON.new()
	var error := json.parse(text)
	if error != OK:
		return {"ok": false, "diagnostic": _diagnostic("JSON_SYNTAX", json.get_error_message(), path, uid, key, json.get_error_line() + 1)}
	if not json.data is Dictionary:
		return {"ok": false, "diagnostic": _diagnostic("JSON_SCHEMA", "文件根结构必须为 JSON 对象。", path, uid, key)}
	return {"ok": true, "document": json.data}

static func _stage_image(root: String, image_path: String, uid: String, expected_size: Vector2) -> Dictionary:
	var source_path := image_path
	if not source_path.is_absolute_path():
		var source := _managed_path(root, source_path)
		if not source.ok:
			return {"ok": false, "diagnostic": _diagnostic("UNSAFE_IMAGE_PATH", source.error, image_path, uid, "image")}
		source_path = source.path
	elif source_path.begins_with(root + "/"):
		var source := _managed_path(root, source_path.trim_prefix(root + "/"))
		if not source.ok:
			return {"ok": false, "diagnostic": _diagnostic("UNSAFE_IMAGE_PATH", source.error, image_path, uid, "image")}
	var content := _read_file(source_path, false)
	if not content.ok:
		return {"ok": false, "diagnostic": _diagnostic("READ_IMAGE", content.error, source_path, uid, "image")}
	var decoded := BasemapLoader.load_image(source_path)
	if not decoded.ok:
		return {"ok": false, "diagnostic": _diagnostic("IMAGE_DECODE", decoded.error, source_path, uid, "image")}
	if Vector2(decoded.image.get_size()) != expected_size:
		return {"ok": false, "diagnostic": _diagnostic("IMAGE_SIZE", "底图实际尺寸与节点中的 image_size 不一致。", source_path, uid, "image")}
	var extension := str(decoded.source_format)
	if extension.is_empty():
		extension = "image"
	if extension == "jpeg":
		extension = "jpg"
	var relative := "assets/%s.%s" % [_hash_bytes(content.bytes), extension]
	var safe := _managed_path(root, relative)
	if not safe.ok:
		return {"ok": false, "diagnostic": _diagnostic("UNSAFE_IMAGE_PATH", safe.error, root.path_join(relative), uid, "image")}
	if FileAccess.file_exists(safe.path):
		var existing := _read_file(safe.path, false)
		if not existing.ok or existing.bytes != content.bytes:
			return {"ok": false, "diagnostic": _diagnostic("ASSET_CONFLICT", "同名项目底图内容不一致，已保留原文件。", safe.path, uid, "image")}
	else:
		var written := _write_managed(root, relative, content.bytes)
		if not written.ok:
			return {"ok": false, "diagnostic": _diagnostic("WRITE_IMAGE", written.error, safe.path, uid, "image")}
	return {"ok": true, "relative_path": relative, "absolute_path": safe.path}

static func _restore_image(root: String, m: Dictionary, uid: String, relative_document: String) -> Dictionary:
	var image_path := str(m.get("image_path", ""))
	if not image_path.begins_with(root + "/"):
		return {"ok": false, "diagnostic": _diagnostic("UNSAFE_IMAGE_PATH", "底图文件必须位于项目目录。", root.path_join(relative_document), uid, "image")}
	var safe := _managed_path(root, image_path.trim_prefix(root + "/"))
	if not safe.ok:
		return {"ok": false, "diagnostic": _diagnostic("UNSAFE_IMAGE_PATH", safe.error, root.path_join(relative_document), uid, "image")}
	var decoded := BasemapLoader.load_image(safe.path)
	if not decoded.ok:
		return {"ok": false, "diagnostic": _diagnostic("IMAGE_DECODE", decoded.error, root.path_join(relative_document), uid, "image")}
	if Vector2(decoded.image.get_size()) != m.get("image_size", Vector2.ZERO):
		return {"ok": false, "diagnostic": _diagnostic("IMAGE_SIZE", "底图实际尺寸与节点中的 image_size 不一致。", root.path_join(relative_document), uid, "image")}
	m.image_texture = ImageTexture.create_from_image(decoded.image)
	return {"ok": true}

static func _hash_bytes(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()
