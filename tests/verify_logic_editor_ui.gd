extends VerifySuite

func _init() -> void: call_deferred("_run")

func _add(f: UIFixture, editor: LogicRowsEditor, type: String) -> void:
	await f.click(editor.add_button)
	var index := -1
	for item in editor.menu.item_count:
		if editor.menu.get_item_metadata(item) == type: index = item
	check(index >= 0 and not editor.menu.is_item_disabled(index), "Registered row can be added: " + type)
	await f.menu_pick(editor.menu, index)

func _undo(f: UIFixture, before: SceneNode, label: String) -> void:
	var after := f.context.selected_node()
	f.context.undo()
	var restored := is_same(before, f.context.selected_node())
	f.context.redo()
	check(restored and is_same(after, f.context.selected_node()), label + " is one undo step and restores frozen identities")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var inspector := f.workspace.inspector
	var key := f.add_node(&"object")
	var door := f.add_node(&"terrain", "entrance_preset")
	var unloaded := f.add_node(&"terrain")
	var actor := f.add_node(&"character")
	c.edit("Separate occupiers", func(tx: SceneTransaction) -> void: tx.set_value(actor, "position", Vector2i(2, 2)))
	f.add_node(&"camera")
	f.add_node(&"detection")
	f.add_node(&"area")
	var channel := f.add_node(&"signalFormatOut")
	c.edit("Declared fields", SceneOps.set_signal_fields.bind(channel, "fields", [{"key": "team", "value": "red"}, {"key": "score", "value": "0"}], PackedInt32Array([-1, -1])))
	var rule := f.add_node(&"rule")
	var when := inspector.row_for("when").logic_editor
	var conditions := inspector.row_for("conditions").logic_editor
	var actions := inspector.row_for("actions").logic_editor
	var issues: Array[Diagnostic] = []
	c.edit_rejected.connect(func(value: Array[Diagnostic]) -> void: issues.assign(value))
	for editor in [when, conditions, actions]:
		await f.click(editor.add_button)
		var entries := LogicTypes.entries({when: "when", conditions: "conditions", actions: "actions"}[editor])
		var matches: bool = editor.menu.item_count == entries.size()
		for index in entries.size(): matches = matches and editor.menu.get_item_text(index) == entries[index].label and editor.menu.get_item_metadata(index) == entries[index].id
		check(matches, "Each add menu follows its registered category and labels")
		editor.menu.hide()
	var before := c.selected_node()
	await _add(f, when, "every")
	check(c.selected_node().props.when == [{"type": "every", "ticks": 1}], "Every timing starts with the registered integer default")
	await _undo(f, before, "Add timing")
	var ticks := when.row_at(0).parameter_for("ticks")
	before = c.selected_node()
	await f.type_text(ticks.integer_edit, "12", true)
	check(c.selected_node().props.when[0].ticks == 12, "Typed ticks commit through the form and transaction")
	await _undo(f, before, "Tick submission")
	for invalid in ["1.0", "bad", "0", "2147483648"]:
		before = c.selected_node()
		var state := c.active.history.state_id()
		await f.type_text(ticks.integer_edit, invalid, true)
		check(is_same(before, c.selected_node()) and state == c.active.history.state_id() and ticks.integer_edit.text == "12" and issues[0].field == "properties.when[0].ticks", "Invalid ticks restore the form without partial edits: " + invalid)
	before = c.selected_node()
	var plus: Button = ticks.get_node("Integer/Up")
	await f.move(plus.get_global_rect().get_center())
	f.mouse_button(plus.get_global_rect().get_center(), true)
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 450: await frames(1)
	f.mouse_button(plus.get_global_rect().get_center(), false)
	await frames()
	check(c.selected_node().props.when[0].ticks >= 14, "Holding a numeric step button actually repeats")
	await _undo(f, before, "Continuous numeric input")
	var text := NodeCodec.text(c.selected_node())
	var state := c.active.history.state_id()
	await f.click(when.row_at(0).header)
	check(not when.row_at(0).get_node("Parameters").visible and when.row_at(0).get_node("Summary").text.contains("tick") and text == NodeCodec.text(c.selected_node()) and state == c.active.history.state_id(), "Collapse reveals its sentence without changing serialized data or history")
	await f.click(when.row_at(0).header)
	await _add(f, when, "picked_up")
	var reference := when.row_at(1).parameter_for("object").reference
	await f.click(reference.button)
	check(reference.menu.item_count == 1 and reference.menu.get_item_metadata(0).id == key, "Required object references list exactly the registered target type")
	reference.menu.hide()
	before = c.selected_node()
	await f.click(when.row_at(1).get_node("Header/Up"))
	check(c.selected_node().props.when[0].type == "picked_up", "Move up changes timing order")
	await _undo(f, before, "Move row up")
	before = c.selected_node()
	await f.click(when.row_at(0).get_node("Header/Down"))
	check(c.selected_node().props.when[1].type == "picked_up", "Move down changes timing order")
	await _undo(f, before, "Move row down")
	before = c.selected_node()
	await f.click(when.row_at(1).get_node("Header/Remove"))
	check(c.selected_node().props.when.size() == 1, "Delete removes exactly one timing")
	await _undo(f, before, "Delete row")
	await _add(f, conditions, "actor_faction")
	var faction := conditions.row_at(0).parameter_for("faction")
	check(faction.options.get_item_text(0) == "红方" and faction.options.get_item_text(1) == "蓝方", "Faction labels come from parameter option declarations")
	before = c.selected_node()
	await f.click(faction.options)
	await f.menu_pick(faction.options.get_popup(), 1)
	check(c.selected_node().props.conditions == [{"type": "actor_faction", "faction": "blue"}], "Faction choice uses the declared value")
	await _undo(f, before, "Condition selection")
	await _add(f, conditions, "actor_is")
	await _add(f, conditions, "actor_carries")
	check(conditions.row_at(1).parameter_for("character").reference.button.text == c.active.document.node(actor).props.name and conditions.row_at(2).parameter_for("object").reference.button.text == c.active.document.node(key).props.name, "Reference conditions use their registered target types")
	await _add(f, actions, "open")
	reference = actions.row_at(0).parameter_for("terrain").reference
	await f.click(reference.button)
	check(reference.menu.item_count == 1 and reference.menu.get_item_metadata(0).id == door and unloaded != door, "Terrain choices exclude unloaded targets")
	reference.menu.hide()
	await _add(f, actions, "close")
	await _add(f, actions, "signal")
	var signal_row := actions.row_at(2)
	var fields := signal_row.parameter_for("payload.fields").key_values
	check(not fields.get_node("Add").visible and not fields.get_node("Rows").get_child(0).get_node("Header/Key").editable and not fields.get_node("Rows").get_child(0).get_node("Header/Up").visible, "Signal field names and order follow the channel and only values can be edited")
	before = c.selected_node()
	await f.type_text(fields.get_node("Rows").get_child(0).get_node("Value"), "blue", true)
	check(c.selected_node().props.actions[2].payload == {"fields": [{"key": "team", "value": "blue"}, {"key": "score", "value": "0"}]}, "Signal values keep the declaration order and defaults")
	await _undo(f, before, "Signal field value")
	before = c.selected_node()
	state = c.active.history.state_id()
	await f.type_text(fields.get_node("Rows").get_child(0).get_node("Value"), "x".repeat(257), true)
	check(is_same(before, c.selected_node()) and state == c.active.history.state_id() and fields.get_node("Rows").get_child(0).get_node("Value").text == "blue" and issues[0].field == "properties.actions[2].payload.fields[0].value", "Invalid signal value restores the nested input and model with the exact diagnostic")
	await _add(f, when, "eliminated")
	reference = when.row_at(1).parameter_for("character").reference
	await f.click(reference.button)
	check(reference.menu.item_count == 2 and reference.menu.get_item_metadata(0).id == "" and reference.menu.get_item_metadata(1).id == actor, "Optional eliminated timing permits clearing to any character")
	await f.menu_pick(reference.menu, 1)
	before = c.selected_node()
	await f.click(reference.button)
	await f.menu_pick(reference.menu, 0)
	check(c.selected_node().props.when[1].character.is_empty(), "Optional timing can be cleared through real reference input")
	await _undo(f, before, "Optional reference clearing")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		var fits := inspector.get_combined_minimum_size().x <= inspector.size.x
		for editor in [when, conditions, actions]:
			fits = fits and editor.get_combined_minimum_size().x <= editor.size.x and editor.size.x <= inspector.size.x
		check(fits, "Rule parameters and channel fields fit the window: " + str(dimensions))
	check(f.workspace.project_controller.save(), "UI-authored rules save successfully")
	var loaded := ProjectStorage.load_project(f.folder)
	check(loaded.scenes[0].document.node(rule).props == c.selected_node().props, "All rule and payload fields survive project reload")
	var many: Array = []
	for index in 100: many.append({"type": "every", "ticks": 1})
	c.edit("Row limit fixture", func(tx: SceneTransaction) -> void: tx.set_value(rule, "when", many))
	before = c.selected_node()
	state = c.active.history.state_id()
	await f.click(when.add_button)
	check(when.add_button.disabled and not when.menu.visible and is_same(before, c.selected_node()) and state == c.active.history.state_id(), "The 100-row boundary disables actual add input")
	c.undo()
	c.select(actor)
	c.simulation_port = 0
	await f.click(f.workspace.menu_bar.run_button)
	c.select(rule)
	f.workspace.inspector_dock.set_current_index(0)
	await frames()
	when = inspector.row_for("when").logic_editor
	actions = inspector.row_for("actions").logic_editor
	check(when.add_button.disabled and when.row_at(0).get_node("Header/Remove").disabled and not when.row_at(0).parameter_for("ticks").integer_edit.editable and actions.row_at(0).parameter_for("terrain").reference.button.disabled, "Runtime locks all rule edits and parameters")
	reference = actions.row_at(0).parameter_for("terrain").reference
	await f.click(reference.go_button)
	check(c.selected_id() == door, "Reference navigation remains usable while running")
	await f.click(f.workspace.menu_bar.stop_button)
	await f.finish("Logic editor UI")
