extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 3]:
		_fail("Usage: export_scene.gd -- <project-directory> [<uid-or-name> <output-file>]")
		return
	if not args[0].is_absolute_path():
		_fail("Project directory must be an absolute path; Godot --path changes the working directory, so relative paths do not refer to the caller's directory.")
		return
	if args.size() == 3 and not args[2].is_absolute_path():
		_fail("Output file must be an absolute path; Godot --path changes the working directory, so relative paths do not refer to the caller's directory.")
		return
	var project := ProjectStorage.load_project(args[0])
	if not project.manifest_ok:
		for diagnostic in project.diagnostics: printerr(diagnostic.message)
		quit(1)
		return
	for scene in project.scenes:
		for warning in scene.warnings:
			printerr("warning %s · %s · %s · %s" % [warning.code, scene.uid, warning.node_id, warning.message])
	if args.size() == 1:
		for scene in project.scenes:
			print("%s\t%s\t%s" % [scene.uid, scene.document.display_name() if scene.document != null else scene.name,
				"exportable" if scene.document != null else "broken"])
		quit()
		return
	var matches: Array[SceneSnapshot] = []
	for scene in project.scenes:
		if scene.uid == args[1]:
			matches = [scene]
			break
		var name := scene.document.display_name() if scene.document != null else scene.name
		if name == args[1]: matches.append(scene)
	if matches.size() != 1:
		_fail("Scene not found: " + args[1] if matches.is_empty() else "Scene name is ambiguous; use its uid: " + args[1])
		return
	var scene := matches[0]
	if scene.document == null:
		_fail("Cannot export a broken scene: " + args[1])
		return
	var message := SceneExport.save(scene.document, args[2])
	if not message.is_empty():
		_fail(message)
		return
	print("Scene exported · " + args[2])
	quit()

func _fail(message: String) -> void:
	printerr(message)
	quit(1)
