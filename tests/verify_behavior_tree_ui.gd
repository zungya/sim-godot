extends VerifySuite

func _init() -> void: call_deferred("_run")

func _select(f: UIFixture, editor: BehaviorTreeEditor, path: Array) -> void:
	var item := editor.tree.get_root()
	for index: int in path: item = item.get_children()[index]
	var scroll: ScrollContainer = f.workspace.inspector.get_node("Scroll")
	scroll.ensure_control_visible(editor.tree)
	editor.tree.scroll_to_item(item)
	await frames(3)
	var area := editor.tree.get_item_area_rect(item)
	await f.pointer(editor.tree.global_position + Vector2(80, area.get_center().y))

func _type(f: UIFixture, button: Button, type: String) -> void:
	var group_index := 0
	for group: String in BehaviorTreePresentation.GROUPS:
		if type in BehaviorTreePresentation.GROUPS[group]:
			await f.click(button)
			await f.menu_pick(button.get_node("Menu"), group_index)
			await f.menu_pick(button.get_node("Menu").get_item_submenu_node(group_index), BehaviorTreePresentation.GROUPS[group].find(type))
			return
		group_index += 1

func _undo(f: UIFixture, before: Dictionary, label: String) -> void:
	var after: Dictionary = f.context.selected_node().props.root
	f.context.undo()
	var restored: bool = f.context.selected_node().props.root == before
	f.context.redo()
	check(restored and f.context.selected_node().props.root == after, label + " is one undo step and redoes exactly")

func _template(f: UIFixture, editor: BehaviorTreeEditor, index: int) -> void:
	await f.click(editor.template_button)
	await f.menu_pick(editor.template_button.get_node("Menu"), index)

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var id := f.add_node(&"behaviorTree")
	await f.type_text(w.inspector.filter_edit, "root")
	var editor := w.inspector.row_for("root").behavior_editor
	var issues: Array[Diagnostic] = []
	c.edit_rejected.connect(func(value: Array[Diagnostic]) -> void: issues.assign(value))
	var before: Dictionary
	var names: Array = BehaviorTemplates.all().keys()
	for index in names.size():
		before = c.selected_node().props.root
		await _template(f, editor, index)
		check(c.selected_node().props.root == BehaviorTemplates.all()[names[index]], "Template menu replaces the entire tree: " + names[index])
		await _undo(f, before, names[index] + " replacement")
	await _template(f, editor, 0)
	check(editor.get_node("Operations/Remove").disabled and editor.tree.get_root().get_text(0) == "巡逻", "The Chinese tree shows its root and refuses root deletion")
	before = c.selected_node().props.root
	await _type(f, editor.wrap_button, "selector")
	check(c.selected_node().props.root == {"type": "selector", "children": [{"type": "patrol"}]}, "Wrapping the root preserves its entire subtree")
	await _undo(f, before, "Wrap root")
	await _select(f, editor, [0])
	before = c.selected_node().props.root
	await _type(f, editor.wrap_button, "cooldown")
	check(c.selected_node().props.root.children[0] == {"type": "cooldown", "ticks": 10, "children": [{"type": "patrol"}]}, "Nested wrapping supplies decorator defaults")
	await _undo(f, before, "Nested wrap")
	before = c.selected_node().props.root
	await f.type_text(editor.get_node("Parameters/Ticks"), "7", true)
	check(c.selected_node().props.root.children[0].ticks == 7 and editor.tree.get_root().get_children()[0].get_text(0) == "冷却 · 7 tick", "Strict tick editing updates the parameter summary")
	await _undo(f, before, "Parameter change")
	for text in ["1.0", "bad", "0", "10001"]:
		var node := c.selected_node()
		var history := c.active.history.state_id()
		await f.type_text(editor.get_node("Parameters/Ticks"), text, true)
		check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and editor.get_node("Parameters/Ticks").text == "7" and issues[0].field == "properties.root.children[0].ticks", "Invalid tick restores the field and preserves model/history: " + text)
	await _type(f, editor.type_button, "timeout")
	check(c.selected_node().props.root.children[0] == {"type": "timeout", "ticks": 10, "children": [{"type": "patrol"}]}, "Changing decorators keeps children and resets parameters")
	before = c.selected_node().props.root
	await _type(f, editor.type_button, "sequence")
	check(c.selected_node().props.root.children[0] == {"type": "sequence", "children": [{"type": "patrol"}]}, "Decorator to composite preserves children")
	await _undo(f, before, "Change type")
	await _select(f, editor, [])
	await _type(f, editor.add_button, "sequence")
	check(c.selected_node().props.root.children[1] == {"type": "sequence", "children": []}, "The grouped add menu creates a composite child")
	before = c.selected_node().props.root
	await _type(f, editor.add_button, "see_enemy")
	check(c.selected_node().props.root.children[1].children[0] == {"type": "see_enemy", "max_distance": 0}, "The condition group supplies unlimited-distance default")
	await _undo(f, before, "Add child")
	await _select(f, editor, [1, 0])
	await f.type_text(editor.get_node("Parameters/Distance"), "12", true)
	check(c.selected_node().props.root.children[1].children[0].max_distance == 12, "Distance parameter accepts a strict integer")
	await _select(f, editor, [1])
	await _type(f, editor.add_button, "wait")
	check(c.selected_node().props.root.children[1].children[1] == {"type": "wait", "ticks": 1}, "The action group supplies wait's one-tick default")
	before = c.selected_node().props.root
	await f.click(editor.get_node("Order/Up"))
	check(c.selected_node().props.root.children[1].children[0].type == "wait", "Move up changes sibling order and keeps selection")
	await _undo(f, before, "Move up")
	before = c.selected_node().props.root
	await f.click(editor.get_node("Order/Down"))
	check(c.selected_node().props.root.children[1].children[1].type == "wait", "Move down restores sibling order")
	await _undo(f, before, "Move down")
	await _select(f, editor, [])
	for type in ["invert", "patrol"]:
		var node := c.selected_node()
		var history := c.active.history.state_id()
		await _type(f, editor.type_button, type)
		check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and editor.type_button.text == "类型：选择" and issues[0].code == "PROPERTY_RANGE", "An incompatible type change is rejected without dropping children: " + type)
	await _select(f, editor, [1])
	before = c.selected_node().props.root
	await f.click(editor.get_node("Operations/Remove"))
	check(c.selected_node().props.root.children.size() == 1, "Delete removes a complete nested subtree")
	await _undo(f, before, "Delete subtree")
	c.undo()
	await _select(f, editor, [1, 0])
	await _type(f, editor.type_button, "move_to")
	check(c.selected_node().props.root.children[1].children[0] == {"type": "move_to", "target": "home"}, "Move-to defaults to the initial position")
	await f.click(editor.get_node("Parameters/Target"))
	await f.menu_pick(editor.get_node("Parameters/Target").get_popup(), 0)
	before = c.selected_node().props.root
	await f.type_text(editor.get_node("Parameters/Cell/X"), "4", true)
	check(c.selected_node().props.root.children[1].children[0].cell == Vector2i(4, 0), "Cell target adds validated coordinate fields")
	await _undo(f, before, "Target coordinate")
	for text in ["32", "1e0", "-1", "4294967296"]:
		var node := c.selected_node()
		var history := c.active.history.state_id()
		await f.type_text(editor.get_node("Parameters/Cell/X"), text, true)
		check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and editor.get_node("Parameters/Cell/X").text == "4", "Invalid target coordinate restores the field/model/history: " + text)
	await f.click(editor.get_node("Parameters/Target"))
	await f.menu_pick(editor.get_node("Parameters/Target").get_popup(), 2)
	check(not c.selected_node().props.root.children[1].children[0].has("cell"), "Changing away from a fixed cell removes its conditional field")
	await _type(f, editor.type_button, "act")
	check(c.selected_node().props.root.children[1].children[0] == {"type": "act", "action": "wait"}, "Act defaults to wait")
	before = c.selected_node().props.root
	await f.click(editor.get_node("Parameters/Action"))
	await f.menu_pick(editor.get_node("Parameters/Action").get_popup(), 3)
	check(c.selected_node().props.root.children[1].children[0].action == "right", "The action parameter uses its registered choices")
	await _undo(f, before, "Action parameter")
	await _type(f, editor.type_button, "forget")
	check(c.selected_node().props.root.children[1].children[0].key == "last_enemy" and editor.get_node("Parameters/Key").get_item_text(0) == "last_enemy", "Memory parameter defaults to last_enemy")
	await _type(f, editor.type_button, "cooldown")
	await _type(f, editor.add_button, "patrol")
	await _select(f, editor, [1, 0])
	check(editor.add_button.disabled and c.selected_node().props.root.children[1].children[0].children == [{"type": "patrol"}], "An empty decorator accepts one child and then disables adding another")
	c.edit("All node presentation fixture", func(tx: SceneTransaction) -> void: tx.set_value(id, "root", BehaviorFixture.all_nodes()))
	await _select(f, editor, [])
	await _type(f, editor.add_button, "wander")
	check(c.selected_node().props.root.children.back() == {"type": "wander"}, "Actions menu adds the parameterless wander leaf")
	var types := {}
	var pending := [editor.tree.get_root()]
	while not pending.is_empty():
		var item: TreeItem = pending.pop_back()
		types[item.get_tooltip_text(0)] = item.get_text(0)
		pending.append_array(item.get_children())
	check(types.size() == 18 and types.wander == "游走" and types.at == "已到达 · (3, 2)" and types.wait == "等待 · 3 tick" and types.has_memory == "有记忆 · last_enemy", "The tree lists every registered node with Chinese names and parameter summaries")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		check(w.inspector.get_combined_minimum_size().x <= w.inspector.size.x and editor.tree.size.x <= w.inspector.size.x, "The tree and editing controls fit the window: " + str(dimensions))
	var deep := {"type": "patrol"}
	for index in 15: deep = {"type": "invert", "children": [deep]}
	c.edit("Deep tree fixture", func(tx: SceneTransaction) -> void: tx.set_value(id, "root", deep))
	await _select(f, editor, [])
	var node := c.selected_node()
	var history := c.active.history.state_id()
	await _type(f, editor.wrap_button, "sequence")
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and issues[0].code == "PROPERTY_RANGE", "Wrapping beyond sixteen levels is rejected atomically")
	var many := {"type": "selector", "children": []}
	for index in 199: many.children.append({"type": "patrol"})
	c.edit("Large tree fixture", func(tx: SceneTransaction) -> void: tx.set_value(id, "root", many))
	node = c.selected_node()
	history = c.active.history.state_id()
	await _type(f, editor.add_button, "patrol")
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and editor.tree.get_root().get_children().size() == 199, "Adding beyond two hundred nodes restores the entire tree")
	await _template(f, editor, 1)
	var actor := f.add_node(&"character")
	await frames()
	check(w.inspector.row_for("wander_area") != null and w.inspector.row_for("wander_inertia") != null, "Character Inspector displays both wander fields")
	c.edit("Behavior reference", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "behavior", id)
		tx.set_value(actor, "controller", "behaviorTree"))
	await f.click(w.menu_bar.run_button)
	c.select(id)
	editor = w.inspector.row_for("root").behavior_editor
	w.inspector_dock.set_current_index(0)
	await frames()
	check(editor.add_button.disabled and editor.wrap_button.disabled and editor.type_button.disabled and editor.template_button.disabled and editor.get_node("Operations/Remove").disabled, "Runtime keeps the tree inspectable and disables every edit operation")
	await _select(f, editor, [0, 0])
	check(not editor.get_node("Parameters/Distance").editable, "Runtime keeps node selection available while making parameters read-only")
	node = c.selected_node()
	history = c.active.history.state_id()
	await f.click(editor.template_button)
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and not editor.template_button.get_node("Menu").visible, "Real input cannot open a runtime template edit")
	await f.click(w.menu_bar.stop_button)
	check(not editor.type_button.disabled, "Ending runtime restores the editor")
	await f.finish("Behavior tree UI")
