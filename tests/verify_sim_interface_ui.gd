extends VerifySuite

func _init() -> void: call_deferred("_run")

func _free_port() -> int:
	var tcp := TCPServer.new()
	assert(tcp.listen(0, "127.0.0.1") == OK)
	var port := tcp.get_local_port()
	tcp.stop()
	return port

func _baseline(f: UIFixture) -> Array:
	var s := f.context.active
	return [f.snapshot(s.document), s.history.state_id(), s.saved_state, s.files.duplicate(), s.disk_texts.duplicate(), ProjectStorage.fingerprint(f.folder)]

## The test plays the panel: Run dials it, the fixture accepts and checks the editor's hello.
func _attach(f: UIFixture) -> SimulationPanelFixture:
	var panel := SimulationPanelFixture.new(self)
	f.context.simulation_port = panel.port
	await f.click(f.workspace.menu_bar.run_button)
	var hello := await panel.accept()
	check(hello.protocol == "sim-protocol" and hello.controlled == ["character_2", "character_3"] and hello.scene == SceneExport.encode(f.context.active.document), "Editor hello over the panel link matches the CLI protocol and exports the complete initial scene")
	await frames(3)
	return panel

## Run, accept and start the first episode; returns the panel with the first request already read.
func _started(f: UIFixture) -> SimulationPanelFixture:
	var panel := await _attach(f)
	panel.send({"type": "start", "world_state": true})
	await panel.read()
	return panel

func _ended_by_editor(f: UIFixture, panel: SimulationPanelFixture) -> bool:
	for index in 10:
		await panel.pump()
		if panel.closed_by_simulation(): break
	return f.context.simulation == null and panel.closed_by_simulation()

func _settings(f: UIFixture) -> void:
	var c := f.context
	check(c.simulation_port == 5577, "Absent local settings use the default simulation port")
	var menu := f.workspace.menu_bar.run_menu
	menu.position = Vector2i(300, 150)
	menu.popup()
	await f.menu_pick(menu, menu.get_item_index(4))
	var window := f.application.settings_window
	var row := window.row(&"run", &"sim_port")
	check(window.visible and window.current_category() == &"run" and row.get_node("Title").text == "Simulation port" and row.port_edit.text == "5577", "Actual Run menu opens the run settings with the simulation port")
	var port := _free_port()
	await f.type_text(row.port_edit, str(port), true)
	window.hide()
	check(c.simulation_port == port and c.settings.value(&"run", &"sim_port") == port, "The simulation port is committed to the isolated machine-local settings")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	await _settings(f)
	var first := c.active
	f.add_map("other")
	c.activate(first)
	var errors := c.edit("Mixed controller fixture", func(tx: SceneTransaction) -> void:
		for index in 3:
			var id := tx.add_node("dynamicEntity", &"character").id
			tx.set_value(id, "position", Vector2i(10 + 4 * index, 10))
			tx.set_value(id, "quota", 2)
			tx.set_value(id, "controller", "directInput" if index == 0 else "formatInput")
			tx.set_value(id, "actions", [{"name": "left", "quota": 4}, {"name": "right", "quota": 4}, {"name": "wait", "quota": 4}])
		tx.set_value("character", "action_priority", 3)
		tx.set_value("character_2", "action_priority", 1)
		tx.set_value("character_3", "action_priority", 2))
	check(errors.is_empty() and w.project_controller.save(), "Mixed scenario is validated and saved")
	var baseline := _baseline(f)
	var panel := SimulationPanelFixture.new(self)
	c.simulation_port = panel.port
	await f.click(w.menu_bar.run_button)
	check(c.simulation != null and c.simulation.current_actor() == "character" and w.simulation_panel.connection_label.text == "Attaching to panel..." and not c.setting_lock(&"run", &"sim_port").is_empty(), "Run builds the kernel, dials the panel and locks the simulation port before the panel answers")
	var hello := await panel.accept()
	await frames(3)
	check(hello.controlled == ["character_2", "character_3"] and w.simulation_panel.connection_label.text == "Attached to panel - Waiting for start" and w.simulation_panel.gateway_label.is_visible_in_tree() and w.simulation_panel.gateway_label.text.contains("See the panel for the external program port") and c.simulation.kernel.time == 0, "The accepted run stops at tick 0 waiting for the panel to start it")
	await f.click(w.simulation_panel.action_button("right"))
	await frames(15)
	check(c.simulation.kernel.time == 0 and c.simulation.current_actor().is_empty(), "A submitted UI intention cannot advance time before the panel starts the episode")
	panel.send({"type": "start", "world_state": true})
	var request := await panel.read()
	await frames(2)
	check(request.time == 0 and request.agents.map(func(a: Dictionary) -> String: return a.character) == ["character_2", "character_3"] and w.simulation_panel.connection_label.text.begins_with("Waiting for replies: \"") and c.selected_id() == "character_2", "The panel's start yields the Priority-sorted external batch, sent once, and highlights the waiting role")
	panel.send({"type": "actions", "actions": {"character_2": "left"}})
	check((await panel.read()).code == "missing_actions" and c.simulation.kernel.time == 0, "Editor rejects partial external batches without advancing")
	panel.send({"type": "actions", "actions": {"character_3": "wait", "character_2": "left"}})
	request = await panel.read()
	check(request.time == 120 and request.agents[0].elapsed == 120 and c.simulation.kernel.properties("character").position == Vector2i(11, 10) and c.simulation.kernel.properties("character_2").position == Vector2i(13, 10) and c.simulation.current_actor() == "character", "Both sources complete on the shared paced timeline and request again")
	await f.click(w.menu_bar.pause_button)
	panel.send({"type": "actions", "actions": {"character_2": "wait", "character_3": "wait"}})
	check((await panel.read()).code == "not_waiting" and c.simulation.paused and c.simulation.kernel.time == 120 and w.simulation_panel.action_button("wait").disabled, "Pause rejects external and UI intentions, retaining the pending request")
	panel.send({"type": "observe", "characters": ["character"]})
	check((await panel.read()).agents[0].observation.time == 120, "Read-only observation remains available while paused")
	await f.click(w.menu_bar.run_button)
	panel.send({"type": "actions", "actions": {"character_2": "wait", "character_3": "wait"}})
	await panel.pump()
	await frames(15)
	check(c.simulation.kernel.time == 120 and c.simulation.current_actor() == "character" and c.simulation.protocol.pending.is_empty(), "External-first submission waits for the directInput role")
	await f.click(w.simulation_panel.action_button("wait"))
	request = await panel.read()
	check(request.time == 240 and request.episode == 1 and _baseline(f) == baseline, "A second mixed decision preserves scene, history, save point and disk")
	await f.click(w.simulation_panel.action_button("wait"))
	panel.send({"type": "actions", "actions": {"character_2": "wait", "character_3": "wait"}})
	await panel.pump()
	await frames(3)
	panel.close()
	await frames(8)
	check(c.simulation == null and w.status_bar.msg_lbl.text.contains("Simulation ended") and w.viewport_workspace.output_panel.output_label.get_parsed_text().contains("The panel connection was closed.") and _baseline(f) == baseline, "Losing the panel link mid-run ends the run with its reason; nothing pauses, reconnects or resends")
	panel = await _started(f)
	await f.click(w.menu_bar.pause_button)
	panel.send({"type": "reset"})
	var reset := await panel.read()
	check(reset.episode == 2 and reset.time == 0 and reset.agents[0].elapsed == 0 and not c.simulation.paused and c.simulation.kernel.properties("character").position == Vector2i(10, 10) and c.selected_id() == "character", "Panel reset while paused restores the initial world, UI role and episode")
	panel.send_text(SimulationProtocol.encode({"type": "end"}) + SimulationProtocol.encode({"type": "reset"}))
	check((await panel.read()).reason == "client", "End is acknowledged")
	check(await _ended_by_editor(f, panel) and _baseline(f) == baseline, "End returns the editor to editing and closes the link")
	panel.close()
	panel = await _started(f)
	panel.send({"type": "close"})
	check((await panel.read()).reason == "client", "Close sends ended")
	check(await _ended_by_editor(f, panel), "Close ends the editor run without closing the editor")
	panel.close()
	panel = await _started(f)
	await f.click(w.menu_bar.stop_button)
	check((await panel.read()).reason == "editor" and await _ended_by_editor(f, panel), "The real End button sends ended(editor) before closing the link")
	panel.close()
	c.edit("External-only fixture", func(tx: SceneTransaction) -> void: BehaviorFixture.assign(tx, "character"))
	panel = await _started(f)
	check(c.simulation.current_actor().is_empty() and c.selected_id() == "character_2" and w.simulation_panel.action_button("wait").disabled, "External-only runtime shows the remote role without offering local input")
	var started_at := Time.get_ticks_msec()
	panel.send({"type": "actions", "actions": {"character_2": "wait", "character_3": "wait"}})
	request = await panel.read()
	var duration := Time.get_ticks_msec() - started_at
	check(request.time == 120 and duration >= 350 and duration < 2000, "External-only runtime is paced at four ticks per second rather than the unlimited CLI rate")
	await f.click(w.menu_bar.stop_button)
	check((await panel.read()).reason == "editor", "External-only runtime can be ended from the editor")
	panel.close()
	var busy := SimulationPanelFixture.new(self)
	c.simulation_port = busy.port
	await f.click(w.menu_bar.run_button)
	await busy.accept("busy")
	await frames(5)
	check(c.simulation == null and w.status_bar.msg_lbl.text.contains("Cannot run") and w.status_bar.msg_lbl.text.contains("A simulation is already attached to the panel."), "A busy panel refuses the run with the panel's reason")
	busy.close()
	panel = await _started(f)
	var tabs := w.viewport_workspace.map_tabs
	await f.pointer(tabs.get_global_rect().position + tabs.get_tab_rect(1).get_center())
	check((await panel.read()).reason == "editor" and c.active != first and c.simulation == null, "Real map switching sends ended before replacing the active scene")
	panel.close()
	c.activate(first)
	panel = await _started(f)
	c.close_project()
	check((await panel.read()).reason == "editor" and c.active == null and c.simulation == null, "Project close sends ended and clears the simulation")
	panel.close()
	await f.finish("Simulation editor interface")
