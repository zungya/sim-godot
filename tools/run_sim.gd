extends SceneTree

var _link: SimulationLink
var _scene_uid := ""
var _announced := false
const ACTIVE_WAIT_USEC := 20
const IDLE_WAIT_USEC := 2000
const IDLE_WAIT_DIVISOR := 14

func _init() -> void:
	# The CLI has its own adaptive wait; headless's default per-frame sleep limits TCP throughput.
	if DisplayServer.get_name() == "headless": OS.low_processor_usage_mode_sleep_usec = 0
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2, 4] or (args.size() == 4 and args[2] != "--connect"):
		_fail("用法：run_sim.gd -- <绝对项目目录> <地图 uid 或唯一名称> [--connect 5577]")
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
		if props.controller == "directInput": printerr("「%s」的 %s 在命令行运行器中原地等待。" % [props.name, props.controller])
	_scene_uid = scene.uid
	_link = SimulationLink.new(protocol, port)

func _process(_delta: float) -> bool:
	# Bound idle polling per engine frame; each pass keeps receive/advance/send ordering.
	for _cycle in 128:
		if _link == null: return false
		var received := _link.poll()
		if _link.ended():
			# Failing before acceptance is an error; a link closed after acceptance is the normal end.
			if _announced: _stop(0)
			else: _fail(_link.reason)
			return false
		if not _link.accepted():
			_wait_for_input()
			continue
		if not _announced:
			_announced = true
			print(StrictJson.stringify({"type": "ready", "host": "127.0.0.1", "port": _link.port, "scene": _scene_uid}))
		if _link.protocol.closed:
			if _link.drained():
				_stop(0)
				return false
		elif _link.protocol.pending.is_empty():
			var outgoing := _link.protocol.advance()
			_link.send(outgoing)
		# Stay responsive during a round trip, then back off while waiting indefinitely for the peer.
		if received: break
		_wait_for_input()
	return false

func _wait_for_input() -> void:
	var idle := Time.get_ticks_usec() - _link.last_activity_usec
	var wait := clampi(ACTIVE_WAIT_USEC + idle / IDLE_WAIT_DIVISOR, ACTIVE_WAIT_USEC, IDLE_WAIT_USEC) if _link.drained() else ACTIVE_WAIT_USEC
	OS.delay_usec(wait)

func _finalize() -> void:
	if _link != null: _link.close()

func _stop(code: int) -> void:
	_link.close()
	_link = null
	quit(code)

func _fail(message: String) -> void:
	printerr(message)
	if _link != null:
		_link.close()
		_link = null
	quit(1)
