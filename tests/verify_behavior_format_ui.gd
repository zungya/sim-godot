extends VerifySuite

func _init() -> void: call_deferred("_run")

func _choose(f: UIFixture, field: String, index: int) -> void:
	await f.type_text(f.workspace.inspector.filter_edit, field)
	var options := f.workspace.inspector.row_for(field).options
	await f.click(options)
	await f.menu_pick(options.get_popup(), index)

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var rejected: Array[Diagnostic] = []
	c.edit_rejected.connect(func(items: Array[Diagnostic]) -> void: rejected.assign(items))
	await f.tree_click("behavior", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(w.tree_panel.context_menu, 0)
	var tree := c.selected_id()
	check(c.selected_node().type == &"behaviorTree" and c.selected_node().props.root == BehaviorTemplates.patrol_guard() and not c.active.document.supports_visibility(tree) and w.map_view.scene.visible_markers().is_empty(), "Behavior menu creates the default patrol guard without canvas or visibility state")
	check(w.inspector.row_for("root").get_node("Readonly").visible and w.inspector.row_for("root").get_node("Readonly").text.contains("Script"), "Tree Inspector exposes a read-only summary")
	var actor := f.add_node(&"character")
	var original := c.selected_node()
	var history := c.active.history.state_id()
	await _choose(f, "controller", 2)
	check(is_same(original, c.selected_node()) and c.active.history.state_id() == history and rejected[0].code == "REQUIRED_REFERENCE" and rejected[0].field == "properties.behavior" and w.inspector.row_for("controller").options.selected == 0, "Controller rejection preserves node/history and restores the dropdown until a behavior is chosen")
	await f.type_text(w.inspector.filter_edit, "behavior")
	var row := w.inspector.row_for("behavior")
	await f.click(row.reference_button)
	await f.menu_pick(row.reference_menu, 1)
	await _choose(f, "controller", 2)
	await _choose(f, "observation_level", 2)
	await _choose(f, "route_mode", 1)
	check(c.selected_node().props.controller == "behaviorTree" and c.selected_node().props.behavior == tree and c.selected_node().props.observation_level == "global" and c.selected_node().props.route_mode == "pingpong", "Reference selector and three registered dropdowns commit the new character fields")
	await f.type_text(w.inspector.filter_edit, "route")
	check(w.inspector.row_for("route").get_node("Readonly").text.contains("0 个路线点"), "Route stays a read-only Inspector summary in phase one")
	var panel := w.viewport_workspace.script_panel
	w.viewport_workspace.show_script()
	await frames()
	var source := NodeCodec.encode(c.selected_node())
	source.properties.route = [{"cell": [3, 4], "wait": 2}, {"cell": [8, 4], "wait": 0}]
	await f.type_text(panel.editor, NodeCodec.write(source))
	await f.click(panel.apply_button)
	check(c.selected_node().props.route[1].cell == Vector2i(8, 4) and c.active.drafts.is_empty(), "Real Script editing applies a nonempty route")
	source.properties.route[1].wait = -1
	var text := NodeCodec.write(source)
	original = c.selected_node()
	history = c.active.history.state_id()
	await f.type_text(panel.editor, text)
	await f.click(panel.apply_button)
	var issue := c.diagnostics.for_node(c.active.uid, actor)[0]
	check(is_same(original, c.selected_node()) and c.active.history.state_id() == history and issue.field == "properties.route[1].wait" and issue.line == NodeCodec.field_line(StrictJson.parse(text).lines, issue.field), "Invalid route Script retains source/model/history and exact nested diagnostic line")
	await f.click(panel.discard_button)
	c.select(tree)
	source = NodeCodec.encode(c.selected_node())
	source.properties.root = {"type": "timeout", "ticks": 7, "children": [{"type": "move_to", "target": "cell", "cell": [5, 4]}]}
	await f.type_text(panel.editor, NodeCodec.write(source))
	await f.click(panel.apply_button)
	check(c.selected_node().props.root.children[0].cell == Vector2i(5, 4), "Real Script editing applies nested behavior-tree data")
	original = c.selected_node()
	history = c.active.history.state_id()
	source.properties.root.children[0].cell = [32, 0]
	text = NodeCodec.write(source)
	await f.type_text(panel.editor, text)
	await f.click(panel.apply_button)
	issue = c.diagnostics.for_node(c.active.uid, tree)[0]
	check(is_same(original, c.selected_node()) and c.active.history.state_id() == history and issue.field == "properties.root.children[0].cell" and issue.line == NodeCodec.field_line(StrictJson.parse(text).lines, issue.field), "Invalid tree Script preserves model/history and reports the exact nested target-cell line")
	await f.click(panel.discard_button)
	c.undo()
	check(c.selected_node().props.root == BehaviorTemplates.patrol_guard(), "Tree Script edit is one undo step")
	await f.finish("Behavior format UI")
