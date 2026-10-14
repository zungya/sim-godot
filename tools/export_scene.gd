extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 3]:
		_fail("用法：export_scene.gd -- <项目目录> [<uid 或名称> <输出文件>]")
		return
	if not args[0].is_absolute_path():
		_fail("项目目录必须是绝对路径；Godot --path 会切换工作目录，相对路径不会指向调用者的目录。")
		return
	if args.size() == 3 and not args[2].is_absolute_path():
		_fail("输出文件必须是绝对路径；Godot --path 会切换工作目录，相对路径不会指向调用者的目录。")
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
		_fail("找不到场景：" + args[1] if matches.is_empty() else "场景名称匹配多个场景，请使用 uid：" + args[1])
		return
	var scene := matches[0]
	if scene.document == null:
		_fail("场景已损坏，无法导出：" + args[1])
		return
	var message := SceneExport.save(scene.document, args[2])
	if not message.is_empty():
		_fail(message)
		return
	print("场景已导出 · " + args[2])
	quit()

func _fail(message: String) -> void:
	printerr(message)
	quit(1)
