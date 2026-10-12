## UI tests use private project folders; the development fixture may contain user work.
extends RefCounted

static var _folders: Array[String] = []

static func create_preview() -> WorkspacePreview:
	var preview: WorkspacePreview = load("res://tests/scenes/workspace_preview.tscn").instantiate()
	isolate(preview)
	return preview

static func isolate(preview: WorkspacePreview) -> void:
	var folder := ProjectSettings.globalize_path("user://workspace_fixture_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	_folders.append(folder)
	var path := folder.path_join("example.png")
	var copy := FileAccess.open(path, FileAccess.WRITE)
	if copy != null:
		copy.store_buffer(FileAccess.get_file_as_bytes("res://tests/fixtures/workspace/example.png"))
		copy.close()
	preview.image_path = path

static func cleanup() -> void:
	for folder in _folders:
		_remove_tree(folder)
	_folders.clear()

static func _remove_tree(path: String) -> void:
	for child in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(child))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
