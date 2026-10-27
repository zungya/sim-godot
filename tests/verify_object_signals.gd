extends VerifySuite

func _init() -> void: call_deferred("_run")

func _kv(f: UIFixture) -> KeyValuesEditor:
	return f.workspace.inspector.row_for("custom_properties").key_values_editor

func _kr(f: UIFixture, index: int) -> Control: return _kv(f).get_node("Rows").get_child(index)
func _begin(f: UIFixture, parent: String, type: String) -> void:
	await f.tree_click(parent, MOUSE_BUTTON_RIGHT)
	await f.menu_pick(f.workspace.tree_panel.context_menu, Array(NodeTypes.item_types_for(parent)).find(type))

func _object(f: UIFixture) -> void:
	var view := f.workspace.map_view
	var session := f.context.active
	var wall := f.add_node(&"terrain", "wall_preset")
	var camera := f.add_node(&"camera")
	f.context.edit("Overlap fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(wall, "cells", {Vector2i(2, 2): true})
		tx.set_value(camera, "position", Vector2i(2, 2)))
	var state := session.history.state_id()
	var count := session.document.ids().size()
	f.workspace.viewport_workspace.show_script()
	await _begin(f, "staticEntity", "object")
	await f.move(f.cell_point(view, Vector2i(2, 2)))
	check(not f.workspace.viewport_workspace.is_script_active() and f.context.placement != null and session.document.ids().size() == count and session.history.state_id() == state and view.tool.preview_markers()[0].shape == &"item", "Object creation starts pending in 2D with registered item preview and no model change")
	await f.pointer(f.cell_point(view, Vector2i(2, 2)))
	var id := f.context.selected_id()
	check(f.context.selected_node().type == &"object" and f.context.selected_node().props.position == Vector2i(2, 2) and f.context.placement == null and CanvasTools.available_for(f.context.cell_target()) == [&"select", &"move"], "One click places object over wall and camera with select plus move")
	f.context.undo()
	check(not session.document.has(id) and session.history.state_id() == state, "Object creation is one undo step")
	f.context.redo()
	f.context.select(id)
	await frames()
	await f.click(f.workspace.toolbar.tool_buttons.move)
	await f.pointer(f.cell_point(view, Vector2i(4, 3)))
	check(f.context.selected_node().props.position == Vector2i(4, 3), "Object click movement commits its cell")
	f.context.undo()
	check(f.context.selected_node().props.position == Vector2i(2, 2), "Object movement is one undo step")
	await _begin(f, "staticEntity", "object")
	await f.pointer(f.cell_point(view, Vector2i(2, 2)))
	check(f.context.selected_id() != id and f.context.selected_node().props.position == Vector2i(2, 2), "Another object can share the same occupied cell")
	f.context.select("grid")
	await f.pointer(f.marker_point(view, id))
	check(f.context.selected_node().type == &"object", "Select tool picks the visible item marker")
	f.context.select(id)
	await frames()
	f.context.edit("Item display", func(tx: SceneTransaction) -> void:
		tx.set_value(id, "position", Vector2i(5, 3))
		tx.set_value(id, "color", Color(0.2, 0.8, 0.4))
		tx.set_value(id, "opacity", 0.5)
		SceneOps.set_visible(tx, "image", false)
		SceneOps.set_visible(tx, "grid", false))
	await f.move(Vector2(5, 5))
	await frames()
	if f.native:
		var pixel := root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(5, 3))))
		check(absf(pixel.r - 0.1) < 0.025 and absf(pixel.g - 0.4) < 0.025 and absf(pixel.b - 0.2) < 0.025, "Native item icon uses its own color and opacity")
	f.context.edit("Hide object", SceneOps.set_visible.bind(id, false))
	check(view.scene.marker_at(Vector2i(5, 3)).is_empty() and f.workspace.toolbar.tool_buttons.move.disabled, "Hidden objects cannot be picked or moved")
	f.context.edit("Show object", SceneOps.set_visible.bind(id, true))
	await _begin(f, "staticEntity", "object")
	state = session.history.state_id()
	f.key(KEY_ESCAPE)
	check(f.context.placement == null and session.history.state_id() == state, "Esc cancels pending object without history")
	await _begin(f, "staticEntity", "object")
	f.context.select("grid")
	check(f.context.placement == null, "Node selection cancels pending object")
	await _begin(f, "staticEntity", "object")
	f.add_map("Area")
	check(f.context.placement == null and session.document.node(id).props.position == Vector2i(5, 3), "Map switching cancels pending object")

func _area(f: UIFixture) -> void:
	var id := f.add_node(&"area")
	await frames()
	check(CanvasTools.available_for(f.context.cell_target()).size() == 7, "Area exposes select and all six selection tools")
	var cases := [
		[&"terrain_brush", [Vector2i(2, 2), Vector2i(3, 2)], 2],
		[&"terrain_line", [Vector2i(4, 2), Vector2i(6, 2)], 5],
		[&"terrain_rect", [Vector2i(2, 4), Vector2i(3, 5)], 9],
		[&"terrain_rect_outline", [Vector2i(6, 4), Vector2i(8, 6)], 17],
		[&"terrain_erase", [Vector2i(2, 2)], 16],
		[&"terrain_erase_rect", [Vector2i(2, 4), Vector2i(3, 5)], 12]]
	for item in cases:
		await f.click(f.workspace.toolbar.tool_buttons[item[0]])
		var points: Array[Vector2i] = []
		points.assign(item[1])
		await f.drag(f.workspace.map_view, points)
		check(f.context.selected_node().props.cells.size() == item[2], "Area real gesture: %s expected %d got %s tool %s" % [item[0], item[2], f.context.selected_node().props.cells, f.context.tool])
	var original := f.context.selected_node()
	f.context.edit("Trim area", SceneOps.resize_grid.bind(4, 4))
	check(f.context.selected_node().props.cells == {Vector2i(3, 2): true}, "Grid shrink trims area in the same transaction")
	f.context.undo()
	check(is_same(original, f.context.selected_node()) and f.context.active.document.grid_size() == Vector2i(32, 24), "One undo restores area and grid")
	check(CellOccupancy.layer_bits(f.context.active.document.node(id)) == 0, "Area never occupies cells")

func _properties(f: UIFixture) -> void:
	var id := f.add_node(&"object")
	await frames()
	await f.click(_kv(f).get_node("Add"))
	await f.click(_kv(f).get_node("Add"))
	check(f.context.selected_node().props.custom_properties == [{"key": "property", "value": ""}, {"key": "property_2", "value": ""}], "Add creates unique keys and empty values: " + str(f.context.selected_node().props.custom_properties))
	await f.type_text(_kr(f, 0).get_node("Header/Key"), "type", true)
	await f.type_text(_kr(f, 0).get_node("Value"), " medkit ", true)
	check(f.context.selected_node().props.custom_properties[0] == {"key": "type", "value": " medkit "}, "Property name and value commit on Enter, preserving value spaces")
	var original := f.context.selected_node()
	var state := f.context.active.history.state_id()
	for invalid in ["", "type", " key", "key ", "x".repeat(65)]:
		await f.type_text(_kr(f, 1).get_node("Header/Key"), invalid, true)
		check(is_same(original, f.context.selected_node()) and f.context.active.history.state_id() == state and _kr(f, 1).get_node("Header/Key").text == "property_2", "Invalid property key restores its input without history: " + invalid)
	await f.type_text(_kr(f, 1).get_node("Value"), "v".repeat(257), true)
	check(is_same(original, f.context.selected_node()) and _kr(f, 1).get_node("Value").text.is_empty(), "Oversized property value is rejected and restored")
	await f.click(_kr(f, 1).get_node("Header/Up"))
	check(f.context.selected_node().props.custom_properties[0].key == "property_2", "Property Up changes order")
	f.context.undo()
	check(is_same(original, f.context.selected_node()), "Property reorder is exactly one undo step")
	await f.click(_kr(f, 0).get_node("Header/Down"))
	check(f.context.selected_node().props.custom_properties[1].key == "type", "Property Down changes order")
	f.context.undo()
	await f.click(_kr(f, 1).get_node("Header/Remove"))
	check(f.context.selected_node().props.custom_properties.size() == 1, "Property Remove deletes only its row")
	f.context.undo()
	check(is_same(original, f.context.selected_node()), "Property removal is exactly one undo step")
	await f.type_text(_kr(f, 0).get_node("Value"), "focus exit")
	await f.click(_kr(f, 0).get_node("Header/Key"))
	check(f.context.selected_node().props.custom_properties[0].value == "focus exit", "Property value commits on focus exit")
	await f.type_text(_kr(f, 0).get_node("Value"), "node switch")
	f.context.select("grid")
	check(f.context.active.document.node(id).props.custom_properties[0].value == "node switch", "Pending property commits before programmatic node selection")
	f.context.select(id)
	await frames()
	await f.type_text(_kr(f, 0).get_node("Value"), "map switch")
	var previous := f.context.active
	f.add_map("Signals")
	check(previous.document.node(id).props.custom_properties[0].value == "map switch", "Pending property commits to the original map before switching maps")
	f.context.activate(previous)
	f.context.select(id)
	await frames()
	await f.type_text(_kr(f, 0).get_node("Value"), "apply")
	f.workspace.script_controller.apply()
	check(f.context.selected_node().props.custom_properties[0].value == "apply", "Apply commits the focused property field")
	await f.type_text(_kr(f, 0).get_node("Value"), "saved")
	check(f.workspace.project_controller.save() and f.context.selected_node().props.custom_properties[0].value == "saved", "Save commits the focused property field")
	var loaded := ProjectStorage.load_project(f.folder)
	check(loaded.diagnostics.is_empty() and loaded.scenes.filter(func(scene: SceneSnapshot) -> bool: return scene.uid == previous.uid)[0].document.node(id).props.custom_properties[0].value == "saved", "Committed property survives project reload")
	f.context.edit("Full properties", func(tx: SceneTransaction) -> void:
		var values: Array = []
		for index in 100: values.append({"key": "k%d" % index, "value": ""})
		tx.set_value(id, "custom_properties", values))
	check(_kv(f).get_node("Rows").get_child_count() == 100 and _kv(f).get_node("Add").disabled, "Property Add is disabled at 100 rows")
	f.context.undo()

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	await _object(f)
	await _area(f)
	await _properties(f)
	await f.finish("Object signals")
