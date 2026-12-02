extends VerifySuite

func _init() -> void: call_deferred("_run")

func _choose(f: UIFixture, field: String, index: int) -> void:
	await f.type_text(f.workspace.inspector.filter_edit, field)
	var options := f.workspace.inspector.row_for(field).options
	await f.click(options)
	await f.menu_pick(options.get_popup(), index)

func _actions(f: UIFixture) -> ActionListEditor:
	return f.workspace.inspector.row_for("actions").actions_editor

func _settings(f: UIFixture, actors: Array[String]) -> void:
	var c := f.context
	var inspector := f.workspace.inspector
	await f.tree_click("map")
	await _choose(f, "interaction_rule", 2)
	for setting in [["fps_attack_quota", "3"], ["fps_attack_damage", "2"]]:
		await f.type_text(inspector.filter_edit, setting[0])
		await f.type_text(inspector.row_for(setting[0]).integer_edit, setting[1], true)
	await f.tree_click(actors[0])
	await f.type_text(inspector.filter_edit, "actions")
	var editor := _actions(f)
	var rows := editor.get_node("Rows")
	check(editor.attack_row.is_visible_in_tree() and editor.attack_values.text == "3 quota · 2 health" and editor.attack_row.get_index() == rows.get_index() + 1, "Actor Action appends the shared attack cost and damage after its standard actions")
	var before := f.snapshot(c.active.document)
	var history := c.active.history.state_id()
	await f.click(editor.attack_values)
	f.key(KEY_NONE, 57)
	f.key(KEY_BACKSPACE)
	await frames()
	check(f.snapshot(c.active.document) == before and c.active.history.state_id() == history and editor.attack_values.text == "3 quota · 2 health", "The shared attack row has no editable quota or remove control and real keys cannot change the model")
	await f.click(editor.add_button)
	var available := PackedStringArray()
	for index in editor.menu.item_count: available.append(editor.menu.get_item_metadata(index))
	check(available == PackedStringArray(["pick", "destroy", "jump"]), "Attack is never an addable standard action")
	await f.menu_pick(editor.menu, 0)
	check(c.selected_node().props.actions.back().name == "pick" and editor.attack_row.visible, "Adding a standard action keeps the shared attack row separate")
	var quota: LineEdit = rows.get_child(0).get_node("Quota")
	await f.type_text(quota, "2", true)
	check(c.selected_node().props.actions[0].quota == 2 and editor.attack_values.text == "3 quota · 2 health", "Editing a standard cost does not change the shared attack definition")
	await f.type_text(quota, "3")
	# A Map edit from another view must refresh the already-bound actor, without reselecting it.
	check(c.edit("Shared attack settings", func(tx: SceneTransaction) -> void:
		tx.set_value("map", "fps_attack_quota", 5)
		tx.set_value("map", "fps_attack_damage", 4)).is_empty(), "Map settings can change while the actor Inspector stays selected")
	check(_actions(f) == editor and c.selected_id() == actors[0] and editor.attack_values.text == "5 quota · 4 health" and quota.text == "3" and quota.has_focus() and c.selected_node().props.actions[0].quota == 2, "An open actor Inspector immediately follows Map edits without overwriting pending standard action input")
	c.undo()
	check(editor.attack_values.text == "3 quota · 2 health" and quota.text == "3", "One undo restores both shared attack values without losing pending standard input")
	c.redo()
	check(editor.attack_values.text == "5 quota · 4 health", "Redo refreshes the same shared row")
	f.key(KEY_ENTER)
	await frames()
	check(c.selected_node().props.actions[0].quota == 3, "Pending standard input still submits normally after shared settings refresh")
	for rule in ["none", "capture"]:
		c.edit("Switch shared rule", func(tx: SceneTransaction) -> void: tx.set_value("map", "interaction_rule", rule))
		check(not editor.attack_row.visible, "The open actor Inspector hides attack for rule " + rule)
		c.undo()
		check(editor.attack_row.visible and editor.attack_values.text == "5 quota · 4 health", "One undo restores fps and its dormant attack values after " + rule)
	await f.tree_click(actors[1])
	check(_actions(f).attack_values.text == "5 quota · 4 health" and _actions(f).attack_row.is_visible_in_tree(), "Every actor shares the Map attack settings")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		await f.click(_actions(f).attack_values)
		check(inspector.get_combined_minimum_size().x <= inspector.size.x and _actions(f).get_global_rect().encloses(_actions(f).attack_values.get_global_rect()), "The readonly attack row fits and is reachable at " + str(dimensions))
	check(f.workspace.project_controller.save(), "Shared settings and standard actions save normally")
	var loaded := ProjectStorage.load_project(f.folder).scenes[0].document
	for actor in actors:
		check(loaded.node(actor).props.actions.all(func(action: Dictionary) -> bool: return action.name != "attack") and loaded.node(actor).props.actions == c.active.document.node(actor).props.actions, "Readonly attack never enters saved actor actions: " + actor)

func _health_pixels(label: Label) -> PackedByteArray:
	var area: Rect2 = root.get_final_transform() * label.get_global_rect()
	return root.get_texture().get_image().get_region(Rect2i(area)).get_data()

func _until(f: UIFixture, time: int) -> void:
	var start := Time.get_ticks_msec()
	while f.context.simulation.kernel.time < time and Time.get_ticks_msec() - start < 3000: await frames(1)
	check(f.context.simulation.kernel.time == time and not f.context.simulation.current_actor().is_empty(), "Realtime run settles at the expected input boundary: " + str(time))
	await frames(4)

func _fps(f: UIFixture, actors: Array[String]) -> void:
	var c := f.context
	var w := f.workspace
	var panel := w.simulation_panel
	c.edit("FPS health fixture", func(tx: SceneTransaction) -> void:
		tx.set_value("map", "fps_attack_quota", 1)
		tx.set_value("map", "fps_attack_damage", 2)
		tx.set_value(actors[0], "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		tx.set_value(actors[1], "actions", [{"name": "wait", "quota": 1}]))
	check(w.project_controller.save(), "Save the runtime health fixture")
	var baseline := f.snapshot(c.active.document)
	var history := c.active.history.state_id()
	var disk := ProjectStorage.fingerprint(f.folder)
	await f.click(w.menu_bar.run_button)
	check(panel.health_label.visible and panel.health_label.text == "health: 4" and panel.presence_label.text == "Present", "The current fps input actor starts with Map health and presence")
	await f.tree_click(actors[1])
	check(panel.actor_label.text.contains(c.active.document.node(actors[1]).props.name) and panel.health_label.text == "health: 4" and panel.action_button("wait").disabled, "Selecting another actor displays its own health and disables another actor's input")
	await f.click(panel.action_button("wait"))
	check(c.simulation.current_actor() == actors[0] and c.simulation.kernel.time == 0, "Inspecting another actor cannot submit an intention for the current input actor")
	await f.click(panel.health_label)
	var initial_pixels := _health_pixels(panel.health_label) if f.native else PackedByteArray()
	await f.tree_click("map")
	check(panel.actor_label.text.contains(c.active.document.node(actors[0]).props.name) and panel.health_label.text == "health: 4" and not panel.action_button("attack").disabled, "Selecting a non-character falls back to the current input actor and its actions")
	await f.click(panel.action_button("attack"))
	await f.click(panel.action_button("wait"))
	await _until(f, 60)
	await f.tree_click(actors[1])
	check(panel.health_label.text == "health: 2" and panel.presence_label.text == "Present" and panel.action_button("wait").disabled, "A selected target shows damage immediately without accepting the other actor's input")
	await f.click(panel.health_label)
	if f.native: check(_health_pixels(panel.health_label) != initial_pixels, "Native health text pixels change after the actual attack")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		await f.click(panel.presence_label)
		check(panel.get_node("Scroll").get_global_rect().encloses(panel.health_label.get_global_rect()) and panel.get_node("Scroll").get_global_rect().encloses(panel.presence_label.get_global_rect()) and panel.get_combined_minimum_size().x <= panel.size.x, "Health and presence remain readable in the runtime dock at " + str(dimensions))
	await f.tree_click(actors[0])
	await f.click(panel.action_button("attack"))
	await f.click(panel.action_button("wait"))
	await _until(f, 120)
	await f.tree_click(actors[1])
	check(panel.health_label.text == "health: 0" and panel.presence_label.text.contains("is eliminated") and panel.presence_label.text.contains("defeated") and panel.presence_label.text.contains(c.active.document.node(actors[0]).props.name) and panel.presence_label.text.contains("tick 2"), "A health-eliminated actor retains zero health, attacker, reason and exact time")
	check(panel.get_node("Scroll/Content/Actions").get_children().all(func(button: Button) -> bool: return not button.visible), "Eliminated actors expose no actions")
	var snapshot := c.simulation.kernel.elimination(actors[1])
	snapshot.message = "changed by consumer"
	check(c.simulation.kernel.elimination(actors[1]).cause == "health" and c.simulation.kernel.elimination(actors[1]).message != snapshot.message, "Elimination presentation queries return an independent snapshot")
	await f.tree_click("map")
	check(panel.health_label.text == "health: 4" and panel.presence_label.text == "Present" and panel.action_button("attack").disabled, "Fallback after elimination displays the remaining input actor without stale health or reason")
	await f.click(w.menu_bar.stop_button)
	check(not panel.health_label.visible and not panel.presence_label.visible and panel.health_label.text.is_empty() and panel.presence_label.text.is_empty(), "Stopping clears runtime health and elimination presentation")
	check(f.snapshot(c.active.document) == baseline and c.active.history.state_id() == history and ProjectStorage.fingerprint(f.folder) == disk, "Health and elimination presentation never change model, history or disk")
	await f.click(w.menu_bar.run_button)
	await f.tree_click(actors[1])
	check(panel.health_label.text == "health: 4" and panel.presence_label.text == "Present", "Restarting rebuilds health and clears the previous elimination reason")
	await f.click(w.menu_bar.stop_button)

func _capture_and_none(f: UIFixture, actors: Array[String]) -> void:
	var c := f.context
	var w := f.workspace
	var panel := w.simulation_panel
	c.edit("Capture presence fixture", func(tx: SceneTransaction) -> void:
		tx.set_value("map", "interaction_rule", "capture")
		tx.set_value(actors[1], "position", Vector2i(11, 10)))
	await f.click(w.menu_bar.run_button)
	check(not panel.health_label.visible and panel.presence_label.text == "Present", "Capture shows presence without an fps health field")
	await f.click(panel.action_button("right"))
	await f.click(panel.action_button("wait"))
	await _until(f, 60)
	await f.tree_click(actors[1])
	check(not panel.health_label.visible and panel.presence_label.text.contains("is eliminated") and panel.presence_label.text.contains("captured") and panel.presence_label.text.contains(c.active.document.node(actors[0]).props.name), "A captured selected actor shows its captor and capture reason")
	await f.click(w.menu_bar.stop_button)
	c.edit("No rule presence fixture", func(tx: SceneTransaction) -> void: tx.set_value("map", "interaction_rule", "none"))
	await f.click(w.menu_bar.run_button)
	check(not panel.health_label.visible and panel.presence_label.text == "Present" and not panel.action_button("attack").visible, "A no-rule run cannot retain fps health or capture elimination state")
	await f.click(w.menu_bar.stop_button)

func _reset(f: UIFixture, actors: Array[String]) -> void:
	var c := f.context
	var w := f.workspace
	var panel := w.simulation_panel
	c.edit("Remote health reset fixture", func(tx: SceneTransaction) -> void:
		tx.set_value("map", "interaction_rule", "fps")
		tx.set_value(actors[1], "controller", "formatInput"))
	var client := SimulationPanelFixture.new(self)
	c.simulation_port = client.port
	await f.click(w.menu_bar.run_button)
	await client.accept()
	client.send({"type": "start", "world_state": false})
	await client.read()
	await f.click(panel.action_button("attack"))
	client.send({"type": "actions", "actions": {actors[1]: "wait"}})
	var request := await client.read()
	await f.tree_click(actors[1])
	check(request.time == 60 and panel.health_label.text == "health: 2" and panel.action_button("wait").disabled, "The runtime panel shows damaged external actors without enabling local input")
	client.send({"type": "reset"})
	request = await client.read()
	await f.tree_click(actors[1])
	check(request.episode == 2 and request.time == 0 and panel.health_label.text == "health: 4" and panel.presence_label.text == "Present", "Protocol reset refreshes the panel from the new kernel without stale runtime state")
	await f.click(w.menu_bar.stop_button)
	await client.read()
	client.close()

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var first := f.add_node(&"character")
	f.context.edit("First fixture position", func(tx: SceneTransaction) -> void: tx.set_value(first, "position", Vector2i(10, 10)))
	var second := f.add_node(&"character")
	f.context.edit("Second fixture position and vision", func(tx: SceneTransaction) -> void:
		tx.set_value(second, "position", Vector2i(13, 10))
		tx.set_value(second, "faction", "blue")
		for actor in [first, second]:
			tx.set_value(actor, "vision_angle", 360)
			tx.set_value(actor, "vision_range", 10))
	var actors: Array[String] = [first, second]
	await _settings(f, actors)
	await _fps(f, actors)
	await _capture_and_none(f, actors)
	await _reset(f, actors)
	await f.finish("Interaction rules phase 2 UI")
