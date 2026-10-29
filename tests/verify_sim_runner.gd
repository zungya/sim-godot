extends VerifySuite

var _children: Array[Dictionary] = []
func _init() -> void: call_deferred("_run")

func _arguments(args: Array) -> PackedStringArray:
	var result := PackedStringArray(["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/run_sim.gd", "--"])
	result.append_array(PackedStringArray(args))
	return result

func _failure(args: Array, message: String) -> void:
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), _arguments(args), output, true)
	check(status != 0 and "\n".join(output).contains(message), "Runner rejects startup with a nonzero exit: " + message)

func _drain(child: Dictionary) -> void:
	child.out.append_array(child.stdio.get_buffer(65536))
	child.err.append_array(child.stderr.get_buffer(65536))

func _start(folder: String, selector: String, port: int, uid: String) -> Dictionary:
	var child := OS.execute_with_pipe(OS.get_executable_path(), _arguments([folder, selector, "--port", str(port)]), false)
	assert(not child.is_empty())
	child.out = PackedByteArray()
	child.err = PackedByteArray()
	_children.append(child)
	var start := Time.get_ticks_msec()
	while child.out.find(10) < 0 and OS.is_process_running(child.pid) and Time.get_ticks_msec() - start < 5000:
		_drain(child)
		await frames(1)
	_drain(child)
	var lines: PackedStringArray = child.out.get_string_from_utf8().strip_edges().split("\n")
	var ready := StrictJson.parse(lines[0])
	check(ready.ok and ready.value == {"type": "ready", "host": "127.0.0.1", "port": port, "scene": uid}, "CLI prints exactly one machine-readable loopback readiness line")
	check(lines.size() == 1 and OS.is_process_running(child.pid), "Runner stays alive waiting for its client")
	return child

func _exit(child: Dictionary) -> void:
	var start := Time.get_ticks_msec()
	while OS.is_process_running(child.pid) and Time.get_ticks_msec() - start < 5000:
		_drain(child)
		await frames(1)
	_drain(child)
	check(not OS.is_process_running(child.pid) and OS.get_process_exit_code(child.pid) == 0, "CLI exits cleanly after close or disconnect")
	check(not child.err.get_string_from_utf8().contains("SCRIPT ERROR") and not child.err.get_string_from_utf8().contains("ERROR:"), "Runner shutdown has no script/engine errors")
	child.stdio.close()
	child.stderr.close()

func _free_port() -> int:
	var listener := TCPServer.new()
	assert(listener.listen(0, "127.0.0.1") == OK)
	var port := listener.get_local_port()
	listener.stop()
	return port

func _loopback_only(child: Dictionary, port: int) -> void:
	if OS.get_name() != "macOS": return
	var output: Array = []
	var status := OS.execute("/usr/sbin/lsof", ["-a", "-p", str(child.pid), "-nP", "-iTCP:" + str(port), "-sTCP:LISTEN"], output, true)
	check(status == 0 and "\n".join(output).contains("127.0.0.1:" + str(port)) and not "\n".join(output).contains("*:" + str(port)), "OS socket table confirms the runner listens only on loopback")

func _run() -> void:
	var doc := SimulationFixture.create([Vector2i.ONE, Vector2i(8, 8), Vector2i(9, 9), Vector2i(10, 10)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "wait", "quota": 100}])
		tx.set_value("character_3", "route", [{"cell": Vector2i(9, 9), "wait": 0}, {"cell": Vector2i(11, 9), "wait": 0}]), [5, 5, 1, 1], ["formatInput", "directInput", "behaviorTree", "behaviorTree"])
	var folder := SimulationFixture.project(self, [doc])
	_failure([], "用法")
	_failure(["relative", doc.uid], "绝对路径")
	_failure([folder, doc.uid, "--bad", "2"], "用法")
	for port: String in ["0", "-1", "65536", "1.5", "abc"]: _failure([folder, doc.uid, "--port", port], "端口")
	_failure([folder.path_join("absent"), doc.uid], "无法打开项目目录")
	_failure([folder, "absent"], "找不到地图")
	var no_input := SimulationFixture.create([Vector2i.ONE], func(_tx: SceneTransaction) -> void: pass)
	_failure([SimulationFixture.project(self, [no_input]), no_input.uid], "没有 formatInput")
	var other := SimulationFixture.create([Vector2i.ONE], func(_tx: SceneTransaction) -> void: pass, [], ["formatInput"])
	_failure([SimulationFixture.project(self, [doc, other]), "Interface"], "名称不唯一")
	var project := ProjectStorage.load_project(folder)
	var path: String = folder.path_join(project.scenes[0].files["character"])
	var original := FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{bad")
	file.close()
	_failure([folder, doc.uid], "地图已损坏")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(original)
	file.close()
	var occupied := TCPServer.new()
	assert(occupied.listen(0, "127.0.0.1") == OK)
	_failure([folder, doc.uid, "--port", str(occupied.get_local_port())], "无法监听")
	occupied.stop()
	var fingerprint := ProjectStorage.fingerprint(folder)
	var port := _free_port()
	var child := await _start(folder, doc.uid, port, doc.uid)
	_loopback_only(child, port)
	var client := SimulationClientFixture.new(self)
	await client.connect_to(port)
	var hello := await client.read()
	check(hello.scene.uid == doc.uid and hello.controlled == ["character"], "Runner loads selected UID and only formatInput is externally controlled")
	client.send({"type": "start", "world_state": true})
	var request := await client.read()
	var run_start := Time.get_ticks_msec()
	for index in 10:
		client.send({"type": "actions", "actions": {"character": "wait"}})
		request = await client.read()
	check(request.time == 12000 and request.agents[0].elapsed == 1200 and Time.get_ticks_msec() - run_start < 5000 and request.world.state.characters.all(func(actor: Dictionary) -> bool: return actor.position == ([1, 1] if actor.id == "character" else ([8, 8] if actor.id == "character_2" else ([9, 9] if actor.id == "character_3" else [10, 10])))), "CLI runs exact Quota timing without realtime pacing; patrol returns to its starting point after whole loops")
	check(request.world.events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == "character_3" and event.action == "right") and request.world.events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == "character_3" and event.action == "left"), "Real CLI world events include autonomous patrol movement in both directions")
	_drain(child)
	var warnings: String = child.err.get_string_from_utf8()
	check(warnings.count("directInput") == 1 and warnings.count("behaviorTree") == 0, "Only directInput is deferred on CLI; behaviorTree has no waiting explanation")
	client.send({"type": "end"})
	check((await client.read()).reason == "client" and OS.is_process_running(child.pid), "End closes the episode while keeping the runner available for reset")
	client.send({"type": "reset"})
	check((await client.read()).episode == 2, "CLI reset starts the next episode on the same connection")
	client.send({"type": "close"})
	check((await client.read()).episode == 2, "Close during an active episode sends ended before shutdown")
	await _exit(child)
	client.close()
	check(ProjectStorage.fingerprint(folder) == fingerprint, "Runner never writes the project or source files")
	# A unique name is accepted, then a TCP disconnect exits without a close command.
	port = _free_port()
	child = await _start(folder, "Interface", port, doc.uid)
	client = SimulationClientFixture.new(self)
	await client.connect_to(port)
	await client.read()
	client.close()
	await _exit(child)
	await _interaction_cli()
	finish("Simulation runner")

func _finalize() -> void:
	for child in _children:
		if OS.is_process_running(child.pid): OS.kill(child.pid)
	super._finalize()

func _interaction_cli() -> void:
	var doc := InteractionFixture.create("fps", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "wait", "quota": 1}])
		tx.set_value("character_2", "actions", [{"name": "wait", "quota": 1}]), {"fps_health": 1}, ["formatInput", "formatInput"])
	var folder := SimulationFixture.project(self, [doc])
	var fingerprint := ProjectStorage.fingerprint(folder)
	var port := _free_port()
	var child := await _start(folder, doc.uid, port, doc.uid)
	var client := SimulationClientFixture.new(self)
	await client.connect_to(port)
	check((await client.read()).version == 5, "Actual CLI rule runner advertises v5")
	client.send({"type": "start", "world_state": true})
	await client.read()
	client.send({"type": "actions", "actions": {"character": "attack", "character_2": "attack"}})
	var ended := await client.read()
	check(ended.reason == "eliminated" and ended.time == 60 and ended.world.state.characters.all(func(actor: Dictionary) -> bool: return not actor.exists) and OS.is_process_running(child.pid), "CLI automatically ends with its final world and stays available for reset/close")
	client.send({"type": "reset"})
	check((await client.read()).agents.size() == 2, "Actual CLI resets eliminated roles")
	client.send({"type": "close"})
	await client.read()
	await _exit(child)
	client.close()
	check(ProjectStorage.fingerprint(folder) == fingerprint, "CLI interaction rules never write the project")
	# Exercise the published Python example through a naturally eliminated episode and reset.
	port = _free_port()
	child = await _start(folder, doc.uid, port, doc.uid)
	var output: Array = []
	var status := OS.execute("python3", [ProjectSettings.globalize_path("res://tools/sim_client_example.py"), "--port", str(port), "--steps", "20", "--seed", "0"], output, true)
	check(status == 0 and "\n".join(output).contains("reason=eliminated") and "\n".join(output).contains("episode 2") and "\n".join(output).contains("closed"), "Python v5 example completes automatically ended episodes, resets and closes: " + "\n".join(output))
	await _exit(child)
