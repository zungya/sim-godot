## Monitoring panel launcher: button and Run menu with a stand-in process and browser, every failure path,
## stopping, project close, then one real uv middleware on free ports with forwarding and exit cleanup.
extends VerifySuite

const NOTICE := "监控面板已启动：外部程序连 127.0.0.1:5578，面板 http://127.0.0.1:8765/"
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

## uv and its Python child both carry the full middleware command line.
func _middleware(godot: int, listen: int, panel: int) -> PackedStringArray:
	var output: Array = []
	OS.execute("pgrep", ["-f", "pysim.gateway --godot %d --listen %d --panel %d" % [godot, listen, panel]], output)
	return output[0].split("\n", false) if not output.is_empty() else PackedStringArray()

func _ports_free(ports: Array) -> bool:
	for port: int in ports:
		var server := TCPServer.new()
		if server.listen(port, "127.0.0.1") != OK: return false
		server.stop()
	return true

func _panel_connections(port: int) -> Array:
	var http := HTTPClient.new()
	if http.connect_to_host("127.0.0.1", port) != OK: return []
	while http.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
		http.poll()
		await frames(1)
	if http.request(HTTPClient.METHOD_GET, "/api/state", []) != OK: return []
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		await frames(1)
	var body := PackedByteArray()
	while http.get_status() == HTTPClient.STATUS_BODY:
		http.poll()
		body.append_array(http.read_response_body_chunk())
		await frames(1)
	var parsed := StrictJson.parse(body.get_string_from_utf8())
	return parsed.value.connections if parsed.ok and parsed.value is Dictionary and parsed.value.has("connections") else []

func _start(f: UIFixture) -> void:
	await f.click(f.workspace.menu_bar.gateway_button)
	_stand_in.ready_line()
	await frames(3)

func _entries(f: UIFixture) -> void:
	var bar := f.workspace.menu_bar
	var menu := bar.run_menu
	check(bar.gateway_button.get_index() == bar.stop_button.get_index() + 1 and bar.gateway_button.text == "监控面板" and not bar.gateway_button.disabled,
		"The 监控面板 button sits right after 运行 / 暂停 / 结束 and is available in a project")
	check(menu.get_item_text(menu.get_item_index(5)) == "监控面板" and menu.get_item_text(menu.get_item_index(6)) == "停止监控面板"
		and not menu.is_item_disabled(menu.get_item_index(5)) and menu.is_item_disabled(menu.get_item_index(6)), "The Run menu lists both monitoring panel actions and stopping starts disabled")

func _missing_uv(f: UIFixture, uv: String) -> void:
	var c := f.context
	var w := f.workspace
	var window := f.application.settings_window
	await f.click(w.menu_bar.gateway_button)
	check(_launches.is_empty() and _opened.is_empty() and w.gateway_controller.state == GatewayController.State.IDLE and window.visible and window.current_category() == &"run"
		and _output(f).contains("未设置 uv 路径") and _output_shown(f) and not w.menu_bar.gateway_button.disabled,
		"Without a uv path the button starts nothing, explains why in Output and opens the run settings")
	window.hide()
	check(c.settings.write(&"run", &"uv_path", "/nonexistent/sim-front/uv").is_empty(), "Store a uv path that no longer exists")
	await f.click(w.menu_bar.gateway_button)
	check(_launches.is_empty() and window.visible and window.current_category() == &"run" and _output(f).contains("文件不存在：/nonexistent/sim-front/uv")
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
	var expected := PackedStringArray(["run", "--project", ProjectSettings.globalize_path("res://pysim"), "python", "-m", "pysim.gateway",
		"--godot", str(c.simulation_port), "--listen", "5578", "--panel", "8765"])
	check(_launches.size() == 1 and _launches[0][0] == uv and _launches[0][1] == expected and controller.state == GatewayController.State.STARTING
		and bar.gateway_button.disabled and w.actions.is_enabled(&"gateway.stop") and _opened.is_empty() and _output(f).contains("正在启动监控面板中间件"),
		"Clicking starts one Godot-source middleware on the external port and waits for its ready line")
	_stand_in.ready_line()
	await frames(3)
	check(controller.state == GatewayController.State.READY and _opened == ["http://127.0.0.1:8765/"] and controller.notice() == NOTICE and _output(f).contains(NOTICE)
		and not bar.gateway_button.disabled, "The ready line opens its panel address in the browser and Output names both addresses")
	await f.click(bar.gateway_button)
	check(_launches.size() == 1 and _opened.size() == 2 and controller.state == GatewayController.State.READY, "Clicking again only reopens the browser")
	await f.click(bar.run_button)
	var label := w.simulation_panel.gateway_label
	check(c.simulation != null and label.is_visible_in_tree() and label.text == NOTICE, "The run page reminds external programs to connect through the middleware")
	var original := c.simulation_port
	await f.click(bar.stop_button)
	var moved := _free_port()
	check(c.set_setting(&"run", &"external_port", moved).is_empty() and _output(f).contains("仍转发到 127.0.0.1:%d" % original),
		"Changing the external port while the middleware runs warns that it still forwards to the old port")
	check(c.set_setting(&"run", &"external_port", original).is_empty(), "Restore the external port")
	menu.position = Vector2i(300, 40)
	menu.popup()
	await f.menu_pick(menu, menu.get_item_index(6))
	check(_stand_in.terminations == 1 and controller.state == GatewayController.State.IDLE and not label.visible and _output(f).contains("监控面板已停止")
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
	var cases := [
		[func(process: FakeChildProcess) -> void: process.exit(1, "无法监听 127.0.0.1:5578（外部端口）：[Errno 48] address already in use\n"),
			"监控面板启动失败：无法监听 127.0.0.1:5578（外部端口）：[Errno 48] address already in use（退出码 1）"],
		[func(process: FakeChildProcess) -> void: process.exit(1, "无法监听 127.0.0.1:8765（面板端口）：[Errno 48] address already in use\n"), "127.0.0.1:8765（面板端口）"],
		[func(process: FakeChildProcess) -> void: process.exit(2), "监控面板启动失败：中间件没有输出原因（退出码 2）"],
		[func(process: FakeChildProcess) -> void: process.print_line("not json"), "无法识别中间件的就绪信息：not json"],
		[func(process: FakeChildProcess) -> void: process.ready_line(5578, "file:///etc/hosts"), "无法识别中间件的就绪信息"],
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
	check(_stand_in.terminations == 1, "An unrecognised ready line stops the process it started")
	await _start(f)
	_stand_in.exit(1, "Traceback (most recent call last):\nRuntimeError: boom\n")
	await frames(3)
	check(controller.state == GatewayController.State.IDLE and _output(f).contains("监控面板中间件意外退出") and _output(f).contains("RuntimeError: boom")
		and _output(f).contains("退出码 1") and not w.simulation_panel.gateway_label.visible and not w.menu_bar.gateway_button.disabled,
		"An exit after ready is reported with its stderr and the button can start again")
	_browser_result = ERR_CANT_OPEN
	await _start(f)
	check(controller.state == GatewayController.State.READY and _output(f).contains("无法打开浏览器") and _output(f).contains("请手动访问 http://127.0.0.1:8765/"),
		"A browser failure keeps the middleware running and gives the address")
	_browser_result = OK
	w.actions.trigger(&"gateway.stop")
	await frames(3)
	check(controller.state == GatewayController.State.IDLE, "Stop the stand-in after the browser failure")

func _project_close(f: UIFixture) -> void:
	var w := f.workspace
	check(w.project_controller.save(), "Save so closing the project needs no decision")
	await _start(f)
	var running := _stand_in
	w.actions.trigger(&"project.close")
	await frames()
	check(f.application.project_manager.visible and running.terminations == 1 and w.gateway_controller.state == GatewayController.State.IDLE
		and not w.actions.is_enabled(&"gateway.open"), "Closing the project stops the middleware")
	f.application.project_manager.open_project(f.folder)
	await frames()
	check(f.context.active != null and w.actions.is_enabled(&"gateway.open"), "Reopening the project makes the button available again")

func _real(f: UIFixture) -> Array:
	var c := f.context
	var w := f.workspace
	var controller := w.gateway_controller
	controller.spawn = ChildProcess.spawn
	var ports := [_free_port(), _free_port(), _free_port()]
	c.simulation_port = ports[0]
	controller.listen_port = ports[1]
	controller.panel_port = ports[2]
	var errors := c.edit("Gateway fixture", func(tx: SceneTransaction) -> void:
		var id := tx.add_node("dynamicEntity", &"character").id
		tx.set_value(id, "position", Vector2i(2, 2))
		tx.set_value(id, "controller", "formatInput"))
	check(errors.is_empty(), "Add a formatInput role so the editor listens while running")
	_opened.clear()
	await f.click(w.menu_bar.gateway_button)
	var ready := await _wait(func() -> bool: return controller.state != GatewayController.State.STARTING)
	var panel := "http://127.0.0.1:%d/" % ports[2]
	check(ready and controller.state == GatewayController.State.READY and controller.external_port == ports[1] and controller.panel_url == panel and _opened == [panel]
		and _middleware(ports[0], ports[1], ports[2]).size() == 2, "The real uv middleware starts on free ports, reports ready and the panel address goes to the browser: " + _output(f))
	await f.click(w.menu_bar.run_button)
	var client := SimulationClientFixture.new(self)
	await client.connect_to(ports[1])
	var hello := await client.read()
	check(hello.type == "hello" and hello.scene == SceneExport.encode(c.active.document) and c.simulation.network_status().contains("已连接"),
		"An external client on the middleware port reaches the running editor through the Godot source")
	var recorded := false
	var deadline := Time.get_ticks_msec() + 10000
	while not recorded and Time.get_ticks_msec() < deadline:
		for connection: Dictionary in await _panel_connections(ports[2]):
			recorded = recorded or (connection.source.kind == "godot" and connection.source.port == ports[0] and connection.protocol == str(hello.version))
		await frames(5)
	check(recorded, "The panel API shows the forwarded session with its Godot source")
	client.close()
	await f.click(w.menu_bar.stop_button)
	w.actions.trigger(&"gateway.stop")
	var stopped := await _wait(func() -> bool: return controller.state == GatewayController.State.IDLE)
	check(stopped and _middleware(ports[0], ports[1], ports[2]).is_empty() and _ports_free([ports[1], ports[2]]) and _output(f).contains("监控面板已停止"),
		"停止监控面板 ends uv and its Python child and releases both middleware ports")
	await f.click(w.menu_bar.gateway_button)
	ready = await _wait(func() -> bool: return controller.state != GatewayController.State.STARTING)
	check(ready and controller.state == GatewayController.State.READY and _middleware(ports[0], ports[1], ports[2]).size() == 2, "The real middleware can be started again for the exit check")
	return ports

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	c.settings.path = temp_dir("gateway_settings").path_join("settings.cfg")
	c.load_settings()
	_stub(f.workspace.gateway_controller)
	var uv := _uv()
	check(not uv.is_empty(), "uv is on PATH, as the default verification requires")
	await _entries(f)
	await _missing_uv(f, uv)
	await _launch(f, uv)
	await _failures(f)
	await _project_close(f)
	var ports := await _real(f)
	# Freeing the application runs the same tree exit as quitting the editor.
	f.application.queue_free()
	await frames()
	check(_middleware(ports[0], ports[1], ports[2]).is_empty() and _ports_free([ports[1], ports[2]]), "Leaving the editor stops the real middleware without leaving processes or ports behind")
	finish("Gateway launcher", " · " + ("native" if f.native else "headless"))
