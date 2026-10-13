## UI tests use private project folders; the development fixture may contain user work.
extends RefCounted

static func create_preview(suite: VerifySuite) -> WorkspacePreview:
	var preview: WorkspacePreview = load("res://tests/scenes/workspace_preview.tscn").instantiate()
	isolate(preview, suite)
	return preview

static func isolate(preview: WorkspacePreview, suite: VerifySuite) -> void:
	var folder := suite.temp_dir("workspace_fixture")
	var path := folder.path_join("example.png")
	var copy := FileAccess.open(path, FileAccess.WRITE)
	if copy != null:
		copy.store_buffer(FileAccess.get_file_as_bytes("res://tests/fixtures/workspace/example.png"))
		copy.close()
	preview.image_path = path
	preview.project_root = folder
