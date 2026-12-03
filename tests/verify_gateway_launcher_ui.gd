## Monitoring panel launcher and the formatInput 运行 flow. A stand-in panel process and browser cover the
## button, menu, auto-start, every failure and stopping; one real uv panel on free ports then runs the editor
## manually through the panel API and from the start with the repository example client in external mode.
extends VerifySuite

var _launches: Array = []
var _opened: Array[String] = []
var _stand_in: FakeChildProcess
var _browser_result := OK

func _init() -> void: call_deferred("_run")

func _free_port() -> int:
	var tcp := TCPServer.new()
	assert(tcp.listen(0, "127.0.0.1") == OK)
	var port := tcp.get_local_port()
	tcp.stop()
	return port

func _uv() -> String:
	var output: Array = []
	OS.execute("/bin/sh", ["-c", "command -v uv"], output)
	return output[0].strip_edges() if not output.is_empty() else ""

func _stub(controller: GatewayController) -> void:
	controller.spawn = func(program: String, arguments: PackedStringArray) -> ChildProcess:
		_launches.append([program, arguments])
		_stand_in = FakeChildProcess.new()
		return _stand_in
	controller.open_url = func(url: String) -> int:
		_opened.append(url)
		return _browser_result

func _output(f: UIFixture) -> String:
	return f.workspace.viewport_workspace.output_panel.output_label.get_parsed_text()

func _output_shown(f: UIFixture) -> bool:
	var dock := f.workspace.bottom_dock
	return dock.current_index == dock.get_page_index(f.workspace.viewport_workspace.output_panel)

func _wait(condition: Callable, limit_msec := 30000) -> bool:
	var deadline := Time.get_ticks_msec() + limit_msec
	while not condition.call():
		if Time.get_ticks_msec() > deadline: return false
		await frames(1)
	return true

## uv and its Python child both carry the full panel command line.
func _panels(sim: int, listen: int, panel: int) -> PackedStringArray:
	var output: Array = []
	OS.execute("pgrep", ["-f", "pysim.gateway --sim-port %d --listen %d --panel %d" % [sim, listen, panel]], output)
	return output[0].split("\n", false) if not output.is_empty() else PackedStringArray()

func _ports_free(ports: Array) -> bool:
	for port: int in ports:
		var server := TCPServer.new()
		if server.listen(port, "127.0.0.1") != OK: return false
		server.stop()
	return true

func _listening(pid: int) -> String:
	var output: Array = []
	OS.execute("/usr/sbin/lsof", ["-a", "-p", str(pid), "-nP", "-iTCP", "-sTCP:LISTEN"], output, true)
	return "\n".join(output)

## Real HTTP against the real panel; returns the decoded JSON body.
func _api(port: int, path: String, body: Variant = null) -> Dictionary:
	var http := HTTPClient.new()
	assert(http.connect_to_host("127.0.0.1", port) == OK)
	while http.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
		http.poll()
		await frames(1)
	if body == null: assert(http.request(HTTPClient.METHOD_GET, path, []) == OK)
	else: assert(http.request(HTTPClient.METHOD_POST, path, ["Content-Type: application/json"], JSON.stringify(body)) == OK)
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		await frames(1)
	var raw := PackedByteArray()
	while http.get_status() == HTTPClient.STATUS_BODY:
		http.poll()
		raw.append_array(http.read_response_body_chunk())
		await frames(1)
	var parsed := StrictJson.parse(raw.get_string_from_utf8())
	return parsed.value if parsed.ok and parsed.value is Dictionary else {}

func _start(f: UIFixture) -> void:
	await f.click(f.workspace.menu_bar.gateway_button)
	_stand_in.ready_line(f.context.simulation_port)
	await frames(3)

func _entries(f: UIFixture) -> void:
	var bar := f.workspace.menu_bar
	var menu := bar.run_menu
	check(bar.gateway_button.get_index() == bar.stop_button.get_index() + 1 and bar.gateway_button.text == "Monitoring Panel" and not bar.gateway_button.disabled,
		"The 监控面板 button sits right after 运行 / 暂停 / 结束 and is available in a project")
	check(menu.get_item_text(menu.get_item_index(5)) == "Monitoring Panel" and menu.get_item_text(menu.get_item_index(6)) == "Stop Monitoring Panel"
		and not menu.is_item_disabled(menu.get_item_index(5)) and menu.is_item_disabled(menu.get_item_index(6)), "The Run menu lists both monitoring panel actions and stopping starts disabled")

func _missing_uv(f: UIFixture, uv: String) -> void:
	var c := f.context
	var w := f.workspace
	var window := f.application.settings_window
	await f.click(w.menu_bar.gateway_button)
	check(_launches.is_empty() and _opened.is_empty() and w.gateway_controller.state == GatewayController.State.IDLE and window.visible and window.current_category() == &"run"
		and _output(f).contains("uv path is not set") and _output_shown(f) and not w.menu_bar.gateway_button.disabled,
		"Without a uv path the button starts nothing, explains why in Output and opens the run settings")
	window.hide()
	check(c.settings.write(&"run", &"uv_path", "/nonexistent/sim-front/uv").is_empty(), "Store a uv path that no longer exists")
	await f.click(w.menu_bar.gateway_button)
	check(_launches.is_empty() and window.visible and window.current_category() == &"run" and _output(f).contains("File not found: /nonexistent/sim-front/uv")
		and not w.menu_bar.gateway_button.disabled, "A uv path that has disappeared is reported with the path and opens the run settings again")
	window.hide()
	check(c.set_setting(&"run", &"uv_path", uv).is_empty(), "Configure the real uv path")

func _launch(f: UIFixture, uv: String) -> void:
	var c := f.context
	var w := f.workspace
	var bar := w.menu_bar
	var menu := bar.run_menu
	var controller := w.gateway_controller
	await f.click(bar.gateway_button)
	var expected := PackedStringArray(["run", "--no-dev", "--locked", "--project", ProjectSettings.globalize_path("res://pysim"), "python", "-m", "pysim.gateway", "--sim-port", str(c.simulation_port), "--language", "en"])
	check(_launches.size() == 1 and _launches[0][0] == uv and _launches[0][1] == expected and controller.state == GatewayController.State.STARTING
		and bar.gateway_button.disabled and w.actions.is_enabled(&"gateway.stop") and _opened.is_empty() and _output(f).contains("Starting monitoring panel"),
		"Clicking starts one panel with the simulation port and active interface language and waits for its ready line")
	_stand_in.ready_line(c.simulation_port)
	await frames(3)
	check(controller.state == GatewayController.State.READY and _opened == ["http://127.0.0.1:8765/"] and controller.notice() == "Panel http://127.0.0.1:8765/ - See the panel for the external program port"
		and _output(f).contains("Monitoring panel started: panel http://127.0.0.1:8765/, simulation endpoint 127.0.0.1:%d; see the panel for the external program port." % c.simulation_port) and not bar.gateway_button.disabled,
		"The ready line opens its panel address in the browser; Output names the panel and simulation port and leaves the external port to the panel")
	await f.click(bar.gateway_button)
	check(_launches.size() == 1 and _opened.size() == 2 and controller.state == GatewayController.State.READY, "Clicking again only reopens the browser")
	var original := c.simulation_port
	check(c.set_setting(&"run", &"sim_port", _free_port()).is_empty() and _output(f).contains("still waiting at 127.0.0.1:%d" % original),
		"Changing the simulation port while the editor's panel runs warns that the panel keeps the old port")
	check(c.set_setting(&"run", &"sim_port", original).is_empty(), "Restore the simulation port")
	menu.position = Vector2i(300, 40)
	menu.popup()
	await f.menu_pick(menu, menu.get_item_index(6))
	check(_stand_in.terminations == 1 and controller.state == GatewayController.State.IDLE and _output(f).contains("Monitoring panel stopped")
		and not bar.gateway_button.disabled and menu.is_item_disabled(menu.get_item_index(6)), "Run menu 停止监控面板 terminates the process and restores the button")
	menu.popup()
	await f.menu_pick(menu, menu.get_item_index(5))
	check(_launches.size() == 2 and controller.state == GatewayController.State.STARTING, "The Run menu 监控面板 item triggers the same start action")
	_stand_in.exit_on_terminate = false
	w.actions.trigger(&"gateway.stop")
	check(controller.state == GatewayController.State.STOPPING and _stand_in.terminations == 1 and bar.gateway_button.disabled and not w.actions.is_enabled(&"gateway.stop"),
		"Stopping a start waits for the process to exit before either action is available")
	_stand_in.exit(0)
	await frames(3)
	check(controller.state == GatewayController.State.IDLE and not bar.gateway_button.disabled and _opened.size() == 2, "The exited start leaves the button ready without opening a page")

func _failures(f: UIFixture) -> void:
	var w := f.workspace
	var controller := w.gateway_controller
	var port := f.context.simulation_port
	var cases := [
		[func(process: FakeChildProcess) -> void: process.exit(1, "Cannot listen on 127.0.0.1:5578 (external program port): [Errno 48] address already in use\n"),
			"Monitoring panel failed to start: Cannot listen on 127.0.0.1:5578 (external program port): [Errno 48] address already in use (exit code 1)"],
		[func(process: FakeChildProcess) -> void: process.exit(1, "Cannot listen on 127.0.0.1:8765 (panel port): [Errno 48] address already in use\n"), "127.0.0.1:8765 (panel port)"],
		[func(process: FakeChildProcess) -> void: process.exit(2), "Monitoring panel failed to start: The panel provided no reason (exit code 2)"],
		[func(process: FakeChildProcess) -> void: process.print_line("not json"), "Monitoring panel failed to start: unrecognized ready message: not json"],
		[func(process: FakeChildProcess) -> void: process.ready_line(port, "file:///etc/hosts"), "unrecognized ready message"],
		[func(process: FakeChildProcess) -> void: process.ready_line(port + 1), "unrecognized ready message"],
	]
	var failed := PackedStringArray()
	for entry: Array in cases:
		_opened.clear()
		await f.click(w.menu_bar.gateway_button)
		entry[0].call(_stand_in)
		await frames(3)
		if controller.state != GatewayController.State.IDLE or not _opened.is_empty() or not _output(f).contains(entry[1]) or not _output_shown(f) \
				or w.menu_bar.gateway_button.disabled or f.application.settings_window.visible:
			failed.append(entry[1])
	check(failed.is_empty(), "Occupied ports, silent exits and unrecognised ready lines are reported, open no page and allow another try: " + str(failed))
	await _start(f)
	_stand_in.exit(1, "Traceback (most recent call last):\nRuntimeError: boom\n")
	await frames(3)
	check(controller.state == GatewayController.State.IDLE and _output(f).contains("Monitoring panel exited unexpectedly") and _output(f).contains("RuntimeError: boom")
		and _output(f).contains("exit code 1") and not w.menu_bar.gateway_button.disabled, "An exit after ready is reported with its stderr and the button can start again")
	_browser_result = ERR_CANT_OPEN
	await _start(f)
	check(controller.state == GatewayController.State.READY and _output(f).contains("Cannot open browser") and _output(f).contains("Visit http://127.0.0.1:8765/ manually"),
		"A browser failure keeps the panel running and gives the address")
	_browser_result = OK
	w.actions.trigger(&"gateway.stop")
	await frames(3)
	check(controller.state == GatewayController.State.IDLE, "Stop the stand-in after the browser failure")

## 运行 on a formatInput scene: dial first, start the editor's panel only when refused, then dial again.
func _run_flow(f: UIFixture, uv: String) -> void:
	var c := f.context
	var w := f.workspace
	var bar := w.menu_bar
	var controller := w.gateway_controller
	var sim := _free_port()
	c.simulation_port = sim
	var launches := _launches.size()
	_opened.clear()
	await f.click(bar.run_button)
	check(c.simulation != null and w.simulation_panel.connection_label.text == "Attaching to panel...", "运行 builds the kernel and dials the panel first")
	check(await _wait(func() -> bool: return controller.state == GatewayController.State.STARTING) and _launches.size() == launches + 1 and c.simulation != null,
		"A refused simulation port starts the editor's panel while the run keeps waiting")
	var panel := SimulationPanelFixture.new(self, Callable(), sim)
	_stand_in.ready_line(sim)
	var hello := await panel.accept()
	await frames(3)
	check(hello.type == "hello" and _opened == ["http://127.0.0.1:8765/"] and w.simulation_panel.connection_label.text == "Attached to panel - Waiting for start"
		and w.simulation_panel.gateway_label.text == "Panel http://127.0.0.1:8765/ - See the panel for the external program port", "Once ready the run attaches, the browser opens once and the run page shows the panel address")
	panel.send({"type": "start", "world_state": false})
	await panel.read()
	await frames(2)
	check(w.simulation_panel.connection_label.text.begins_with("Waiting for replies: \""), "The panel's start makes the editor wait for its reply")
	await f.click(bar.stop_button)
	check((await panel.read()).reason == "editor" and c.simulation == null and controller.state == GatewayController.State.READY, "Ending the run keeps the editor's panel running")
	panel.close()
	panel = SimulationPanelFixture.new(self, Callable(), sim)
	await f.click(bar.run_button)
	await panel.accept()
	check(c.simulation.attached or await _wait(func() -> bool: return c.simulation.link.accepted()), "A running panel is attached directly")
	check(_launches.size() == launches + 1 and _opened.size() == 1, "Attaching to an already running panel starts nothing and opens no browser")
	await f.click(bar.stop_button)
	panel.close()
	c.simulation_port = _free_port()
	var linked := c.active
	var plain := f.add_map("plain")
	await frames()
	await f.click(bar.run_button)
	check(c.simulation != null and c.simulation.link == null and not _output(f).contains("Stop it before using") and controller.state == GatewayController.State.READY and _launches.size() == launches + 1,
		"With the editor's panel on another simulation port, a map without formatInput still runs locally without a link")
	await f.click(bar.stop_button)
	c.activate(linked)
	w.project_controller.delete_map(plain)
	await frames()
	await f.click(bar.run_button)
	check(c.simulation == null and w.status_bar.msg_lbl.text.contains("Stop it before using") and _output(f).contains("Stop it before using"),
		"With the editor's panel on another simulation port, a formatInput run is refused until it is stopped")
	c.simulation_port = sim
	w.actions.trigger(&"gateway.stop")
	await frames(3)
	check(controller.state == GatewayController.State.IDLE, "Stop the stand-in panel")
	await f.click(bar.run_button)
	check(await _wait(func() -> bool: return controller.state == GatewayController.State.STARTING), "A refused run starts the panel again")
	_stand_in.exit(1, "Cannot listen on 127.0.0.1:8765 (panel port): [Errno 48] address already in use\n")
	check(await _wait(func() -> bool: return c.simulation == null) and _output(f).contains("Monitoring panel failed to start") and w.status_bar.msg_lbl.text.contains("Cannot run"),
		"A panel that fails to start refuses the run with both reasons")
	check(c.set_setting(&"run", &"uv_path", "").is_empty(), "Unset uv")
	await f.click(bar.run_button)
	check(await _wait(func() -> bool: return c.simulation == null) and f.application.settings_window.visible and _output(f).contains("uv path is not set") and w.status_bar.msg_lbl.text.contains("Cannot run"),
		"Without uv a refused run is refused and the run settings open")
	f.application.settings_window.hide()
	check(c.set_setting(&"run", &"uv_path", uv).is_empty(), "Restore uv")
	await f.click(bar.gateway_button)
	launches = _launches.size()
	await f.click(bar.run_button)
	for index in 10: await frames(1)
	check(c.simulation != null and controller.state == GatewayController.State.STARTING and _launches.size() == launches, "While the panel is still starting, 运行 waits for it instead of starting another")
	panel = SimulationPanelFixture.new(self, Callable(), sim)
	_stand_in.ready_line(sim)
	await panel.accept()
	check(c.simulation != null and await _wait(func() -> bool: return c.simulation.link.accepted()), "The waiting run attaches once the starting panel is ready")
	await f.click(bar.stop_button)
	panel.close()
	w.actions.trigger(&"gateway.stop")
	await frames(3)
	await f.click(bar.run_button)
	check(await _wait(func() -> bool: return controller.state == GatewayController.State.STARTING), "Another refused run starts the panel")
	await f.click(bar.stop_button)
	_stand_in.ready_line(sim)
	await frames(5)
	check(c.simulation == null and controller.state == GatewayController.State.READY, "Ending the run during panel startup cancels the attach; the started panel stays available")
	w.actions.trigger(&"gateway.stop")
	await frames(3)

func _project_close(f: UIFixture) -> void:
	var w := f.workspace
	check(w.project_controller.save(), "Save so closing the project needs no decision")
	await _start(f)
	var running := _stand_in
	w.actions.trigger(&"project.close")
	await frames()
	check(f.application.project_manager.visible and running.terminations == 1 and w.gateway_controller.state == GatewayController.State.IDLE
		and not w.actions.is_enabled(&"gateway.open"), "Closing the project stops the panel")
	f.application.project_manager.open_project(f.folder)
	await frames()
	check(f.context.active != null and w.actions.is_enabled(&"gateway.open"), "Reopening the project makes the button available again")

## A real uv panel on free ports; the editor attaches, is driven by the panel API, then by the example client.
func _real(f: UIFixture) -> Array:
	var c := f.context
	var w := f.workspace
	var controller := w.gateway_controller
	controller.spawn = ChildProcess.spawn
	var ports := [_free_port(), _free_port(), _free_port()]
	c.simulation_port = ports[0]
	controller.listen_port = ports[1]
	controller.panel_port = ports[2]
	controller.config_path = f.folder.path_join("gateway-test.json")
	_opened.clear()
	await f.click(w.menu_bar.run_button)
	var attached := await _wait(func() -> bool: return c.simulation != null and c.simulation.link.accepted())
	var panel := "http://127.0.0.1:%d/" % ports[2]
	check(attached and controller.state == GatewayController.State.READY and controller.panel_url == panel and _opened == [panel] and _panels(ports[0], ports[1], ports[2]).size() == 2,
		"运行 with nothing listening starts the real uv panel on free ports, opens it once and attaches: " + _output(f))
	if OS.get_name() == "macOS": check(not _listening(OS.get_process_id()).contains("LISTEN"), "The editor host listens on no port; only the panel does")
	var state := await _api(ports[2], "/api/state")
	check(state.status.sim != null and state.status.controls.start and state.status.mode == "manual" and state.status.sim_port == ports[0] and state.status.port == ports[1],
		"The panel reports the attached editor run and offers 开始")
	state = await _api(ports[2], "/api/control", {"type": "start", "world_state": true})
	check(await _wait(func() -> bool: return c.simulation.protocol.started and not c.simulation.protocol.pending.is_empty()), "The panel's 开始 starts the editor's first episode")
	state = await _api(ports[2], "/api/state")
	var choices := {}
	for agent: Dictionary in state.status.form.agents:
		choices[agent.character] = agent.actions.filter(func(action: Dictionary) -> bool: return action.enabled)[0].name
	await _api(ports[2], "/api/actions", {"actions": choices})
	check(await _wait(func() -> bool: return c.simulation.kernel.time > 0), "A manual answer from the panel advances the editor run")
	await _api(ports[2], "/api/control", {"type": "end"})
	check(await _wait(func() -> bool: return c.simulation == null), "The panel's 结束 ends the editor run")
	await _api(ports[2], "/api/mode", {"mode": "external"})
	await f.click(w.menu_bar.run_button)
	check(await _wait(func() -> bool: return c.simulation != null and c.simulation.link.accepted()) and _opened.size() == 1, "The next run attaches to the running panel without another browser page")
	var example := ChildProcess.spawn("python3", PackedStringArray([ProjectSettings.globalize_path("res://tools/sim_client_example.py"), "--editor", "--port", str(ports[1]), "--steps", "3", "--seed", "0"]))
	var output := PackedByteArray()
	var finished := await _wait(func() -> bool:
		output.append_array(example.read_output())
		example.read_errors()
		return not example.running())
	output.append_array(example.read_output())
	var text := output.get_string_from_utf8()
	check(finished and example.exit_code() == 0 and text.contains("connected:") and text.contains("episode 1: 3 decisions") and text.contains("closed") and c.simulation == null,
		"In external mode from the start, the unchanged example client (--editor, only the port changed) plays and ends one editor episode: " + text)
	w.actions.trigger(&"gateway.stop")
	var stopped := await _wait(func() -> bool: return controller.state == GatewayController.State.IDLE)
	check(stopped and _panels(ports[0], ports[1], ports[2]).is_empty() and _ports_free(ports), "停止监控面板 ends uv and its Python child and releases every panel port")
	await f.click(w.menu_bar.gateway_button)
	var ready := await _wait(func() -> bool: return controller.state != GatewayController.State.STARTING)
	check(ready and controller.state == GatewayController.State.READY and _panels(ports[0], ports[1], ports[2]).size() == 2, "The real panel can be started again for the exit check")
	return ports

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	_stub(f.workspace.gateway_controller)
	var uv := _uv()
	check(not uv.is_empty(), "uv is on PATH, as the default verification requires")
	await _entries(f)
	await _missing_uv(f, uv)
	await _launch(f, uv)
	await _failures(f)
	var errors := c.edit("Gateway fixture", func(tx: SceneTransaction) -> void:
		var id := tx.add_node("dynamicEntity", &"character").id
		tx.set_value(id, "position", Vector2i(2, 2))
		tx.set_value(id, "controller", "formatInput"))
	check(errors.is_empty(), "Add a formatInput role so 运行 attaches to the panel")
	await _run_flow(f, uv)
	await _project_close(f)
	var ports := await _real(f)
	# Freeing the application runs the same tree exit as quitting the editor.
	f.application.queue_free()
	await frames()
	check(_panels(ports[0], ports[1], ports[2]).is_empty() and _ports_free(ports), "Leaving the editor stops the real panel without leaving processes or ports behind")
	finish("Gateway launcher", " · " + ("native" if f.native else "headless"))
