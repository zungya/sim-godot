extends VerifySuite

func _init() -> void: call_deferred("_run")

func _actions(f: UIFixture) -> ActionListEditor:
	return f.workspace.inspector.row_for("actions").actions_editor

func _ar(f: UIFixture, index: int) -> Control: return _actions(f).get_node("Rows").get_child(index)

func _begin(f: UIFixture) -> void:
	await f.tree_click("dynamicEntity", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(f.workspace.tree_panel.context_menu, Array(NodeTypes.item_types_for("dynamicEntity")).find("character"))

func _option(f: UIFixture, control: OptionButton, index: int) -> void:
	await f.click(control)
	await f.menu_pick(control.get_popup(), index)

func _place(f: UIFixture) -> String:
	var view := f.workspace.map_view
	var wall := f.add_node(&"terrain", "wall_preset")
	var door := f.add_node(&"terrain", "entrance_preset")
	var ground := f.add_node(&"terrain", "ground_preset")
	var camera := f.add_node(&"camera")
	var object := f.add_node(&"object")
	f.context.edit("Placement fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(wall, "cells", {Vector2i(2, 2): true})
		tx.set_value(door, "cells", {Vector2i(3, 2): true})
		tx.set_value(ground, "cells", {Vector2i(4, 2): true})
		tx.set_value(camera, "position", Vector2i(4, 2))
		tx.set_value(object, "position", Vector2i(4, 2)))
	var session := f.context.active
	var state := session.history.state_id()
	var count := session.document.ids().size()
	f.workspace.viewport_workspace.show_script()
	await _begin(f)
	await f.move(f.cell_point(view, Vector2i(4, 2)))
	check(f.context.placement != null and not f.workspace.viewport_workspace.is_script_active() and view.tool.preview_markers()[0].shape == &"person" and session.history.state_id() == state and session.document.ids().size() == count, "Character menu starts pending person preview without node or history")
	for cell in [Vector2i(2, 2), Vector2i(3, 2)]:
		await f.pointer(f.cell_point(view, cell))
		check(f.context.placement != null and session.history.state_id() == state and view.navigation_hint.text.contains(session.document.node(wall if cell.x == 2 else door).props.name), "Wall and closed door block character placement with occupant name")
	await f.pointer(f.cell_point(view, Vector2i(4, 2)))
	var id := f.context.selected_id()
	check(f.context.selected_node().type == &"character" and f.context.selected_node().props.position == Vector2i(4, 2) and f.context.placement == null and CanvasTools.available_for(f.context.cell_target()) == [&"select", &"move", &"route"], "Character can share ground, camera and object; exposes select, move and route")
	f.context.undo()
	check(not session.document.has(id) and session.history.state_id() == state, "Character creation is one undo step")
	f.context.redo()
	f.context.select(id)
	await frames()
	await f.click(f.workspace.toolbar.tool_buttons.move)
	await f.pointer(f.cell_point(view, Vector2i(6, 3)))
	check(f.context.selected_node().props.position == Vector2i(6, 3), "Character moves to the clicked cell")
	f.context.undo()
	check(f.context.selected_node().props.position == Vector2i(4, 2), "Character movement is one undo step")
	await _begin(f)
	await f.pointer(f.cell_point(view, Vector2i(4, 2)))
	check(f.context.placement != null and view.navigation_hint.text.contains(session.document.node(id).props.name), "Another character blocks pending creation")
	f.key(KEY_ESCAPE)
	check(f.context.placement == null, "Esc cancels character creation")
	await _begin(f)
	f.context.select("grid")
	check(f.context.placement == null, "Selection switching cancels pending character")
	await f.pointer(f.marker_point(view, id))
	check(f.context.selected_id() == id, "Select picks the person marker above camera and item")
	return id

func _fields(f: UIFixture, id: String) -> void:
	var inspector := f.workspace.inspector
	check(inspector.row_for("faction").options.get_item_text(0) == "Red" and inspector.row_for("faction").options.get_item_text(1) == "Blue", "Faction labels are red and blue teams")
	await _option(f, inspector.row_for("faction").options, 1)
	check(f.context.selected_node().props.faction == "blue", "Faction selection stores the registered enum")
	for field in ["vision_range", "vision_angle", "awareness_range", "quota"]:
		# Filtering opens the relevant registered group.
		await f.type_text(inspector.filter_edit, field)
		var row := inspector.row_for(field)
		var original := f.context.selected_node()
		var state := f.context.active.history.state_id()
		var spec := NodeTypes.spec(&"character", field)
		for invalid in [str(int(spec.min_value) - 1), str(int(spec.max_value) + 1), "1.5", "oops"]:
			await f.type_text(row.integer_edit, invalid, true)
			check(is_same(original, f.context.selected_node()) and f.context.active.history.state_id() == state and row.integer_edit.text == str(original.props[field]) and f.workspace.status_bar.msg_lbl.text.contains(spec.label), "Strict integer rejection preserves model/history, restores text and names its label: " + field)
		await f.type_text(row.integer_edit, str(int(spec.max_value)), true)
		check(f.context.selected_node().props[field] == int(spec.max_value), "Strict input accepts its inclusive upper bound: " + field)
		f.context.undo()
		check(is_same(original, f.context.selected_node()), "Integer edit is one undo step: " + field)
	await f.type_text(inspector.filter_edit, "controller")
	check(inspector.row_for("controller").options.get_item_text(1) == "FormatInput(resp)" and inspector.row_for("controller").options.get_item_text(2) == "behaviorTree", "Controller labels come from registration")
	await _option(f, inspector.row_for("controller").options, 1)
	check(f.context.selected_node().props.controller == "formatInput", "Controller selection stores data without execution")
	await f.type_text(inspector.filter_edit, "actions")
	check(_actions(f).get_node("Rows").get_child_count() == 5 and _ar(f, 4).get_node("Remove").disabled, "Default Action contains five directions/wait and wait cannot be removed")
	await f.click(_actions(f).add_button)
	check(_actions(f).menu.item_count == 3 and _actions(f).menu.get_item_metadata(0) == "pick" and _actions(f).menu.get_item_metadata(1) == "destroy", "Action Add only lists unused fixed actions")
	await f.menu_pick(_actions(f).menu, 1)
	check(f.context.selected_node().props.actions.back() == {"name": "destroy"} and _ar(f, 5).get_node("TargetCost").visible and not _ar(f, 5).get_node("Quota").visible, "Destroy has no local quota and displays target-owned cost")
	f.context.undo()
	check(f.context.selected_node().props.actions.size() == 5, "Action addition is one undo step")
	f.context.redo()
	await f.click(_actions(f).add_button)
	await f.menu_pick(_actions(f).menu, 0)
	check(f.context.selected_node().props.actions[5] == {"name": "pick", "quota": 1} and not _actions(f).add_button.disabled, "Pick inserts before destroy in fixed order")
	await f.click(_actions(f).add_button)
	await f.menu_pick(_actions(f).menu, 0)
	check(f.context.selected_node().props.actions.back() == {"name": "jump"} and _ar(f, 7).get_node("TargetCost").text == "Set by jump" and not _ar(f, 7).get_node("Quota").visible and _actions(f).add_button.disabled, "Jump is last, has target-owned cost and exhausts the Add menu")
	var original := f.context.selected_node()
	var state := f.context.active.history.state_id()
	for invalid in ["0", "101", "1.5", "true", "wrong"]:
		await f.type_text(_ar(f, 5).get_node("Quota"), invalid, true)
		check(is_same(original, f.context.selected_node()) and f.context.active.history.state_id() == state and _ar(f, 5).get_node("Quota").text == "1", "Illegal Action quota restores input without model/history changes")
	await f.type_text(_ar(f, 5).get_node("Quota"), "7", true)
	check(f.context.selected_node().props.actions[5].quota == 7, "Action quota input writes the row")
	f.context.undo()
	check(is_same(original, f.context.selected_node()), "Action quota edit is one undo step")
	await f.click(_ar(f, 0).get_node("Remove"))
	check(f.context.selected_node().props.actions[0].name == "down" and not _actions(f).add_button.disabled, "Direction actions may be removed")
	f.context.undo()
	check(is_same(original, f.context.selected_node()), "Action removal is one undo step")
	await f.type_text(_ar(f, 0).get_node("Quota"), "3")
	f.context.select("grid")
	check(f.context.active.document.node(id).props.actions[0].quota == 3, "Pending Action text commits before node selection")
	f.context.select(id)
	await frames()
	await f.type_text(_ar(f, 0).get_node("Quota"), "4")
	check(f.workspace.project_controller.save() and f.context.selected_node().props.actions[0].quota == 4, "Save commits pending Action cost")
	await f.type_text(inspector.filter_edit, "")

func _priority(f: UIFixture, id: String) -> void:
	var created := PackedStringArray()
	f.context.edit("Second character", func(tx: SceneTransaction) -> void:
		var added := tx.add_node("dynamicEntity", &"character")
		created.append(added.id)
		tx.set_value(added.id, "position", Vector2i(6, 3)))
	var second := created[0]
	check(f.context.active.document.node(second).props.action_priority == 2, "Second character receives the smallest free priority")
	await f.type_text(f.workspace.inspector.filter_edit, "action_priority")
	var row := f.workspace.inspector.row_for("action_priority")
	check(row.options.item_count == 10 and row.options.get_item_text(0).contains(f.context.selected_node().props.name) and row.options.get_item_text(1).contains(f.context.active.document.node(second).props.name) and row.options.get_item_text(2).contains("Available"), "Priority options display every owner and free number")
	var before := f.context.selected_node()
	var other := f.context.active.document.node(second)
	await _option(f, row.options, 1)
	check(f.context.selected_node().props.action_priority == 2 and f.context.active.document.node(second).props.action_priority == 1, "Selecting occupied Priority swaps both characters")
	f.context.undo()
	check(is_same(before, f.context.selected_node()) and is_same(other, f.context.active.document.node(second)), "One undo restores both exact frozen characters")
	f.context.redo()
	f.context.edit("Rename priority owner", SceneOps.rename.bind(second, "巡逻角色"))
	check(row.options.get_item_text(0).contains("巡逻角色"), "Renamed owner refreshes Priority options")
	f.context.edit("Ten characters", func(tx: SceneTransaction) -> void:
		for index in range(3, 11):
			var added := tx.add_node("dynamicEntity", &"character")
			tx.set_value(added.id, "position", Vector2i(index, 5)))
	await f.tree_click("dynamicEntity", MOUSE_BUTTON_RIGHT)
	var menu := f.workspace.tree_panel.context_menu
	var index := Array(NodeTypes.item_types_for("dynamicEntity")).find("character")
	check(menu.is_item_disabled(index) and menu.get_item_tooltip(index).contains("10"), "Character creation is disabled with a reason at ten")
	f.key(KEY_ESCAPE, 0, false, menu)
	f.context.select(id)
	await f.type_text(f.workspace.inspector.filter_edit, "action_priority")
	await _option(f, f.workspace.inspector.row_for("action_priority").options, 9)
	check(f.context.selected_node().props.action_priority == 10 and f.context.active.document.node("character_10").props.action_priority == 2, "With ten occupied values, Priority can still swap")
	f.context.undo()
	check(f.context.selected_node().props.action_priority == 2, "Full priority swap remains one undo step")
	await f.type_text(f.workspace.inspector.filter_edit, "")

func _jump_cost(f: UIFixture) -> void:
	f.add_node(&"jump")
	await frames()
	var row := f.workspace.inspector.row_for("quota_cost")
	var original := f.context.selected_node()
	var state := f.context.active.history.state_id()
	for invalid in ["0", "101", "1.5", "oops"]:
		await f.type_text(row.integer_edit, invalid, true)
		check(is_same(original, f.context.selected_node()) and f.context.active.history.state_id() == state and row.integer_edit.text == "1" and f.workspace.status_bar.msg_lbl.text.contains("QuotaCost"), "Jump QuotaCost rejects invalid input without clamping and uses its label")
	await f.type_text(row.integer_edit, "100", true)
	check(f.context.selected_node().props.quota_cost == 100, "Jump QuotaCost accepts its upper boundary")
	f.context.undo()
	check(is_same(original, f.context.selected_node()), "Jump quota cost is one undo step")

func _render(f: UIFixture, id: String) -> void:
	f.context.select(id)
	f.context.edit("Person pixels", func(tx: SceneTransaction) -> void:
		tx.set_value(id, "position", Vector2i(10, 10))
		tx.set_value(id, "color", Color(0.2, 0.8, 0.4))
		tx.set_value(id, "opacity", 0.5)
		SceneOps.set_visible(tx, "image", false)
		SceneOps.set_visible(tx, "grid", false))
	var view := f.workspace.map_view
	var state := view.capture_view()
	state.zoom = 4.0
	state.fit = false
	state.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(10.5, 10.5) * view.document.cell_px() * state.zoom
	view.restore_view(state)
	await f.move(Vector2(5, 5))
	await frames()
	if f.native:
		var center := f.cell_point(view, Vector2i(10, 10))
		var pixel := root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * center))
		var expected := Color.BLACK.blend(Color(0.2, 0.8, 0.4, MapScene.VISION_FILL_ALPHA)).blend(Color(0.2, 0.8, 0.4, 0.5))
		check(absf(pixel.r - expected.r) < 0.025 and absf(pixel.g - expected.g) < 0.025 and absf(pixel.b - expected.b) < 0.025, "Native person body uses its own color and opacity: " + str(pixel))
		var image := root.get_texture().get_image()
		var above := Vector2i(root.get_final_transform() * (center + Vector2(0, -14)))
		var right := Vector2i(root.get_final_transform() * (center + Vector2(17, 0)))
		check(image.get_pixelv(above).g > 0.2 and image.get_pixelv(right).g < 0.8 * MapScene.VISION_FILL_ALPHA + 0.025, "Up-facing indicator appears above the person")
	f.context.edit("Face right", func(tx: SceneTransaction) -> void: tx.set_value(id, "facing", "right"))
	await frames()
	if f.native:
		var center := f.cell_point(view, Vector2i(10, 10))
		var image := root.get_texture().get_image()
		check(image.get_pixelv(Vector2i(root.get_final_transform() * (center + Vector2(14, 0)))).g > 0.2 and image.get_pixelv(Vector2i(root.get_final_transform() * (center + Vector2(0, -17)))).g < 0.8 * MapScene.VISION_FILL_ALPHA + 0.025, "Changing facing moves the indicator to the right")
	f.context.edit("Hide character", SceneOps.set_visible.bind(id, false))
	check(view.scene.marker_at(Vector2i(10, 10)).is_empty() and f.workspace.toolbar.tool_buttons.move.disabled, "Hidden characters have no marker and cannot move")
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		await frames()
		var scroll: ScrollContainer = f.workspace.inspector.get_node("Scroll")
		check(scroll.get_h_scroll_bar().max_value <= scroll.size.x + 1, "Character controls fit the Inspector at " + str(size))
	f.context.close_project()
	check(f.context.active == null, "Character bindings release on close")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var id := await _place(f)
	await _fields(f, id)
	await _priority(f, id)
	await _jump_cost(f)
	await _render(f, id)
	await f.finish("Character phase 1")
