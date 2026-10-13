## Project folder validation. ProjectStorage owns versioned scene and node persistence.
class_name ProjectFolders
extends RefCounted

static func name_error(value: String) -> String:
	var name := value.strip_edges()
	if name.is_empty():
		return "Enter a project name."
	if name in [".", ".."] or not name.is_valid_filename() or name.ends_with("."):
		return "Use a folder name without path separators or special characters."
	for i in name.length():
		if name.unicode_at(i) < 32:
			return "The project name cannot contain control characters."
	return ""

static func create_error(parent: String, name: String) -> String:
	var error := name_error(name)
	if not error.is_empty():
		return error
	var folder := open(parent)
	if not folder.ok:
		return "Choose an existing parent folder." if parent.is_empty() else folder.error
	var target: String = folder.path.path_join(name.strip_edges())
	if DirAccess.dir_exists_absolute(target) or FileAccess.file_exists(target):
		return "A file or folder with this project name already exists. Choose another name."
	return ""

static func create(parent: String, name: String) -> Dictionary:
	var error := create_error(parent, name)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var target := parent.simplify_path().path_join(name.strip_edges())
	var result := DirAccess.make_dir_absolute(target)
	if result != OK:
		return {"ok": false, "error": "Could not create the project folder: %s." % error_string(result)}
	return open(target)

static func open(path: String) -> Dictionary:
	if path.is_empty() or not path.is_absolute_path() or path.begins_with("res://") or path.begins_with("user://"):
		return {"ok": false, "error": "Choose a project folder on your computer."}
	var normalized := path.simplify_path()
	if normalized != "/" and not normalized.ends_with(":/"):
		normalized = normalized.trim_suffix("/")
	if not DirAccess.dir_exists_absolute(normalized):
		return {"ok": false, "error": "The selected project folder does not exist."}
	var directory := DirAccess.open(normalized)
	if directory == null:
		return {"ok": false, "error": "Could not open the project folder: %s." % error_string(DirAccess.get_open_error())}
	var result := directory.list_dir_begin()
	if result != OK:
		return {"ok": false, "error": "The selected project folder cannot be read."}
	directory.list_dir_end()
	var name := normalized.get_file() if not normalized.get_file().is_empty() else normalized
	return {"ok": true, "path": normalized, "name": name}
