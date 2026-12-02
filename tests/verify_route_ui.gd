extends VerifySuite

func _init() -> void: call_deferred("_run")

func _undo(f: UIFixture, before: Array, label: String) -> void:
	var after: Array = f.context.selected_node().props.route
	f.context.undo()
	var restored: bool = f.context.selected_node().props.route == before
	f.context.redo()
	check(restored and f.context.selected_node().props.route == after, label + " is one undo step and redoes exactly")

func _pixel(f: UIFixture, image: Image, point: Vector2) -> Color:
	return image.get_pixelv(Vector2i(root.get_final_transform() * point))

func _gold(color: Color) -> bool:
	return color.r > 0.9 and color.g > 0.68 and color.b < 0.55

func _canvas_pixels(f: UIFixture, actor: String) -> void:
	var c := f.context
	var view := f.workspace.map_view
	await frames(4)
	var entries := view.scene.route_entries()
	check(entries.map(func(entry: Dictionary) -> int: return entry.number) == [1, 2, 3], "Canvas route entries preserve numbered point order")
	if not f.native: return
	var image := root.get_texture().get_image()
	var line := f.cell_point(view, Vector2i(9, 7))
	var closure := f.cell_point(view, Vector2i(9, 9))
	var center := f.cell_point(view, Vector2i(11, 7))
	var digits := 0
	for x in range(-5, 6):
		for y in range(-6, 6):
			var color := _pixel(f, image, center + Vector2(x, y))
			if color.r > 0.85 and color.g > 0.85 and color.b > 0.85: digits += 1
	check(_gold(_pixel(f, image, line)) and _gold(_pixel(f, image, closure)) and _gold(_pixel(f, image, center + Vector2(10, 0))) and digits > 5, "Native pixels show numbered circles, a route segment and loop closure")
	c.edit("Pingpong preview", func(tx: SceneTransaction) -> void: tx.set_value(actor, "route_mode", "pingpong"))
	await frames(4)
	image = root.get_texture().get_image()
	check(_gold(_pixel(f, image, line)) and not _gold(_pixel(f, image, closure)), "Native pingpong route keeps consecutive segments and removes the loop closure")
	c.undo()

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var view := w.map_view
	var actor := f.add_node(&"character")
	c.edit("Position actor", func(tx: SceneTransaction) -> void: tx.set_value(actor, "position", Vector2i(2, 2)))
	await f.type_text(w.inspector.filter_edit, "route")
	var editor := w.inspector.row_for("route").route_editor
	check(w.toolbar.tool_buttons.route.visible and not w.toolbar.tool_buttons.route.disabled and editor.get_node("Empty").visible and &"route" in CanvasTools.available_for(CellTarget.all_for_node(c.selected_node())[0]), "Selecting a character exposes the route tool and empty Inspector list; single/all target addresses agree")
	var before: Array = []
	var issues: Array[Diagnostic] = []
	c.edit_rejected.connect(func(value: Array[Diagnostic]) -> void: issues.assign(value))
	await f.click(w.toolbar.tool_buttons.route)
	for cell in [Vector2i(7, 7), Vector2i(11, 7), Vector2i(11, 11)]:
		before = c.selected_node().props.route
		await f.pointer(f.cell_point(view, cell))
		check(c.selected_node().props.route.size() == before.size() + 1 and c.selected_node().props.route.back() == {"cell": cell, "wait": 0}, "Canvas click appends a point with zero dwell: " + str(cell))
		await _undo(f, before, "Append route point")
	await _canvas_pixels(f, actor)
	before = c.selected_node().props.route
	await f.drag(view, [Vector2i(11, 7), Vector2i(12, 7), Vector2i(13, 8)])
	check(c.selected_node().props.route.size() == 3 and c.selected_node().props.route[1].cell == Vector2i(13, 8), "Dragging an existing point moves it without appending or leaving a trail")
	await _undo(f, before, "Move route point")
	var node := c.selected_node()
	var history := c.active.history.state_id()
	var start := f.cell_point(view, Vector2i(13, 8))
	await f.move(start)
	f.mouse_button(start, true)
	await f.move(f.cell_point(view, Vector2i(14, 9)), root, Vector2.ZERO, true)
	check(view.tool.active and view.scene.route_entries()[1].cell == Vector2i(14, 9) and is_same(node, c.selected_node()), "A route drag previews its candidate without changing the frozen model")
	f.key(KEY_ESCAPE)
	f.mouse_button(start, false)
	check(not view.tool.active and is_same(node, c.selected_node()) and history == c.active.history.state_id() and view.scene.route_entries()[1].cell == Vector2i(13, 8), "Esc cancels the complete route gesture and preserves history")
	await f.move(start)
	f.mouse_button(start, true)
	w.viewport_workspace.show_script()
	f.mouse_button(start, false)
	await f.pointer(start)
	check(not view.tool.active and is_same(node, c.selected_node()) and history == c.active.history.state_id(), "Entering Script cancels route previews and hidden canvas input cannot edit")
	w.viewport_workspace.show_2d()
	await frames()
	before = c.selected_node().props.route
	await f.type_text(editor.get_node("Rows").get_child(1).get_node("Wait/Edit"), "3", true)
	check(c.selected_node().props.route[1].wait == 3, "Inspector submits the selected point's dwell tick")
	await _undo(f, before, "Dwell change")
	for text in ["1.0", "-1", "10001", "bad"]:
		node = c.selected_node()
		history = c.active.history.state_id()
		await f.type_text(editor.get_node("Rows").get_child(1).get_node("Wait/Edit"), text, true)
		check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and editor.get_node("Rows").get_child(1).get_node("Wait/Edit").text == "3" and issues[0].field.begins_with("properties.route[1].wait"), "Invalid dwell restores the field/model/history: " + text)
	before = c.selected_node().props.route
	await f.type_text(editor.get_node("Rows").get_child(1).get_node("Cell/X"), "12", true)
	check(c.selected_node().props.route[1].cell == Vector2i(12, 8) and c.selected_node().props.route[1].wait == 3, "Inspector coordinate editing retains the point's dwell")
	await _undo(f, before, "Route coordinate")
	for text in ["32", "-1", "2e0", "4294967296"]:
		node = c.selected_node()
		history = c.active.history.state_id()
		await f.type_text(editor.get_node("Rows").get_child(1).get_node("Cell/X"), text, true)
		check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and editor.get_node("Rows").get_child(1).get_node("Cell/X").text == "12", "Invalid route coordinate restores field/model/history: " + text)
	before = c.selected_node().props.route
	await f.click(editor.get_node("Rows").get_child(1).get_node("Header/Up"))
	check(c.selected_node().props.route[0].cell == Vector2i(12, 8) and c.selected_node().props.route[0].wait == 3, "Moving a point up retains its coordinates and dwell")
	await _undo(f, before, "Route move up")
	before = c.selected_node().props.route
	await f.click(editor.get_node("Rows").get_child(0).get_node("Header/Down"))
	check(c.selected_node().props.route[1].cell == Vector2i(12, 8), "Moving down reorders the complete point")
	await _undo(f, before, "Route move down")
	before = c.selected_node().props.route
	await f.click(editor.get_node("Rows").get_child(1).get_node("Header/Remove"))
	check(c.selected_node().props.route.size() == 2, "Inspector deletes the requested route point")
	await _undo(f, before, "Delete route point")
	before = c.selected_node().props.route
	await f.click(editor.get_node("Clear"))
	check(c.selected_node().props.route.is_empty() and editor.get_node("Empty").visible, "Clear removes the complete route")
	await _undo(f, before, "Clear route")
	c.undo()
	c.undo()
	check(c.selected_node().props.route.size() == 3, "Undoing clear and delete restores the complete route")
	before = c.selected_node().props.route
	c.edit("Coincident route points", func(tx: SceneTransaction) -> void: tx.set_value(actor, "route", [{"cell": Vector2i(7, 7), "wait": 1}, {"cell": Vector2i(11, 7), "wait": 0}, {"cell": Vector2i(7, 7), "wait": 3}]))
	await f.drag(view, [Vector2i(7, 7), Vector2i(8, 8)])
	check(c.selected_node().props.route[0] == {"cell": Vector2i(7, 7), "wait": 1} and c.selected_node().props.route[2] == {"cell": Vector2i(8, 8), "wait": 3}, "Overlapping route points drag the topmost visible number and retain the chosen point's dwell")
	c.undo()
	c.undo()
	check(c.selected_node().props.route == before, "Coincident-point editing remains reversible without altering route order")
	# Keep an out-of-grid cell inside the canvas, so this is a rejected edit, not an outside release.
	var state := view.capture_view()
	state.zoom = 1.0
	state.fit = false
	state.cam = Vector2(40, 40)
	view.restore_view(state)
	node = c.selected_node()
	history = c.active.history.state_id()
	await f.pointer(f.cell_point(view, Vector2i(32, 2)))
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and not view.tool.active and issues[0].field == "properties.route[3].cell", "Out-of-grid canvas append is rejected atomically: %s / %s / %s / %s / %s" % [is_same(node, c.selected_node()), history == c.active.history.state_id(), view.tool.active, issues[0].field, view.tool.id])
	await f.drag(view, [Vector2i(7, 7), Vector2i(-1, 7)])
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and view.scene.route_entries()[0].cell == Vector2i(7, 7), "Out-of-grid point movement restores the original route")
	var many: Array = []
	for index in 100: many.append({"cell": Vector2i(index % 32, index / 32), "wait": 0})
	c.edit("Route limit fixture", func(tx: SceneTransaction) -> void: tx.set_value(actor, "route", many))
	node = c.selected_node()
	history = c.active.history.state_id()
	await f.pointer(f.cell_point(view, Vector2i(20, 10)))
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id() and issues[0].code == "PROPERTY_RANGE", "The canvas rejects a 101st route point without altering history")
	c.undo()
	c.edit("Hide route owner", SceneOps.set_visible.bind(actor, false))
	check(w.toolbar.tool_buttons.route.disabled and view.scene.route_entries().is_empty(), "Hidden character disables the route tool and removes route geometry")
	node = c.selected_node()
	history = c.active.history.state_id()
	await f.pointer(f.cell_point(view, Vector2i(20, 10)))
	check(is_same(node, c.selected_node()) and history == c.active.history.state_id(), "Real canvas input cannot change a hidden character's route")
	c.undo()
	c.edit("Hide route ancestor", SceneOps.set_visible.bind("dynamicEntity", false))
	check(w.toolbar.tool_buttons.route.disabled and view.scene.route_entries().is_empty(), "Inherited hiding disables route edits and drawing")
	c.undo()
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		check(w.inspector.get_combined_minimum_size().x <= w.inspector.size.x and w.toolbar.get_combined_minimum_size().x <= w.toolbar.size.x, "Route controls and toolbar fit the window: " + str(dimensions))
	# A behavior actor observes a fixed enemy; the attached, not yet started run freezes the first decision for inspection.
	var enemy := f.add_node(&"character")
	c.edit("Runtime route fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(enemy, "position", Vector2i(14, 7))
		tx.set_value(enemy, "faction", "blue")
		tx.set_value(enemy, "controller", "formatInput")
		BehaviorFixture.assign(tx, actor)
		tx.set_value("behaviorTree", "name", "巡逻守卫")
		tx.set_value(actor, "observation_level", "global")
		tx.set_value(actor, "route", [{"cell": Vector2i(7, 7), "wait": 0}, {"cell": Vector2i(11, 7), "wait": 0}, {"cell": Vector2i(11, 11), "wait": 0}]))
	c.select(actor)
	check(w.project_controller.save(), "Edited behavior and route save through the project boundary")
	var loaded := ProjectStorage.load_project(f.folder).scenes[0].document
	check(loaded.node(actor).props.route == c.selected_node().props.route, "Edited routes reopen with their exact order, coordinates and dwell")
	var baseline := f.snapshot(c.active.document)
	history = c.active.history.state_id()
	var link_panel := SimulationPanelFixture.new(self)
	c.simulation_port = link_panel.port
	await f.click(w.menu_bar.run_button)
	await link_panel.accept()
	c.select(actor)
	await frames(4)
	var panel := w.simulation_panel
	check(panel.behavior_label.visible and panel.behavior_label.text == "Behavior tree: 巡逻守卫" and panel.path_label.text == "Running: Selector › Sequence › Chase" and panel.memory_label.text == "Memory: last_enemy = (14, 7)", "Runtime selection shows tree name, registered running path and current memory: %s / %s / %s" % [panel.behavior_label.text, panel.path_label.text, panel.memory_label.text])
	var snapshot := c.simulation.kernel.behavior_state(actor)
	snapshot.path.clear()
	snapshot.memory.clear()
	check(not c.simulation.kernel.behavior_state(actor).path.is_empty() and c.simulation.kernel.behavior_state(actor).memory.last_enemy == Vector2i(14, 7), "The public behavior snapshot cannot mutate live execution state")
	check(view.scene.route_entries().size() == 3, "Runtime retains the selected character route")
	if f.native:
		var image := root.get_texture().get_image()
		check(_gold(_pixel(f, image, f.cell_point(view, Vector2i(9, 7)))) and _gold(_pixel(f, image, f.cell_point(view, Vector2i(9, 9)))), "Native runtime canvas retains the route and loop closure")
	w.inspector_dock.set_current_index(0)
	await f.type_text(w.inspector.filter_edit, "route")
	editor = w.inspector.row_for("route").route_editor
	check(editor.get_node("Clear").disabled and not editor.get_node("Rows").get_child(0).get_node("Wait/Edit").editable and not w.toolbar.tool_buttons.route.visible, "Runtime disables route list editing and the route tool")
	await f.click(editor.get_node("Clear"))
	check(f.snapshot(c.active.document) == baseline and c.active.history.state_id() == history, "Runtime route input preserves the editable scene and history")
	c.select(enemy)
	check(not panel.behavior_label.visible and not panel.path_label.visible and not panel.memory_label.visible, "Selecting another controller clears behavior state presentation")
	await f.click(w.menu_bar.stop_button)
	link_panel.close()
	c.select(actor)
	check(not w.inspector.row_for("route").route_editor.get_node("Clear").disabled, "Ending runtime restores route editing")
	await f.finish("Route UI")
