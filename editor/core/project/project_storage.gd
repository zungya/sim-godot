## Node revisions are immutable; replacing the manifest is the only commit point.
class_name ProjectStorage extends RefCounted

const FORMAT := "sim-project"
const VERSION := 10
const MANIFEST := "project.sim.json"
const EMPTY_FINGERPRINT := "sim-project:v10:manifest-missing"
static var _uid_pattern := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")

class FileRead extends RefCounted:
	var ok := false
	var bytes := PackedByteArray()
	var message := ""

class ManifestRead extends RefCounted:
	var value: Dictionary = {}
	var diagnostics: Array[Diagnostic] = []
	var lines: Dictionary = {}

## Opening UI rejects unsupported formats before loading any node files.
static func version_diagnostic(root: String) -> Diagnostic:
	var path := ProjectPaths.resolve(root, MANIFEST)
	if path.is_empty() or not FileAccess.file_exists(path): return null
	var content := _read(path)
	if not content.ok: return null
	var manifest := _manifest(content.bytes.get_string_from_utf8(), path)
	for issue in manifest.diagnostics:
		if issue.code == "PROJECT_VERSION": return issue
	return null

static func load_project(root: String) -> ProjectSnapshot:
	var result := ProjectSnapshot.new()
	root = _folder(root, result.diagnostics)
	if root.is_empty(): return result
	var path := ProjectPaths.resolve(root, MANIFEST)
	if path.is_empty():
		result.diagnostics.append(_diagnostic("UNSAFE_PATH", "Project manifest must not use an unsafe path.", root.path_join(MANIFEST)))
		result.fingerprint = "unsafe-manifest".sha256_text()
		return result
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
		result.manifest_ok = true
		result.fingerprint = EMPTY_FINGERPRINT.sha256_text()
		return result
	var content := _read(path)
	if not content.ok:
		result.diagnostics.append(_diagnostic("READ_MANIFEST", content.message, path))
		result.fingerprint = "unreadable-manifest".sha256_text()
		return result
	var parsed := _manifest(content.bytes.get_string_from_utf8(), path)
	result.diagnostics = parsed.diagnostics
	if not result.diagnostics.is_empty():
		result.fingerprint = _digest(content.bytes, {})
		return result
	var hashes := {}
	for index in parsed.value.scenes.size():
		var entry: Dictionary = parsed.value.scenes[index]
		var scene := SceneSnapshot.new()
		scene.uid = entry.uid
		scene.name = entry.name
		scene.files = entry.nodes.duplicate()
		if entry.has("analysis"):
			var analysis := AnalysisSettings.decode(entry.analysis)
			scene.analysis = analysis.value
			scene.analysis_diagnostics = _analysis_issues(analysis.diagnostics, index, scene.uid, path, parsed.lines, true)
		var absolute_files := {}
		for id in scene.files:
			var relative: String = scene.files[id]
			var node_path := ProjectPaths.resolve(root, relative)
			scene.texts[id] = ""
			absolute_files[id] = node_path if not node_path.is_empty() else root.path_join(relative)
			if node_path.is_empty():
				hashes[relative] = "unsafe"
				scene.diagnostics.append(_diagnostic("UNSAFE_PATH", "Node files must not use unsafe paths.", absolute_files[id], scene.uid, id))
				continue
			var node_content := _read(node_path)
			hashes[relative] = _hash(node_content.bytes) if node_content.ok else "missing"
			if not node_content.ok:
				scene.diagnostics.append(_diagnostic("READ_NODE", node_content.message, node_path, scene.uid, id))
			else: scene.texts[id] = node_content.bytes.get_string_from_utf8()
		if scene.diagnostics.is_empty():
			var decoded := NodeCodec.decode_scene(scene.uid, scene.texts, absolute_files)
			scene.diagnostics = decoded.diagnostics
			scene.warnings = decoded.warnings
			scene.document = decoded.document
		result.scenes.append(scene)
	result.manifest_ok = true
	result.current_scene = parsed.value.current_scene
	# Hash the exact bytes just read, so subsequent external changes cannot become our baseline.
	result.fingerprint = _digest(content.bytes, hashes)
	return result

static func save_project(root: String, scenes: Array[SceneSnapshot], current_scene: String,
		expected_fingerprint: String) -> ProjectSaveResult:
	var result := ProjectSaveResult.new()
	root = _folder(root, result.diagnostics)
	if root.is_empty(): return result
	var manifest_path := ProjectPaths.resolve(root, MANIFEST)
	if manifest_path.is_empty():
		result.diagnostics.append(_diagnostic("UNSAFE_PATH", "Project manifest must not use an unsafe path.", root.path_join(MANIFEST)))
		return result
	if fingerprint(root) != expected_fingerprint:
		result.diagnostics.append(_diagnostic("EXTERNAL_CHANGE", "Project files changed externally; reload before saving.", manifest_path))
		return result
	var analyses: Array[Dictionary] = []
	for index in scenes.size():
		var analysis := AnalysisSettings.decode(scenes[index].analysis)
		if not analysis.ok:
			result.diagnostics = _analysis_issues(analysis.diagnostics, index, scenes[index].uid, manifest_path, {}, false)
			return result
		analyses.append(analysis.value)
	var revision := "%d-%d-%d" % [Time.get_unix_time_from_system(), OS.get_process_id(), Time.get_ticks_usec()]
	var entries: Array = []
	for index in scenes.size():
		var source := scenes[index]
		var scene := SceneSnapshot.new()
		scene.uid = source.uid
		scene.document = source.document
		scene.name = source.document.display_name()
		scene.analysis = analyses[index]
		var asset: String = source.document.node("image").props.path
		var asset_path := ProjectPaths.resolve(root, asset)
		if asset_path.is_empty() or not FileAccess.file_exists(asset_path):
			result.diagnostics.append(_diagnostic("ASSET_MISSING", "Basemap asset is missing or its path is unsafe.", root.path_join(asset), scene.uid, "image", "properties.path"))
			return result
		for id in source.document.ids():
			var text := NodeCodec.text(source.document.node(id))
			var relative := "scenes/%s/%s/%s.simnode.json" % [scene.uid, revision, id]
			var path := ""
			if source.texts.has(id) and source.texts[id] == text and source.files.has(id):
				path = ProjectPaths.resolve(root, source.files[id])
				if path.is_empty():
					result.diagnostics.append(_diagnostic("UNSAFE_PATH", "Existing node files must not use unsafe paths.", root.path_join(source.files[id]), scene.uid, id))
					return result
				if FileAccess.file_exists(path): relative = source.files[id]
				else: path = ""
			if path.is_empty():
				path = ProjectPaths.resolve(root, relative)
				if path.is_empty():
					result.diagnostics.append(_diagnostic("UNSAFE_PATH", "Node files must not be written to unsafe paths.", root.path_join(relative), scene.uid, id))
					return result
				var message := _write(path, text.to_utf8_buffer())
				if not message.is_empty():
					result.diagnostics.append(_diagnostic("WRITE_NODE", message, path, scene.uid, id))
					return result
			scene.files[id] = relative
			scene.texts[id] = text
		result.scenes.append(scene)
		entries.append({"uid": scene.uid, "name": scene.name, "nodes": scene.files, "analysis": scene.analysis})
	var manifest := {"format": FORMAT, "version": VERSION, "revision": revision, "current_scene": current_scene, "scenes": entries}
	# An unchanged canonical save is a no-op, including revision and exact manifest bytes.
	if FileAccess.file_exists(manifest_path):
		var previous := _read(manifest_path)
		if previous.ok:
			var parsed := _manifest(previous.bytes.get_string_from_utf8(), manifest_path)
			if parsed.diagnostics.is_empty():
				var stable := manifest.duplicate()
				stable.revision = parsed.value.revision
				if (StrictJson.stringify(stable, "\t") + "\n").to_utf8_buffer() == previous.bytes:
					if fingerprint(root) != expected_fingerprint:
						result.diagnostics.append(_diagnostic("EXTERNAL_CHANGE", "Project files changed externally while saving; reload before saving.", manifest_path))
						return result
					result.ok = true
					result.fingerprint = expected_fingerprint
					return result
	var temporary := ProjectPaths.resolve(root, ".project.sim.%s.tmp" % revision)
	if temporary.is_empty():
		result.diagnostics.append(_diagnostic("UNSAFE_PATH", "The temporary manifest path is unsafe.", root))
		return result
	var manifest_bytes := (StrictJson.stringify(manifest, "\t") + "\n").to_utf8_buffer()
	var message := _write(temporary, manifest_bytes)
	if not message.is_empty():
		result.diagnostics.append(_diagnostic("WRITE_MANIFEST", message, temporary))
		return result
	if fingerprint(root) != expected_fingerprint:
		DirAccess.remove_absolute(temporary)
		result.diagnostics.append(_diagnostic("EXTERNAL_CHANGE", "Project files changed externally while saving; reload before saving.", manifest_path))
		return result
	var error := DirAccess.rename_absolute(temporary, manifest_path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		result.diagnostics.append(_diagnostic("COMMIT_MANIFEST", "Cannot commit project manifest: %s." % error_string(error), manifest_path))
		return result
	result.ok = true
	var hashes := {}
	for scene in result.scenes:
		for id in scene.files: hashes[scene.files[id]] = _hash(scene.texts[id].to_utf8_buffer())
	result.fingerprint = _digest(manifest_bytes, hashes)
	return result

static func import_asset(root: String, source_path: String) -> AssetImportResult:
	var result := AssetImportResult.new()
	root = _folder(root, result.diagnostics)
	if root.is_empty(): return result
	var content := _read(source_path)
	if not content.ok:
		result.diagnostics.append(_diagnostic("READ_ASSET", content.message, source_path))
		return result
	var decoded := BasemapLoader.load_image(source_path)
	if not decoded.ok:
		result.diagnostics.append(_diagnostic("IMAGE_DECODE", decoded.error, source_path))
		return result
	var extension: String = decoded.source_format
	if extension == "jpeg": extension = "jpg"
	if extension not in ["png", "jpg", "webp", "bmp", "avif", "heif"]:
		result.diagnostics.append(_diagnostic("IMAGE_FORMAT", "Unsupported basemap content format.", source_path))
		return result
	var relative := "assets/%s.%s" % [_hash(content.bytes), extension]
	var destination := ProjectPaths.resolve(root, relative)
	if destination.is_empty():
		result.diagnostics.append(_diagnostic("UNSAFE_PATH", "Assets must not be written to unsafe paths.", root.path_join(relative)))
		return result
	if FileAccess.file_exists(destination):
		var existing := _read(destination)
		if not existing.ok or existing.bytes != content.bytes:
			result.diagnostics.append(_diagnostic("ASSET_CONFLICT", "An asset with the same name has different contents; the original file was preserved.", destination))
			return result
	else:
		var message := _write(destination, content.bytes)
		if not message.is_empty():
			result.diagnostics.append(_diagnostic("WRITE_ASSET", message, destination))
			return result
	result.ok = true
	result.relative_path = relative
	result.image = decoded.image
	return result

static func fingerprint(root: String) -> String:
	var path := ProjectPaths.resolve(root, MANIFEST)
	if path.is_empty(): return "unsafe-manifest".sha256_text()
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path): return EMPTY_FINGERPRINT.sha256_text()
	var content := _read(path)
	if not content.ok: return "unreadable-manifest".sha256_text()
	var parsed := _manifest(content.bytes.get_string_from_utf8(), path)
	var hashes := {}
	if parsed.diagnostics.is_empty():
		for scene in parsed.value.scenes:
			for relative in scene.nodes.values():
				var node_path := ProjectPaths.resolve(root, relative)
				if node_path.is_empty(): hashes[relative] = "unsafe"
				else:
					var node_content := _read(node_path)
					hashes[relative] = _hash(node_content.bytes) if node_content.ok else "missing"
	return _digest(content.bytes, hashes)

static func _folder(root: String, diagnostics: Array[Diagnostic]) -> String:
	var opened := ProjectFolders.open(root)
	if opened.ok: return opened.path
	diagnostics.append(_diagnostic("PROJECT_FOLDER", "Cannot open project directory: " + opened.error, root))
	return ""

static func _read(path: String) -> FileRead:
	var result := FileRead.new()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.message = "Cannot read file: %s (%s)." % [path.get_file(), error_string(FileAccess.get_open_error())]
		return result
	var length := file.get_length()
	result.bytes = file.get_buffer(length)
	var error := file.get_error()
	file.close()
	result.ok = result.bytes.size() == length and error in [OK, ERR_FILE_EOF]
	if not result.ok: result.message = "Incomplete file read: %s." % path.get_file()
	return result

static func _write(path: String, bytes: PackedByteArray) -> String:
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK: return "Cannot create directory: %s." % error_string(error)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return "Cannot write file: %s (%s)." % [path.get_file(), error_string(FileAccess.get_open_error())]
	file.store_buffer(bytes)
	file.flush()
	error = file.get_error()
	file.close()
	return "" if error == OK else "File write failed: %s (%s)." % [path.get_file(), error_string(error)]

static func _hash(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

static func _digest(manifest_bytes: PackedByteArray, hashes: Dictionary) -> String:
	var paths: Array = hashes.keys()
	paths.sort()
	var rows := PackedStringArray([_hash(manifest_bytes)])
	for path in paths: rows.append(path + ":" + hashes[path])
	return "\n".join(rows).sha256_text()

static func _diagnostic(code: String, message: String, file: String, uid := "", id := "", field := "") -> Diagnostic:
	var result := Diagnostic.create(code, message, id, field)
	result.file = file
	result.scene_uid = uid
	return result

static func _manifest(text: String, file: String) -> ManifestRead:
	var result := ManifestRead.new()
	var parsed := StrictJson.parse(text)
	result.lines = parsed.lines
	if not parsed.ok:
		var issue := _diagnostic("JSON_SYNTAX", parsed.message, file)
		issue.line = parsed.line
		result.diagnostics.append(issue)
		return result
	if not parsed.value is Dictionary:
		_schema(result, "Manifest must be a JSON object.", "", file)
		return result
	var value: Dictionary = parsed.value
	if not _keys(value, ["format", "version", "revision", "current_scene", "scenes"], "", file, result): return result
	if typeof(value.format) != TYPE_STRING or value.format != FORMAT or typeof(value.version) != TYPE_INT or value.version != VERSION:
		var issue := _diagnostic("PROJECT_VERSION", "Only sim-project version %d is supported." % VERSION, file, "", "", "version")
		issue.line = NodeCodec.field_line(result.lines, "version")
		result.diagnostics.append(issue)
		return result
	if typeof(value.revision) != TYPE_STRING or value.revision.is_empty() or value.revision in [".", ".."] or not value.revision.is_valid_filename():
		_schema(result, "revision must be a nonempty valid revision directory name.", "revision", file)
	if typeof(value.current_scene) != TYPE_STRING: _schema(result, "current_scene must be a string.", "current_scene", file)
	if not value.scenes is Array:
		_schema(result, "scenes must be an array.", "scenes", file)
		return result
	var uids := {}
	for index in value.scenes.size():
		var path := "scenes[%d]" % index
		var entry: Variant = value.scenes[index]
		if not entry is Dictionary:
			_schema(result, "Scene entry must be an object.", path, file)
			continue
		if not _keys(entry, ["uid", "name", "nodes"], path, file, result, ["analysis"]): continue
		if typeof(entry.uid) != TYPE_STRING or _uid_pattern.search(entry.uid) == null:
			_schema(result, "uid must be a lowercase UUID v4.", path + ".uid", file)
		elif uids.has(entry.uid): _schema(result, "Scene uids must be unique.", path + ".uid", file)
		else: uids[entry.uid] = true
		var name_error := NodeTypes.spec(&"Map", "name").check(entry.name)
		if not name_error.is_empty(): _schema(result, name_error, path + ".name", file)
		if not entry.nodes is Dictionary:
			_schema(result, "nodes must be an object of node paths.", path + ".nodes", file)
			continue
		for id in entry.nodes:
			var relative: Variant = entry.nodes[id]
			var field: String = path + ".nodes." + id
			if not NodeTypes.is_valid_id(id):
				_schema(result, "Node key must be a valid stable id.", field, file)
			if typeof(relative) != TYPE_STRING:
				_schema(result, "Node path must be a string.", field, file)
				continue
			var parts: PackedStringArray = relative.split("/", true)
			if parts.size() != 4 or parts[0] != "scenes" or parts[1] != entry.uid or parts[2].is_empty() or parts[2] in [".", ".."] or not parts[2].is_valid_filename() or parts[3] != id + ".simnode.json":
				_schema(result, "Node path must match scenes/<uid>/<revision>/<id>.simnode.json.", field, file)
	if typeof(value.current_scene) == TYPE_STRING and ((not value.scenes.is_empty() and not uids.has(value.current_scene)) or (value.scenes.is_empty() and not value.current_scene.is_empty())):
		_schema(result, "current_scene must refer to a manifest scene, or be empty for an empty project.", "current_scene", file)
	if result.diagnostics.is_empty(): result.value = value
	return result

static func _keys(value: Dictionary, fields: Array, path: String, file: String, result: ManifestRead, optional: Array = []) -> bool:
	var before := result.diagnostics.size()
	for field in value:
		if not field in fields and field not in optional: _schema(result, "Unknown manifest field: " + field, (path + "." if not path.is_empty() else "") + field, file)
	for field in fields:
		if not value.has(field): _schema(result, "Missing manifest field: " + field, (path + "." if not path.is_empty() else "") + field, file)
	return result.diagnostics.size() == before

static func _schema(result: ManifestRead, message: String, field: String, file: String) -> void:
	var issue := _diagnostic("PROJECT_SCHEMA", message, file, "", "", field)
	issue.line = NodeCodec.field_line(result.lines, field)
	result.diagnostics.append(issue)

static func _analysis_issues(items: Array[Diagnostic], index: int, uid: String, file: String, lines: Dictionary, fallback: bool) -> Array[Diagnostic]:
	for issue in items:
		issue.field = "scenes[%d].analysis" % index + ("." + issue.field if not issue.field.is_empty() else "")
		issue.file = file
		issue.scene_uid = uid
		issue.line = NodeCodec.field_line(lines, issue.field)
		if fallback:
			issue.severity = &"warning"
			issue.message = "Analysis settings reverted to defaults: " + issue.message
	return items
