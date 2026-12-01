extends VerifySuite

var _children: Array[Dictionary] = []
func _init() -> void: call_deferred("_run")

func _arguments(args: Array) -> PackedStringArray:
	var result := PackedStringArray(["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/run_sim.gd", "--"])
	result.append_array(PackedStringArray(args))
	return result

func _spawn(args: Array) -> Dictionary:
	var child := OS.execute_with_pipe(OS.get_executable_path(), _arguments(args), false)
	assert(not child.is_empty())
	child.out = PackedByteArray()
	child.err = PackedByteArray()
	_children.append(child)
	return child

func _drain(child: Dictionary) -> void:
	child.out.append_array(child.stdio.get_buffer(65536))
	child.err.append_array(child.stderr.get_buffer(65536))

## Waits for exit while the panel fixture keeps pumping; returns the exit code.
func _wait_exit(child: Dictionary) -> int:
	var start := Time.get_ticks_msec()
	while OS.is_process_running(child.pid) and Time.get_ticks_msec() - start < 10000:
		_drain(child)
		await frames(1)
	_drain(child)
	check(not OS.is_process_running(child.pid), "Runner exits on its own")
	child.stdio.close()
	child.stderr.close()
	return OS.get_process_exit_code(child.pid)

func _failure(args: Array, message: String) -> void:
	var child := _spawn(args)
	var code := await _wait_exit(child)
	check(code != 0 and child.out.is_empty() and child.err.get_string_from_utf8().contains(message), "Runner fails with an empty stdout and a nonzero exit: " + message)

## The ready line appears only after the panel accepted the runner.
func _ready_line(child: Dictionary, port: int, uid: String) -> void:
	var start := Time.get_ticks_msec()
	while child.out.find(10) < 0 and OS.is_process_running(child.pid) and Time.get_ticks_msec() - start < 5000:
		_drain(child)
		await frames(1)
	_drain(child)
	var lines: PackedStringArray = child.out.get_string_from_utf8().strip_edges().split("\n")
	var ready := StrictJson.parse(lines[0])
	check(ready.ok and ready.value == {"type": "ready", "host": "127.0.0.1", "port": port, "scene": uid}, "Runner prints exactly one machine-readable readiness line once the panel accepts it")
	check(lines.size() == 1 and OS.is_process_running(child.pid), "Runner stays attached waiting for the panel")

func _clean_exit(child: Dictionary) -> void:
	var code := await _wait_exit(child)
	check(code == 0, "Runner exits with 0 once the accepted link ends")
	check(not child.err.get_string_from_utf8().contains("SCRIPT ERROR") and not child.err.get_string_from_utf8().contains("ERROR:"), "Runner shutdown has no script/engine errors")

## The runner dials the panel and listens on nothing (D2).
func _outbound_only(child: Dictionary, port: int) -> void:
	if OS.get_name() != "macOS": return
	var listening: Array = []
	OS.execute("/usr/sbin/lsof", ["-a", "-p", str(child.pid), "-nP", "-iTCP", "-sTCP:LISTEN"], listening, true)
	var connected: Array = []
	var status := OS.execute("/usr/sbin/lsof", ["-a", "-p", str(child.pid), "-nP", "-iTCP:" + str(port), "-sTCP:ESTABLISHED"], connected, true)
	check(not "\n".join(listening).contains("LISTEN") and status == 0 and "\n".join(connected).contains("->127.0.0.1:" + str(port)), "OS socket table shows the runner only connected out to the panel's loopback port")

func _closed_port() -> int:
	var listener := TCPServer.new()
	assert(listener.listen(0, "127.0.0.1") == OK)
	var port := listener.get_local_port()
	listener.stop()
	return port

func _run() -> void:
	var doc := SimulationFixture.create([Vector2i.ONE, Vector2i(8, 8), Vector2i(9, 9), Vector2i(10, 10)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "wait", "quota": 100}])
		tx.set_value("character_3", "route", [{"cell": Vector2i(9, 9), "wait": 0}, {"cell": Vector2i(11, 9), "wait": 0}]), [5, 5, 1, 1], ["formatInput", "directInput", "behaviorTree", "behaviorTree"])
	var folder := SimulationFixture.project(self, [doc])
	await _failure([], "Usage")
	await _failure(["relative", doc.uid], "absolute path")
	await _failure([folder, doc.uid, "--port", "5577"], "Usage")
	for port: String in ["0", "-1", "65536", "1.5", "abc"]: await _failure([folder, doc.uid, "--connect", port], "Port")
	await _failure([folder.path_join("absent"), doc.uid], "Cannot open project directory")
	await _failure([folder, "absent"], "Scene not found")
	var no_input := SimulationFixture.create([Vector2i.ONE], func(_tx: SceneTransaction) -> void: pass)
	await _failure([SimulationFixture.project(self, [no_input]), no_input.uid], "no formatInput")
	var other := SimulationFixture.create([Vector2i.ONE], func(_tx: SceneTransaction) -> void: pass, [], ["formatInput"])
	await _failure([SimulationFixture.project(self, [doc, other]), "Interface"], "name is ambiguous")
	var project := ProjectStorage.load_project(folder)
	var path: String = folder.path_join(project.scenes[0].files["character"])
	var original := FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{bad")
	file.close()
	await _failure([folder, doc.uid], "broken scene")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(original)
	file.close()
	var closed := _closed_port()
	await _failure([folder, doc.uid, "--connect", str(closed)], "Cannot connect to panel 127.0.0.1:%d" % closed)
	var busy := SimulationPanelFixture.new(self)
	var refused := _spawn([folder, doc.uid, "--connect", str(busy.port)])
	await busy.accept("busy")
	var code := await _wait_exit(refused)
	check(code != 0 and refused.out.is_empty() and refused.err.get_string_from_utf8().contains("A simulation is already attached to the panel"), "A busy panel refuses the runner: empty stdout, nonzero exit and the panel's reason")
	busy.close()
	var fingerprint := ProjectStorage.fingerprint(folder)
	var client := SimulationPanelFixture.new(self)
	var child := _spawn([folder, doc.uid, "--connect", str(client.port)])
	var hello := await client.accept()
	await _ready_line(child, client.port, doc.uid)
	_outbound_only(child, client.port)
	check(hello.scene.uid == doc.uid and hello.controlled == ["character"], "Runner loads selected UID, sends hello first and only formatInput is externally controlled")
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
	check((await client.read()).reason == "client" and OS.is_process_running(child.pid), "End closes the episode while keeping the runner attached for reset")
	client.send({"type": "reset"})
	check((await client.read()).episode == 2, "CLI reset starts the next episode on the same link")
	client.send({"type": "close"})
	check((await client.read()).episode == 2, "Close during an active episode sends ended before shutdown")
	await _clean_exit(child)
	client.close()
	check(ProjectStorage.fingerprint(folder) == fingerprint, "Runner never writes the project or source files")
	# A unique name is accepted, then the panel closing the link ends the runner without a close command.
	client = SimulationPanelFixture.new(self)
	child = _spawn([folder, "Interface", "--connect", str(client.port)])
	await client.accept()
	await _ready_line(child, client.port, doc.uid)
	client.close()
	await _clean_exit(child)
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
	var client := SimulationPanelFixture.new(self)
	var child := _spawn([folder, doc.uid, "--connect", str(client.port)])
	check((await client.accept()).version == 5, "Actual CLI rule runner advertises v5")
	await _ready_line(child, client.port, doc.uid)
	client.send({"type": "start", "world_state": true})
	await client.read()
	client.send({"type": "actions", "actions": {"character": "attack", "character_2": "attack"}})
	var ended := await client.read()
	check(ended.reason == "eliminated" and ended.time == 60 and ended.world.state.characters.all(func(actor: Dictionary) -> bool: return not actor.exists) and OS.is_process_running(child.pid), "CLI automatically ends with its final world and stays attached for reset/close")
	client.send({"type": "reset"})
	check((await client.read()).agents.size() == 2, "Actual CLI resets eliminated roles")
	client.send({"type": "close"})
	await client.read()
	await _clean_exit(child)
	client.close()
	check(ProjectStorage.fingerprint(folder) == fingerprint, "CLI interaction rules never write the project")
