extends VerifySuite

func _init() -> void: call_deferred("_run")

func _choose(f: UIFixture, field: String, index: int) -> void:
	await f.type_text(f.workspace.inspector.filter_edit, field)
	var options := f.workspace.inspector.row_for(field).options
	await f.click(options)
	await f.menu_pick(options.get_popup(), index)

func _settings(f: UIFixture) -> void:
	var c := f.context
	var panel := f.workspace.inspector
	await f.tree_click("map")
	await f.type_text(panel.filter_edit, "")
	check(panel.row_for("interaction_rule").visible and not panel.row_for("capture_catcher").visible and not panel.row_for("fps_health").visible, "Default Map shows only the common rule selector")
	await _choose(f, "interaction_rule", 2)
	for row in [["fps_health", "7"], ["fps_attack_quota", "3"], ["fps_attack_damage", "2"]]:
		await f.type_text(panel.filter_edit, row[0])
		await f.type_text(panel.row_for(row[0]).integer_edit, row[1], true)
	check(SceneExport.encode(c.active.document).rule == {"type": "fps", "health": 7, "attack_quota": 3, "attack_damage": 2}, "Real Map forms configure the selected fps rule")
	for text in ["1.0", "101", "0", "bad"]:
		var node := c.selected_node()
		var history := c.active.history.state_id()
		await f.type_text(panel.row_for("fps_attack_damage").integer_edit, text, true)
		check(is_same(node, c.selected_node()) and c.active.history.state_id() == history and panel.row_for("fps_attack_damage").integer_edit.text == "2", "Strict rule integer input restores model/display/history: " + text)
	await _choose(f, "interaction_rule", 1)
	await _choose(f, "capture_catcher", 1)
	await f.type_text(panel.filter_edit, "fps")
	check(not panel.row_for("fps_health").visible and not panel.row_for("fps_attack_damage").get_parent().get_parent().visible and SceneExport.encode(c.active.document).rule == {"type": "capture", "catcher": "blue"}, "Filtering cannot expose dormant settings and capture exports only its own settings")
	await _choose(f, "interaction_rule", 0)
	check(c.selected_node().props.fps_health == 7 and c.selected_node().props.capture_catcher == "blue" and SceneExport.encode(c.active.document).rule == {"type": "none"}, "Switching to no rule retains dormant settings in the model and omits them from export")
	await _choose(f, "interaction_rule", 2)
	c.undo()
	var restored: bool = c.selected_node().props.interaction_rule == "none"
	c.redo()
	await f.type_text(panel.filter_edit, "fps")
	check(restored and panel.row_for("fps_health").integer_edit.text == "7" and panel.row_for("fps_attack_quota").integer_edit.text == "3" and panel.row_for("fps_attack_damage").integer_edit.text == "2", "One undo restores the rule selection and switching back restores prior settings")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		check(panel.get_combined_minimum_size().x <= panel.size.x, "Rule groups and strict input controls fit the window: " + str(dimensions))

func _sample(f: UIFixture, cell: Vector2i) -> Color:
	return root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(f.workspace.map_view, cell)))

func _fps(f: UIFixture) -> Array[String]:
	var c := f.context
	var w := f.workspace
	var first := f.add_node(&"character")
	c.edit("First position", func(tx: SceneTransaction) -> void: tx.set_value(first, "position", Vector2i(10, 10)))
	var second := f.add_node(&"character")
	c.edit("Combat fixture", func(tx: SceneTransaction) -> void:
		tx.set_value("map", "fps_health", 1)
		tx.set_value("map", "fps_attack_quota", 1)
		tx.set_value("map", "fps_attack_damage", 1)
		tx.set_value(second, "position", Vector2i(13, 10))
		tx.set_value(second, "faction", "blue")
		tx.set_value(second, "color", Color(0.2, 0.5, 1))
		tx.set_value(second, "route", [{"cell": Vector2i(13, 10), "wait": 0}, {"cell": Vector2i(14, 10), "wait": 0}])
		tx.set_value(second, "actions", [{"name": "wait", "quota": 4}])
		tx.set_value(first, "facing", "right")
		tx.set_value(second, "facing", "left"))
	check(w.project_controller.save(), "Rule settings and actors save through normal project IO")
	var loaded := ProjectStorage.load_project(f.folder).scenes[0].document
	check(loaded.node("map").props.fps_health == 1 and loaded.node("map").props.capture_catcher == "blue", "Project IO retains selected and dormant rule settings")
	var baseline := f.snapshot(c.active.document)
	var history := c.active.history.state_id()
	var disk := ProjectStorage.fingerprint(f.folder)
	await f.click(w.menu_bar.run_button)
	check(w.simulation_panel.action_button("attack").visible and not w.simulation_panel.action_button("attack").disabled and c.simulation.current_actor() == first, "A directInput fps actor can choose the shared attack button")
	await frames(4)
	var before := _sample(f, Vector2i(13, 10)) if f.native else Color.BLACK
	await f.click(w.simulation_panel.action_button("attack"))
	await f.click(w.simulation_panel.action_button("wait"))
	var start := Time.get_ticks_msec()
	while c.simulation.kernel.exists(second) and Time.get_ticks_msec() - start < 3000: await frames(1)
	check(not c.simulation.kernel.exists(second) and c.simulation.kernel.time == 60 and c.simulation.current_actor() == first and not c.simulation.kernel.external_eliminated(), "A lethal attack eliminates the target and cancels its unfinished action while a purely local run stays open")
	c.select(second)
	await frames(4)
	check(w.map_view.scene.marker_at(Vector2i(13, 10), second).is_empty() and w.map_view.scene.vision_cells().is_empty() and w.map_view.scene.route_entries().is_empty(), "An eliminated selected actor has no canvas marker, vision or route")
	if f.native:
		var after := _sample(f, Vector2i(13, 10))
		check(before.b > after.b + 0.15, "Native pixels erase the eliminated actor at its last position: %s -> %s" % [before, after])
	var text := w.viewport_workspace.output_panel.output_label.get_parsed_text()
	check(text.contains("Attack") and text.contains("health 1 -> 0") and text.contains("is eliminated"), "Output records attack damage and health elimination")
	await f.click(w.menu_bar.stop_button)
	check(f.snapshot(c.active.document) == baseline and c.active.history.state_id() == history and ProjectStorage.fingerprint(f.folder) == disk and not w.map_view.scene.marker_at(Vector2i(13, 10), second).is_empty(), "Stopping restores the editable initial actors without changing model, history or disk")
	return [first, second]

func _capture(f: UIFixture, actors: Array[String]) -> void:
	var c := f.context
	var w := f.workspace
	await f.tree_click("map")
	await _choose(f, "interaction_rule", 1)
	await _choose(f, "capture_catcher", 0)
	c.edit("Capture fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(actors[1], "position", Vector2i(11, 10))
		BehaviorFixture.assign(tx, actors[0]))
	c.select(actors[1])
	await _choose(f, "controller", 1)
	check(w.project_controller.save(), "Capture/autonomous guard fixture saves normally")
	var baseline := f.snapshot(c.active.document)
	var history := c.active.history.state_id()
	var disk := ProjectStorage.fingerprint(f.folder)
	var client := SimulationPanelFixture.new(self)
	c.simulation_port = client.port
	await f.click(w.menu_bar.run_button)
	check((await client.accept()).version == 5, "Editor rule host advertises the same v5 protocol over the panel link")
	client.send({"type": "start", "world_state": true})
	await client.read()
	client.send({"type": "actions", "actions": {actors[1]: "wait"}})
	var ended := await client.read()
	check(ended.reason == "eliminated" and ended.time == 60 and ended.world.events.any(func(row: Dictionary) -> bool: return row.kind == "eliminated" and row.actor == actors[1]), "Editor sends terminal capture events when its last formatInput actor is eliminated")
	await frames(4)
	check(c.simulation == null and f.snapshot(c.active.document) == baseline and c.active.history.state_id() == history and ProjectStorage.fingerprint(f.folder) == disk, "Automatic editor end restores initial data and leaves model/history/files untouched")
	var text := w.viewport_workspace.output_panel.output_label.get_parsed_text()
	check(text.contains("captured") and text.contains("is eliminated"), "The terminal capture/elimination logs reach Output before automatic teardown")
	client.close()

func _disk_defaults(f: UIFixture) -> void:
	var c := f.context
	var encoded := NodeCodec.encode(c.active.document.node("map"))
	for field in ["interaction_rule", "capture_catcher", "fps_health", "fps_attack_quota", "fps_attack_damage"]: encoded.properties.erase(field)
	f.write(f.folder.path_join(c.active.files.map), NodeCodec.write(encoded))
	f.workspace.project_controller.open(f.folder)
	var warnings := c.diagnostics.for_scene(c.active.uid).filter(func(issue: Diagnostic) -> bool: return issue.code == "PROPERTY_DEFAULTED")
	check(c.is_project_dirty() and warnings.size() == 5 and c.active.document.node("map").props.interaction_rule == "none" and c.active.document.node("map").props.fps_health == 4, "Opening a v9 project missing the five new Map settings fills defaults, reports warnings and marks it modified")
	check(f.workspace.project_controller.save() and not c.is_project_dirty(), "Saving a default-filled project normalizes its node text and clears its dirty state")
	var files := c.active.files.duplicate()
	var texts := c.active.disk_texts.duplicate()
	check(f.workspace.project_controller.save() and c.active.files == files and c.active.disk_texts == texts, "A second save of normalized Map settings reuses byte-identical node files")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	await _settings(f)
	var actors := await _fps(f)
	await _capture(f, actors)
	await _disk_defaults(f)
	await f.finish("Interaction rules UI")
