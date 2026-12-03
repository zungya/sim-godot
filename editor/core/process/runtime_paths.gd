## Files next to an exported application live outside res:// (the packed resources).
class_name RuntimePaths extends RefCounted

static func pysim_directory() -> String:
	return pysim_path(OS.has_feature("editor"), OS.get_name(), OS.get_executable_path(), ProjectSettings.globalize_path("res://"))

static func pysim_path(in_editor: bool, platform: String, executable: String, resources: String) -> String:
	if in_editor: return resources.path_join("pysim")
	var directory := executable.get_base_dir()
	# App.app/Contents/MacOS/binary -> the directory containing App.app.
	if platform == "macOS": directory = directory.get_base_dir().get_base_dir().get_base_dir()
	return directory.path_join("pysim")

## Documents first, then the Windows profile or its system-provided parent; no HOME requirement.
static func user_directory() -> String:
	var documents := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	return first_directory(PackedStringArray([documents, OS.get_environment("USERPROFILE"), documents.get_base_dir(), OS.get_user_data_dir()]))

static func first_directory(candidates: PackedStringArray) -> String:
	for candidate in candidates:
		if not candidate.is_empty() and DirAccess.dir_exists_absolute(candidate): return candidate
	return ""
