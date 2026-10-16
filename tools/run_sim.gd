extends SceneTree

var _server: SimulationServer

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2, 4] or (args.size() == 4 and args[2] != "--port"):
		_fail("用法：run_sim.gd -- <绝对项目目录> <地图 uid 或唯一名称> [--port 5577]")
		return
	if not args[0].is_absolute_path():
		_fail("项目目录必须是绝对路径。")
		return
	var port := 5577
	if args.size() == 4:
		if not args[3].is_valid_int() or args[3].to_int() < 1 or args[3].to_int() > 65535:
			_fail("端口必须是 1–65535 的整数。")
			return
		port = args[3].to_int()
	var project := ProjectStorage.load_project(args[0])
	if not project.manifest_ok:
		for issue in project.diagnostics: printerr(issue.message)
		quit(1)
		return
	var matches: Array[SceneSnapshot] = []
	for scene in project.scenes:
		if scene.uid == args[1]:
			matches = [scene]
			break
		if (scene.document.display_name() if scene.document != null else scene.name) == args[1]: matches.append(scene)
	if matches.size() != 1:
		_fail("找不到地图：" + args[1] if matches.is_empty() else "地图名称不唯一，请使用 uid：" + args[1])
		return
	var scene := matches[0]
	if scene.document == null:
		for issue in scene.diagnostics: printerr(issue.message)
		_fail("地图已损坏，无法运行：" + args[1])
		return
	for warning in scene.warnings: printerr("warning %s · %s" % [warning.code, warning.message])
	var exported := SceneExport.encode(scene.document)
	var protocol := SimulationProtocol.new(exported)
	if protocol.controlled.is_empty():
		_fail("地图没有 formatInput 角色，无法启动命令行运行器。")
		return
	for id in protocol.kernel.actors:
		var props := protocol.kernel.properties(id)
		if props.controller != "formatInput": printerr("「%s」的 %s 在命令行运行器中原地等待。" % [props.name, props.controller])
	_server = SimulationServer.new(protocol)
	var result := _server.listen(port)
	if result != OK:
		_fail("无法监听 127.0.0.1:%d（%s）。" % [port, error_string(result)])
		return
	print(JSON.stringify({"type": "ready", "host": "127.0.0.1", "port": port, "scene": scene.uid}, "", false))

func _process(_delta: float) -> bool:
	if _server == null: return false
	var received := _server.poll()
	if _server.disconnected:
		_server.stop()
		quit()
	elif _server.protocol.closed:
		if _server.drained():
			_server.stop()
			quit()
	elif _server.connected():
		_server.send(_server.protocol.advance())
	# send() flushes this turn's request; sleep only without input or queued output.
	if not received and _server.drained(): OS.delay_msec(1)
	return false

func _finalize() -> void:
	if _server != null: _server.stop()

func _fail(message: String) -> void:
	printerr(message)
	quit(1)
