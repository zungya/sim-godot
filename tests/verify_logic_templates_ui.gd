extends VerifySuite

func _init() -> void: call_deferred("_run")

func _template(f: UIFixture, source: String, type: String) -> String:
	await f.tree_click(source)
	var group := f.workspace.inspector.rules_group
	await f.click(group.create_button)
	var index := -1
	for item in group.menu.item_count:
		if group.menu.get_item_metadata(item).type == type: index = item
	check(index >= 0 and not group.menu.is_item_disabled(index), "Source exposes its registered template: " + type)
	await f.menu_pick(group.menu, index)
	return f.context.selected_id()

func _add(f: UIFixture, category: String, type: String) -> LogicRowsEditor:
	var editor := f.workspace.inspector.row_for(category).logic_editor
	await f.click(editor.add_button)
	for index in editor.menu.item_count:
		if editor.menu.get_item_metadata(index) == type:
			await f.menu_pick(editor.menu, index)
			return editor
	check(false, "Missing registered add type: " + type)
	return editor

func _creation_index(menu: PopupMenu, type: StringName) -> int:
	for index in menu.item_count:
		var value: Dictionary = menu.get_item_metadata(index)
		if value.has("create") and value.create == type: return index
	return -1

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var inspector := f.workspace.inspector
	var key := f.add_node(&"object")
	c.edit("Key name", SceneOps.rename.bind(key, "钥匙"))
	var door := f.add_node(&"terrain", "entrance_preset")
	var unloaded := f.add_node(&"terrain")
	var camera := f.add_node(&"camera")
	var detection := f.add_node(&"detection")
	var area := f.add_node(&"area")
	var actor := f.add_node(&"character")
	c.edit("Separate actor", func(tx: SceneTransaction) -> void: tx.set_value(actor, "position", Vector2i(2, 2)))
	var behavior := f.add_node(&"behaviorTree")
	var rule := await _template(f, key, "picked_up")
	var created := c.selected_node()
	check(created.parent == "rule" and created.props.name == "钥匙·被拾取时" and created.props.when == [{"type": "picked_up", "object": key}], "Key template creates and selects one prefilled rule")
	c.undo()
	check(not c.active.document.has(rule), "One undo removes the complete template creation")
	c.redo()
	check(is_same(created, c.active.document.node(rule)), "Template redo restores the frozen rule")
	await f.tree_click(rule)
	var actions := await _add(f, "actions", "open")
	check(c.selected_node().props.actions == [{"type": "open", "terrain": door}], "Pickup workflow adds a loaded door through the actual row menu")
	var before := c.selected_node()
	var reference := actions.row_at(0).parameter_for("terrain").reference
	await f.click(reference.go_button)
	check(c.selected_id() == door and f.row(door).is_selected(0), "Rule reference navigation selects both tree and Inspector")
	var group := inspector.rules_group
	check(group.reference_buttons().size() == 1 and group.reference_buttons()[0].text.contains("打开此地形"), "Door lists the referencing rule and its action role")
	await f.type_text(inspector.name_edit, "入口门")
	await f.click(group.reference_buttons()[0])
	check(c.selected_id() == rule and c.active.document.node(door).props.name == "入口门", "A single reverse-reference click commits a focused entity name and selects the rule")
	var conditions := await _add(f, "conditions", "actor_faction")
	await f.type_text(inspector.row_for("max_runs").integer_edit, "1", true)
	check(c.selected_node().props.conditions == [{"type": "actor_faction", "faction": "red"}] and c.selected_node().props.max_runs == 1 and conditions.row_at(0).parameter_for("faction").options.get_item_text(0) == "红方", "Red-only / once workflow uses declared faction labels and the count input")
	var second := await _template(f, key, "picked_up")
	check(second != rule and c.selected_node().props.name == "钥匙·被拾取时 (2)", "Repeated templates choose unique names")
	c.undo()
	check(not c.active.document.has(second) and c.active.document.has(rule), "Repeated template is still one independent undo step")
	c.redo()
	var alert := await _template(f, camera, "enemy_enter")
	actions = await _add(f, "actions", "signal")
	check(c.selected_node().props.actions.is_empty() and actions.pending_reference.menu.visible, "Adding a signal without a channel asks for a target before changing the model")
	before = c.selected_node()
	await f.menu_pick(actions.pending_reference.menu, _creation_index(actions.pending_reference.menu, &"noticeCli"))
	var notice: String = c.selected_node().props.actions[0].target
	var complete := c.selected_node()
	check(c.active.document.node(notice).type == &"noticeCli" and complete.props.actions[0].payload == {"message": "测试信号"} and c.selected_id() == alert, "Quick creation inserts a valid channel, payload and reference while retaining rule selection")
	c.undo()
	check(not c.active.document.has(notice) and is_same(before, c.selected_node()), "One undo removes both quick-created channel and action")
	c.redo()
	check(c.active.document.has(notice) and is_same(complete, c.selected_node()), "One redo restores channel and rule together")
	await f.type_text(actions.row_at(0).parameter_for("payload.message").text_edit, "警报！", true)
	check(c.selected_node().props.actions[0].payload.message == "警报！", "Camera alert workflow edits the terminal text in place")
	reference = actions.row_at(0).parameter_for("target").reference
	await f.click(reference.button)
	var notice_index := _creation_index(reference.menu, &"noticeCli")
	check(reference.menu.is_item_disabled(notice_index) and not reference.menu.get_item_tooltip(notice_index).is_empty(), "Quick-create menu disables the existing unique terminal and explains why")
	before = c.selected_node()
	var state := c.active.history.state_id()
	await f.menu_pick(reference.menu, notice_index)
	check(is_same(before, c.selected_node()) and state == c.active.history.state_id() and reference.menu.visible, "Clicking disabled terminal creation preserves model and history")
	await f.menu_pick(reference.menu, _creation_index(reference.menu, &"signalCli"))
	var custom: String = c.selected_node().props.actions[0].target
	complete = c.selected_node()
	check(c.active.document.node(custom).type == &"signalCli" and complete.props.actions[0].payload == {"name": "信号", "fields": []}, "Changing channel type atomically replaces its format fields")
	c.undo()
	check(not c.active.document.has(custom) and is_same(before, c.selected_node()) and actions.row_at(0).parameter_for("payload.message").text_edit.text == "警报！", "Undo of channel creation restores the previous format and exact payload")
	c.redo()
	await f.type_text(actions.row_at(0).parameter_for("payload.name").text_edit, "objective", true)
	var fields := actions.row_at(0).parameter_for("payload.fields").key_values
	await f.click(fields.get_node("Add"))
	await f.type_text(fields.get_node("Rows").get_child(0).get_node("Header/Key"), "team", true)
	await f.type_text(fields.get_node("Rows").get_child(0).get_node("Value"), "red", true)
	check(c.selected_node().props.actions[0].payload == {"name": "objective", "fields": [{"key": "team", "value": "red"}]}, "Custom signal workflow authors the name and ordered text fields")
	reference = actions.row_at(0).parameter_for("target").reference
	before = c.selected_node()
	await f.click(reference.button)
	await f.menu_pick(reference.menu, _creation_index(reference.menu, &"signalCli"))
	var another: String = c.selected_node().props.actions[0].target
	check(another != custom and c.selected_node().props.actions[0].payload == before.props.actions[0].payload, "Quick creation of the same channel type preserves authored payload values")
	c.undo()
	check(not c.active.document.has(another) and is_same(before, c.selected_node()), "Undo of same-format channel creation restores the original target atomically")
	reference = actions.row_at(0).parameter_for("target").reference
	await f.click(reference.button)
	var index := -1
	for item in reference.menu.item_count:
		var value: Dictionary = reference.menu.get_item_metadata(item)
		if value.has("id") and value.id == notice: index = item
	await f.menu_pick(reference.menu, index)
	check(c.selected_node().props.actions[0] == {"type": "signal", "target": notice, "payload": {"message": "测试信号"}}, "Selecting an existing different channel also resets the format atomically")
	c.undo()
	check(is_same(before, c.selected_node()), "One undo restores all custom format values")
	await f.tree_click("rule", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(f.workspace.tree_panel.context_menu, 0)
	var timer := c.selected_id()
	await _add(f, "when", "every")
	await f.type_text(inspector.row_for("when").logic_editor.row_at(0).parameter_for("ticks").integer_edit, "5", true)
	check(c.selected_node().props.when == [{"type": "every", "ticks": 5}], "Timed workflow creates a rule from the fixed category and edits its interval")
	await f.tree_click(door)
	group = inspector.rules_group
	c.edit("Rename referenced rule", SceneOps.rename.bind(rule, "钥匙开门"))
	check(group.reference_buttons()[0].text.contains("钥匙开门"), "Reverse references refresh when a different node is renamed")
	c.undo()
	check(group.reference_buttons()[0].text.contains("钥匙·被拾取时"), "Reverse references refresh on undo")
	c.redo()
	check(group.reference_buttons()[0].text.contains("钥匙开门"), "Reverse references refresh on redo")
	c.edit("Remove reference fixture", func(tx: SceneTransaction) -> void: tx.set_value(rule, "actions", []))
	check(group.reference_buttons().is_empty(), "Reverse references disappear immediately after an external rule edit")
	c.undo()
	check(group.reference_buttons().size() == 1, "Undo restores the removed reverse reference")
	var expected_templates := {key: ["picked_up", "destroyed"], camera: ["destroyed", "enemy_enter", "enemy_exit"], detection: ["enemy_enter", "enemy_exit"], area: ["area_enter", "area_exit"], actor: ["eliminated"], door: ["destroyed", "open", "close"], notice: ["signal"], custom: ["signal"]}
	for source: String in expected_templates:
		var templates := LogicPresentation.templates(c.active.document.node(source))
		check(templates.map(func(template: Dictionary) -> String: return template.type) == expected_templates[source], "Template list matches the plan for " + c.active.document.node(source).type)
		for template in templates:
			var ids := c.active.document.ids()
			var id := await _template(f, source, template.type)
			var node := c.selected_node()
			check(node.props[template.category].size() == 1 and node.props[template.category][0][template.parameter] == source and c.active.document.ids().size() == ids.size() + 1, "Template prefills its registered source or target: " + template.label)
			c.undo()
			check(c.active.document.ids() == ids and not c.active.document.has(id), "Each source template creates exactly one undo step")
	await f.tree_click(unloaded)
	check(not inspector.rules_group.visible, "Unloaded terrain has no creation templates")
	c.select(actor)
	c.edit("Behavior reference fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "behavior", behavior)
		tx.set_value(actor, "controller", "behaviorTree"))
	await frames()
	await f.click(inspector.row_for("behavior").reference.go_button)
	check(c.selected_id() == behavior, "The shared go-to control also navigates existing non-rule references")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await f.tree_click(door)
		await frames()
		check(inspector.get_combined_minimum_size().x <= inspector.size.x and inspector.rules_group.size.x <= inspector.size.x, "Template and reverse-reference group fits: " + str(dimensions))
	c.select(alert)
	var edited_field := inspector.row_for("actions").logic_editor.row_at(0).parameter_for("payload.name").text_edit
	await f.type_text(edited_field, "pending value")
	c.select(door)
	check(c.active.document.node(alert).props.actions[0].payload.name == "pending value", "Changing selection commits a focused nested input before rebinding")
	c.select(actor)
	c.edit("Manual runtime", func(tx: SceneTransaction) -> void: tx.set_value(actor, "controller", ""))
	await f.click(f.workspace.menu_bar.run_button)
	c.select(door)
	f.workspace.inspector_dock.set_current_index(0)
	await frames()
	check(inspector.rules_group.create_button.disabled, "Runtime disables all entity template creation")
	await f.click(inspector.rules_group.create_button)
	check(not inspector.rules_group.menu.visible, "Disabled runtime template cannot open via real input")
	await f.click(inspector.rules_group.reference_buttons()[0])
	check(c.selected_id() == rule, "Reverse-reference navigation stays available in runtime")
	await f.click(f.workspace.menu_bar.stop_button)
	check(f.workspace.project_controller.save(), "Rules created through every workflow save")
	var loaded := ProjectStorage.load_project(f.folder)
	check(loaded.scenes[0].document.node(alert).props == c.active.document.node(alert).props and loaded.scenes[0].document.node(timer).props.when[0].ticks == 5, "Reload preserves UI-authored custom signals and timed rules")
	await f.finish("Logic templates UI")
