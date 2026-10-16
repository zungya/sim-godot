extends VerifySuite

func _init() -> void: call_deferred("_run")

func _sample(f: UIFixture, image: Image, cell: Vector2i) -> Color:
	var view := f.workspace.map_view
	var point := f.cell_point(view, cell)
	return image.get_pixelv(Vector2i(root.get_final_transform() * point))

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	c.simulation_port = 0
	var actor := f.add_node(&"character")
	c.edit("Place first actor", func(tx: SceneTransaction) -> void: tx.set_value(actor, "position", Vector2i(10, 10)))
	var external := f.add_node(&"character")
	c.edit("Behavior UI scenario", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "position", Vector2i(10, 10))
		tx.set_value(actor, "quota", 2)
		BehaviorFixture.assign(tx, actor)
		tx.set_value(actor, "route", [{"cell": Vector2i(10, 10), "wait": 0}, {"cell": Vector2i(13, 10), "wait": 0}])
		tx.set_value(external, "position", Vector2i(20, 10))
		tx.set_value(external, "controller", "formatInput")
		tx.set_value(external, "actions", [{"name": "wait", "quota": 8}]))
	check(w.project_controller.save(), "Behavior UI fixture saves a real initial project")
	var baseline := SceneExport.text(c.active.document)
	var history := c.active.history.state_id()
	var fingerprint := ProjectStorage.fingerprint(f.folder)
	var view := w.map_view
	var state := view.capture_view()
	state.zoom = 3.0
	state.fit = false
	state.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(11.5, 10.5) * view.document.cell_px() * state.zoom
	view.restore_view(state)
	await f.click(w.menu_bar.run_button)
	var client := SimulationClientFixture.new(self)
	await client.connect_to(c.simulation.server.port())
	check((await client.read()).controlled == [external], "Editor TCP controls only formatInput; behavior decisions remain in the kernel")
	client.send({"type": "start", "world_state": true})
	check((await client.read()).time == 0 and c.simulation.current_actor().is_empty(), "Behavior actor needs no UI decision and waits for the external batch")
	await frames(4)
	var before_image: Image = root.get_texture().get_image() if f.native else null
	client.send({"type": "actions", "actions": {external: "wait"}})
	var start := Time.get_ticks_msec()
	while c.simulation.kernel.properties(actor).position == Vector2i(10, 10) and Time.get_ticks_msec() - start < 3000: await frames(1)
	await f.click(w.menu_bar.pause_button)
	await frames(3)
	var position: Vector2i = c.simulation.kernel.properties(actor).position
	check(c.simulation.paused and position != Vector2i(10, 10) and c.simulation.kernel.time < 480 and view.scene.marker_at(position, actor).node_id == actor and view.scene.marker_at(Vector2i(10, 10), actor).is_empty(), "Realtime behavior moves the canvas marker while an external intention is executing")
	if f.native:
		var after_image := root.get_texture().get_image()
		var old_before := _sample(f, before_image, Vector2i(10, 10))
		var old_after := _sample(f, after_image, Vector2i(10, 10))
		var new_before := _sample(f, before_image, position)
		var new_after := _sample(f, after_image, position)
		check(new_after.r > new_before.r + 0.15 and old_after.r < old_before.r - 0.15, "Native canvas pixels move from the initial cell to the behavior actor's runtime cell: %s -> %s; %s -> %s" % [old_before, old_after, new_before, new_after])
	var paused := c.simulation.kernel.time
	await frames(12)
	check(c.simulation.kernel.time == paused, "Pause freezes autonomous behavior as well as the shared timeline")
	await f.click(w.menu_bar.run_button)
	var request := await client.read()
	check(request.time == 480 and request.world.events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == actor and event.action == "right") and request.world.events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == actor and event.action == "left"), "Editor external protocol includes paced autonomous patrol actions in its world stream")
	check(not w.viewport_workspace.output_panel.output_label.get_parsed_text().contains("本阶段原地等待") and SceneExport.text(c.active.document) == baseline and c.active.history.state_id() == history and ProjectStorage.fingerprint(f.folder) == fingerprint, "Behavior execution has no placeholder notice and preserves editor model, history and files")
	client.send({"type": "reset"})
	request = await client.read()
	check(request.episode == 2 and request.time == 0 and c.simulation.kernel.properties(actor).position == Vector2i(10, 10), "Editor protocol reset rebuilds behavior from its original position")
	await f.click(w.menu_bar.stop_button)
	check(c.simulation == null and view.scene.marker_at(Vector2i(10, 10), actor).node_id == actor and SceneExport.text(c.active.document) == baseline, "Ending behavior execution restores the editable initial canvas")
	client.close()
	await f.finish("Behavior UI")
