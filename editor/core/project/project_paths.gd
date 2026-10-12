class_name ProjectPaths extends RefCounted

static func resolve(root: String, relative: String) -> String:
	if not root.is_absolute_path() or root.begins_with("res://") or root.begins_with("user://"): return ""
	if relative.is_empty() or relative.is_absolute_path() or relative.contains("\\") or relative.contains(":"):
		return ""
	var parent := root
	var segments := relative.split("/", true)
	for index in segments.size():
		var segment := segments[index]
		if segment.is_empty() or segment in [".", ".."] or not segment.is_valid_filename(): return ""
		for character in segment:
			if character.unicode_at(0) < 32: return ""
		var directory := DirAccess.open(parent)
		if directory == null and DirAccess.dir_exists_absolute(parent): return ""
		if directory != null and directory.is_link(segment): return ""
		parent = parent.path_join(segment)
		if index < segments.size() - 1 and FileAccess.file_exists(parent): return ""
	return parent
