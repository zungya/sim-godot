extends VerifySuite

func _init() -> void: call_deferred("_run")

func _snapshot(doc: SceneDocument) -> Array[SceneNode]:
	var result: Array[SceneNode] = []
	for id in doc.ids(): result.append(doc.node(id))
	return result

func _same(doc: SceneDocument, nodes: Array[SceneNode]) -> bool:
	return nodes.all(func(node: SceneNode) -> bool: return is_same(node, doc.node(node.id)))

func _undo(f: UIFixture, before: Array[SceneNode], label: String) -> void:
	var after := _snapshot(f.context.active.document)
	f.context.undo()
	var same := _same(f.context.active.document, before)
	f.context.redo()
	check(same and _same(f.context.active.document, after), label + " is one atomic undo/redo with exact node identities")

func _field(editor: KeyValuesEditor, index: int, part: String) -> LineEdit:
	return editor.get_node("Rows").get_child(index).get_node("Header/Key" if part == "key" else "Value")

func _add(f: UIFixture, category: String, type: String) -> void:
	var editor := f.workspace.inspector.row_for(category).logic_editor
	await f.click(editor.add_button)
	for index in editor.menu.item_count:
		if editor.menu.get_item_metadata(index) == type:
			await f.menu_pick(editor.menu, index)
			return
	check(false, "Missing registered logic type")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var inspector := w.inspector
	await f.tree_click("signal", MOUSE_BUTTON_RIGHT)
	var menu := w.tree_panel.context_menu
	check(menu.item_count == 1 and menu.get_item_text(0) == "signalFormatOut" and menu.get_item_metadata(0) == "signalFormatOut", "Signal category exposes only the registered output type")
	await f.menu_pick(menu, 0)
	var channel := c.selected_id()
	check(c.selected_node().props == {"name": "signalFormatOut", "fields": []}, "New channel starts with its complete registered defaults")
	await f.type_text(inspector.name_edit, "目标", true)
	var declarations := inspector.row_for("fields").key_values_editor
	check(declarations.get_node("Add").text == "+ Add field", "Registered channel declarations offer Add field")
	for entry in [["team", "red"], ["points", "0"]]:
		await f.click(declarations.get_node("Add"))
		var index: int = c.selected_node().props.fields.size() - 1
		await f.type_text(_field(declarations, index, "key"), entry[0], true)
		await f.type_text(_field(declarations, index, "value"), entry[1], true)
	check(c.selected_node().props.fields == [{"key": "team", "value": "red"}, {"key": "points", "value": "0"}], "Real channel inputs declare ordered keys and defaults")
	var alternate := f.add_node(&"signalFormatOut")
	c.edit("Alternate declaration", SceneOps.set_signal_fields.bind(alternate, "fields", [{"key": "score", "value": "100"}, {"key": "note", "value": "fresh"}, {"key": "team", "value": "green"}], PackedInt32Array([-1, -1, -1])))
	await f.tree_click("rule", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(menu, 0)
	var rule := c.selected_id()
	await f.type_text(inspector.name_edit, "得分", true)
	await _add(f, "when", "every")
	await _add(f, "actions", "signal")
	var actions := inspector.row_for("actions").logic_editor
	var values := actions.row_at(0).parameter_for("payload.fields").key_values
	check(not values.get_node("Add").visible and not _field(values, 0, "key").editable and not values.get_node("Rows").get_child(0).get_node("Header/Remove").visible, "Send form fixes field names, count and order to the selected channel")
	await f.type_text(_field(values, 0, "value"), "blue", true)
	await f.type_text(_field(values, 1, "value"), "10", true)
	check(c.selected_node().props.actions[0].payload == {"fields": [{"key": "team", "value": "blue"}, {"key": "points", "value": "10"}]}, "Send form edits only values and omits a separate signal name")
	var other_rule := f.add_node(&"rule")
	c.edit("Additional referring actions", func(tx: SceneTransaction) -> void:
		tx.set_value(other_rule, "when", [{"type": "every", "ticks": 1}])
		tx.set_value(other_rule, "actions", [{"type": "signal", "target": channel, "payload": {"fields": [{"key": "team", "value": "black"}, {"key": "points", "value": "30"}]}}, {"type": "signal", "target": channel, "payload": {"fields": [{"key": "team", "value": "gold"}, {"key": "points", "value": "20"}]}}]))
	await f.click(inspector.row_for("actions").logic_editor.row_at(0).parameter_for("target").reference.go_button)
	check(c.selected_id() == channel and inspector.rules_group.reference_buttons().size() == 3, "Go-to and reverse references cover every referring action")
	var custom_item := f.add_node(&"object")
	await frames()
	var custom := inspector.row_for("custom_properties").key_values_editor
	check(custom.get_node("Add").text == "+ Add property", "Object custom properties retain Add property wording")
	var channel_before := c.active.document.node(channel)
	var rule_before := c.active.document.node(rule)
	var other_before := c.active.document.node(other_rule)
	await f.click(custom.get_node("Add"))
	check(custom.get_node("Rows").get_child_count() == 1, "Real Add property input creates an editable row")
	await f.type_text(_field(custom, 0, "key"), "tag", true)
	await f.type_text(_field(custom, 0, "value"), "medkit", true)
	check(c.active.document.node(custom_item).props.custom_properties == [{"key": "tag", "value": "medkit"}] and is_same(channel_before, c.active.document.node(channel)) and is_same(rule_before, c.active.document.node(rule)) and is_same(other_before, c.active.document.node(other_rule)) and _field(custom, 0, "key").placeholder_text == "Property name" and _field(custom, 0, "value").placeholder_text == "Text value (may be empty)", "Editing custom properties uses the ordinary transaction and preserves channel and rule identities")
	c.select(channel)
	await frames()
	declarations = inspector.row_for("fields").key_values_editor
	check(_field(declarations, 0, "key").placeholder_text == "Field name" and _field(declarations, 0, "value").placeholder_text == "Default value (may be empty)", "Declaration placeholders follow the registered field source")
	var before := _snapshot(c.active.document)
	await f.type_text(_field(declarations, 1, "key"), "score", true)
	check(c.active.document.node(rule).props.actions[0].payload.fields == [{"key": "team", "value": "blue"}, {"key": "score", "value": "10"}] and c.active.document.node(other_rule).props.actions[0].payload.fields[1].value == "30" and c.active.document.node(other_rule).props.actions[1].payload.fields[1].value == "20", "Renaming a channel key preserves all three independent action values")
	await _undo(f, before, "Rename declaration")
	before = _snapshot(c.active.document)
	await f.click(declarations.get_node("Add"))
	check(c.active.document.node(rule).props.actions[0].payload.fields[2] == {"key": "property", "value": ""} and c.active.document.node(other_rule).props.actions[1].payload.fields[2] == {"key": "property", "value": ""}, "Adding a declaration fills its default in every referring action")
	await _undo(f, before, "Add declaration")
	await f.type_text(_field(declarations, 2, "key"), "note", true)
	var first := c.active.document.node(rule)
	var second := c.active.document.node(other_rule)
	await f.type_text(_field(declarations, 2, "value"), "memo", true)
	check(is_same(first, c.active.document.node(rule)) and is_same(second, c.active.document.node(other_rule)) and first.props.actions[0].payload.fields[2].value == "", "Changing a default does not rewrite any existing action or filled value")
	before = _snapshot(c.active.document)
	await f.click(declarations.get_node("Rows").get_child(2).get_node("Header/Up"))
	check(c.active.document.node(rule).props.actions[0].payload.fields.map(func(field: Dictionary) -> String: return field.key) == ["team", "note", "score"] and c.active.document.node(other_rule).props.actions[1].payload.fields[2].value == "20", "Reordering declarations moves each action value with its field")
	await _undo(f, before, "Reorder declaration")
	before = _snapshot(c.active.document)
	await f.click(declarations.get_node("Rows").get_child(0).get_node("Header/Remove"))
	check(c.active.document.node(rule).props.actions[0].payload.fields == [{"key": "note", "value": ""}, {"key": "score", "value": "10"}], "Deleting a field removes the corresponding action values")
	await _undo(f, before, "Delete declaration")
	var state := c.active.history.state_id()
	before = _snapshot(c.active.document)
	await f.type_text(_field(declarations, 1, "key"), "note", true)
	check(_same(c.active.document, before) and state == c.active.history.state_id() and _field(declarations, 1, "key").text == "score", "Invalid duplicate declarations restore the input without any partial sync or history")
	await f.click(inspector.rules_group.reference_buttons()[0])
	actions = inspector.row_for("actions").logic_editor
	var reference := actions.row_at(0).parameter_for("target").reference
	before = _snapshot(c.active.document)
	await f.click(reference.button)
	var target_index := -1
	for index in reference.menu.item_count:
		var item: Dictionary = reference.menu.get_item_metadata(index)
		if item.has("id") and item.id == alternate: target_index = index
	await f.menu_pick(reference.menu, target_index)
	check(c.selected_node().props.actions[0].payload.fields == [{"key": "score", "value": "10"}, {"key": "note", "value": ""}, {"key": "team", "value": "green"}], "Target switch preserves same-name values, supplies new defaults and follows target order")
	await _undo(f, before, "Switch target")
	c.undo()
	before = _snapshot(c.active.document)
	reference = actions.row_at(0).parameter_for("target").reference
	await f.click(reference.button)
	var create_index := reference.menu.item_count - 1
	check(reference.menu.get_item_text(create_index) == "New signalFormatOut" and not reference.menu.is_item_disabled(create_index), "Quick creation only offers output channels and stays available")
	await f.menu_pick(reference.menu, create_index)
	var quick: String = c.selected_node().props.actions[0].target
	check(c.active.document.node(quick).type == &"signalFormatOut" and c.selected_node().props.actions[0].payload.fields.is_empty(), "Quick creation applies the new channel's empty declaration")
	c.undo()
	check(not c.active.document.has(quick) and _same(c.active.document, before), "One undo removes quick channel and restores the exact rule")
	check(w.project_controller.save(), "Save declared channels and referring actions before Script verification")
	c.reveal(c.active.uid, channel)
	await frames()
	var panel := w.viewport_workspace.script_panel
	var raw := NodeCodec.encode(c.selected_node())
	raw.properties.fields[1].key = "renamed_without_rules"
	var source := NodeCodec.write(raw)
	before = _snapshot(c.active.document)
	state = c.active.history.state_id()
	await f.type_text(panel.editor, source)
	var typed_source := panel.editor.text
	await f.click(panel.apply_button)
	var issues := c.diagnostics.for_scene(c.active.uid)
	var mismatch: Diagnostic
	for issue in issues:
		if issue.code == "SIGNAL_FIELDS": mismatch = issue; break
	var rule_source := c.active.source_text(rule)
	check(mismatch != null and mismatch.node_id == rule and mismatch.field == "properties.actions[0].payload.fields[1].key" and mismatch.line == NodeCodec.field_line(StrictJson.parse(rule_source).lines, mismatch.field) and mismatch.message.contains("目标"), "Unsynchronized Script edit points to the referring rule's exact payload field and source line: " + str(issues.map(func(issue: Diagnostic) -> Array: return [issue.code, issue.node_id, issue.field, issue.line, issue.message])) + " expected line " + str(NodeCodec.field_line(StrictJson.parse(rule_source).lines, "properties.actions[0].payload.fields[1].key")))
	check(_same(c.active.document, before) and state == c.active.history.state_id() and c.active.drafts.text(channel) == typed_source and StrictJson.parse(typed_source).value == raw, "Rejected Script edit preserves all nodes, history and the complete draft: state=" + str(c.active.history.state_id()) + "/" + str(state) + " changed=" + str(before.filter(func(node: SceneNode) -> bool: return not is_same(node, c.active.document.node(node.id))).map(func(node: SceneNode) -> String: return node.id)))
	await f.click(panel.discard_button)
	w.viewport_workspace.show_2d()
	var bad_labels := PackedStringArray()
	for category in ["when", "conditions", "actions"]:
		for entry in LogicTypes.entries(category):
			for parameter in entry.parameters():
				if RegEx.create_from_string("[一-鿿]").search(parameter.label) != null: bad_labels.append(parameter.name)
	check(bad_labels.is_empty(), "Every rule parameter has its declared English UI label")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		c.select(rule)
		await frames()
		check(inspector.get_combined_minimum_size().x <= inspector.size.x and inspector.row_for("actions").logic_editor.get_combined_minimum_size().x <= inspector.size.x, "Fixed signal value controls fit: " + str(dimensions))
	check(w.project_controller.save(), "Final signal edits save successfully")
	var loaded := ProjectStorage.load_project(f.folder)
	check(loaded.scenes[0].document.node(channel).props == c.active.document.node(channel).props and loaded.scenes[0].document.node(rule).props == c.active.document.node(rule).props, "Save/reload retains declaration order and distinct action values")
	var actor := f.add_node(&"character")
	c.edit("Manual runtime", func(tx: SceneTransaction) -> void: tx.set_value(actor, "controller", ""))
	await f.click(w.menu_bar.run_button)
	await f.click(w.simulation_panel.action_button("wait"))
	var started := Time.get_ticks_msec()
	while c.simulation.current_actor().is_empty() and Time.get_ticks_msec() - started < 3000: await frames(1)
	var expected := "Rule \"得分\" -> \"目标\": note=, score=10"
	check(w.viewport_workspace.output_label.get_parsed_text().contains(expected) and w.simulation_panel.logic_label.text.contains(expected), "Output and runtime tab show the exact declared-channel log format")
	c.select(rule)
	w.inspector_dock.set_current_index(0)
	await frames()
	values = inspector.row_for("actions").logic_editor.row_at(0).parameter_for("payload.fields").key_values
	check(not _field(values, 0, "value").editable and not values.get_node("Add").visible, "Runtime keeps fixed signal values read-only")
	await f.click(w.menu_bar.stop_button)
	await f.finish("Signal gateway UI")
