extends VerifySuite

func _init() -> void: call_deferred("_run")

func _rows(f: UIFixture) -> VBoxContainer:
	return f.workspace.inspector.row_for("detection_action").frames_editor.get_node("Rows")

func _row(f: UIFixture, index: int) -> Control:
	return _rows(f).get_child(index)

func _begin(f: UIFixture) -> void:
	await f.tree_click("dynamicEntity", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(f.workspace.tree_panel.context_menu, Array(NodeTypes.item_types_for("dynamicEntity")).find("camera"))

func _create_and_move(f: UIFixture) -> String:
	var view := f.workspace.map_view
	var session := f.context.active
	var count := session.document.ids().size()
	var state := session.history.state_id()
	f.workspace.viewport_workspace.show_script()
	await _begin(f)
	check(f.context.placement != null and not f.workspace.viewport_workspace.is_script_active() and session.document.ids().size() == count and session.history.state_id() == state, "Camera menu starts pending placement from Script without a node or history entry")
	await f.pointer(f.cell_point(view, Vector2i(2, 2)))
	var id := f.context.selected_id()
	check(f.context.placement == null and f.context.selected_node().type == &"camera" and f.context.selected_node().props.position == Vector2i(2, 2), "One click creates and selects the camera at its cell")
	check(CanvasTools.available_for(f.context.cell_target()) == [&"select", &"move"] and f.context.tool == &"select", "A camera starts with select plus move and no frame selection")
	f.context.undo()
	check(not session.document.has(id) and session.history.state_id() == state, "Camera creation is one undo step")
	f.context.redo()
	f.context.select(id)
	f.context.edit("Absolute frames", func(tx: SceneTransaction) -> void:
		tx.set_value(id, "detection_action", [{"ticks": 1, "cells": {Vector2i.ONE: true}}]))
	var frames_before: Array = f.context.selected_node().props.detection_action
	await f.click(f.workspace.toolbar.tool_buttons.move)
	check(view.navigation_hint.text.contains("Click or drag to a destination cell"), "Camera movement has a single-point hint rather than jump endpoint instructions")
	await f.pointer(f.cell_point(view, Vector2i(4, 3)))
	check(f.context.selected_node().props.position == Vector2i(4, 3) and f.context.selected_node().props.detection_action == frames_before, "Clicking any target cell moves the camera and retains absolute frame cells")
	f.context.undo()
	check(f.context.selected_node().props.position == Vector2i(2, 2), "One undo restores a camera click move")
	await f.drag(view, [Vector2i(5, 3), Vector2i(6, 3)])
	check(f.context.selected_node().props.position == Vector2i(6, 3) and f.context.selected_node().props.detection_action == frames_before, "A drag starting away from the marker moves to its release cell")
	f.context.undo()
	check(f.context.selected_node().props.position == Vector2i(2, 2), "Drag movement commits once")
	var terrain := f.add_node(&"terrain", "ground_preset")
	f.context.edit("Occupied camera layer", func(tx: SceneTransaction) -> void:
		tx.set_value(terrain, "collision_layer", 4)
		tx.set_value(terrain, "cells", {Vector2i(7, 3): true}))
	f.context.select(id)
	await frames()
	await f.click(f.workspace.toolbar.tool_buttons.move)
	var original := f.context.selected_node()
	state = session.history.state_id()
	await f.pointer(f.cell_point(view, Vector2i(7, 3)))
	check(is_same(original, f.context.selected_node()) and session.history.state_id() == state and view.navigation_hint.text.contains(session.document.node(terrain).props.name), "Occupied camera movement keeps node identity and history and names its occupant")
	await _begin(f)
	await f.pointer(f.cell_point(view, Vector2i(2, 2)))
	check(f.context.placement != null and view.navigation_hint.text.contains(original.props.name) and session.history.state_id() == state, "Occupied creation keeps the pending camera and names the blocking camera")
	f.key(KEY_ESCAPE)
	f.context.select("grid")
	await f.click(f.workspace.toolbar.tool_buttons.select)
	await f.pointer(f.cell_point(view, Vector2i(2, 2)))
	check(f.context.selected_id() == id, "Select tool picks the visible camera marker")
	return id

func _frames(f: UIFixture, id: String) -> void:
	var view := f.workspace.map_view
	var frames_editor := f.workspace.inspector.row_for("detection_action").frames_editor
	check(_row(f, 0).get_node("Controls/Delete").disabled and _row(f, 0).get_node("Select").text.contains("1 cells"), "Frame rows show their index, tick input and cell count, retaining at least one frame")
	await f.click(frames_editor.get_node("Add"))
	check(f.context.selected_node().props.detection_action.size() == 2 and f.context.selected_node().props.detection_action[1] == {"ticks": 1, "cells": {}}, "Add appends an empty one-tick frame")
	await f.click(_row(f, 1).get_node("Select"))
	check(f.context.active.selected_frame == 1 and f.context.cell_target().frame_index == 1 and f.context.tool == &"terrain_brush" and not f.workspace.toolbar.tool_buttons.move.visible and CanvasTools.available_for(f.context.cell_target()).size() == 7, "Selecting a frame defaults to brush and replaces move with all six selection tools")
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
		await f.drag(view, points)
		check(f.context.selected_node().props.detection_action[1].cells.size() == item[2] and f.context.selected_node().props.detection_action[0].cells == {Vector2i.ONE: true}, "Frame tools modify only the selected frame: " + String(item[0]))
	var painted: Dictionary = f.context.selected_node().props.detection_action[1]
	await f.click(_row(f, 1).get_node("Controls/Up"))
	check(f.context.active.selected_frame == 0 and f.context.selected_node().props.detection_action[0] == painted, "Moving up carries selection and painted cells with the frame")
	await f.click(_row(f, 0).get_node("Controls/Down"))
	check(f.context.active.selected_frame == 1 and f.context.selected_node().props.detection_action[1] == painted, "Moving down carries the selected frame")
	await f.type_text(_row(f, 1).get_node("Controls/Ticks"), "7", true)
	check(f.context.selected_node().props.detection_action[1].ticks == 7, "Real frame tick input updates the model")
	f.context.undo()
	check(f.context.selected_node().props.detection_action[1].ticks == 1, "Tick edit is undoable")
	var original := f.context.selected_node()
	var state := f.context.active.history.state_id()
	for invalid in ["0", "2147483648", "1.5", "true", "wrong"]:
		await f.type_text(_row(f, 1).get_node("Controls/Ticks"), invalid, true)
		check(is_same(original, f.context.selected_node()) and f.context.active.history.state_id() == state and _row(f, 1).get_node("Controls/Ticks").text == "1", "Invalid tick input is rejected without clamping or history: " + invalid)
	var plus: Button = _row(f, 1).get_node("Controls/TickUp")
	await f.move(plus.get_global_rect().get_center())
	f.mouse_button(plus.get_global_rect().get_center(), true)
	await frames(30)
	f.mouse_button(plus.get_global_rect().get_center(), false)
	await frames()
	check(f.context.selected_node().props.detection_action[1].ticks > 2, "Holding the real tick button adjusts continuously")
	f.context.undo()
	check(f.context.selected_node().props.detection_action[1].ticks == 1, "One undo restores a held tick gesture")
	f.context.set_frame_ticks(1, 8)
	f.context.set_frame_ticks(1, 9)
	f.context.active.history.seal()
	f.context.undo()
	check(f.context.selected_node().props.detection_action[1].ticks == 1, "Continuous frame tick changes merge into one undo step")
	f.context.redo()
	check(f.context.selected_node().props.detection_action[1].ticks == 9, "Merged frame tick redo restores its final value")
	await f.click(_row(f, 1).get_node("Select"))
	check(f.context.active.selected_frame == -1 and f.context.tool == &"select" and f.workspace.toolbar.tool_buttons.move.visible, "Clicking the selected row clears frame selection and returns to select plus move")
	await f.click(_row(f, 1).get_node("Select"))
	await f.click(_row(f, 1).get_node("Controls/Delete"))
	check(f.context.active.selected_frame == -1 and f.context.selected_node().props.detection_action.size() == 1 and f.context.tool == &"select", "Deleting the selected frame clears its target and tool")
	f.context.undo()
	check(f.context.selected_node().props.detection_action.size() == 2 and f.context.selected_node().props.detection_action[1].ticks == 9, "Undo restores the deleted frame and its data")
	f.context.select_frame(1)
	f.context.select("grid")
	check(f.context.active.selected_frame == -1 and f.context.cell_target() == null, "Changing nodes clears frame selection")
	f.context.select(id)
	f.context.select_frame(1)
	var previous := f.context.active
	f.add_map("Other camera map")
	check(previous.selected_frame == -1 and f.context.active.selected_frame == -1, "Changing maps clears frame selection in both sessions")
	f.context.activate(previous)
	f.context.select(id)
	f.context.add_frame()
	f.context.select_frame(2)
	f.context.undo()
	check(f.context.active.selected_frame == -1 and f.context.tool == &"select", "Undo removing the selected last frame cancels its target")
	f.context.edit("Maximum frames", func(tx: SceneTransaction) -> void:
		var frames: Array = []
		for index in 100: frames.append({"ticks": 1, "cells": {}})
		tx.set_value(id, "detection_action", frames))
	check(f.workspace.inspector.row_for("detection_action").frames_editor.get_node("Add").disabled and _rows(f).get_child_count() == 100, "At 100 frames the add control is disabled")
	f.context.undo()

func _render_and_cancel(f: UIFixture, id: String) -> void:
	var view := f.workspace.map_view
	f.context.edit("Display fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(id, "color", Color(0.2, 0.8, 0.4))
		tx.set_value(id, "opacity", 0.5)
		tx.set_value(id, "detection_action", [{"ticks": 1, "cells": {Vector2i(4, 4): true}}, {"ticks": 1, "cells": {Vector2i(5, 4): true}}])
		SceneOps.set_visible(tx, "image", false)
		SceneOps.set_visible(tx, "grid", false)
		SceneOps.set_visible(tx, "terrain", false))
	f.context.select_frame(0)
	await f.move(Vector2(5, 5))
	await frames()
	if f.native:
		var image := root.get_texture().get_image()
		var color := Color(0.2, 0.8, 0.4, 0.5)
		var frame_pixel := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(4, 4))))
		var other_pixel := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(5, 4))))
		var marker_pixel := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(2, 2))))
		check(_same(frame_pixel, Color.BLACK.blend(color).blend(MapScene.CELL_FILL)) and _same(other_pixel, Color.BLACK) and _same(marker_pixel, Color.BLACK.blend(color)), "Native camera icon and selected frame use their own color/opacity, and other frames remain hidden")
	f.context.select_frame(-1)
	await f.move(Vector2(5, 5))
	await frames()
	if f.native:
		var image := root.get_texture().get_image()
		check(_same(image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(4, 4)))), Color.BLACK), "No detection frame is drawn without frame selection")
	f.context.select_frame(0)
	var before_resize := f.context.selected_node()
	f.context.edit("Trim detection frames", SceneOps.resize_grid.bind(4, 4))
	check(f.context.selected_node().props.detection_action[0].cells.is_empty() and f.context.selected_node().props.detection_action[1].cells.is_empty(), "Grid shrink trims every frame in one editor transaction")
	f.context.undo()
	check(is_same(before_resize, f.context.selected_node()) and f.context.active.document.grid_size() == Vector2i(32, 24), "One editor undo restores dimensions and all frame selections")
	var resize_state := f.context.active.history.state_id()
	var errors := f.context.edit("Refuse outside camera", SceneOps.resize_grid.bind(2, 2))
	check(not errors.is_empty() and errors[0].field == "properties.position" and is_same(before_resize, f.context.selected_node()) and f.context.active.history.state_id() == resize_state and f.context.active.document.grid_size() == Vector2i(32, 24), "Outside position refuses the entire shrink without changing dimensions, camera or history")
	f.context.edit("Hide camera", SceneOps.set_visible.bind(id, false))
	check(view.scene.marker_at(Vector2i(2, 2)).is_empty() and f.workspace.toolbar.tool_buttons.terrain_brush.disabled, "Hidden camera has no pickable marker and disables frame editing")
	f.context.select_frame(-1)
	check(f.workspace.toolbar.tool_buttons.move.disabled, "Hidden camera also disables moving")
	f.context.edit("Show camera", SceneOps.set_visible.bind(id, true))
	f.context.select_frame(0)
	await f.click(f.workspace.toolbar.tool_buttons.terrain_brush)
	var original := f.context.selected_node()
	var point := f.cell_point(view, Vector2i(6, 5))
	await f.move(point)
	f.mouse_button(point, true)
	f.workspace.viewport_workspace.show_script()
	f.mouse_button(point, false)
	check(is_same(original, f.context.selected_node()) and not view.tool.preview_active, "Entering Script cancels frame painting without changing the camera")
	f.workspace.viewport_workspace.show_2d()
	f.context.select_frame(0)
	await f.click(_row(f, 0).get_node("Controls/Ticks"))
	f.context.close_project()
	await frames()
	check(view.document == null and f.context.active == null, "Closing a project with a focused frame input releases bindings without stale edits")

func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.025 and absf(a.g - b.g) < 0.025 and absf(a.b - b.b) < 0.025

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var id := await _create_and_move(f)
	await _frames(f, id)
	var disposable := f.add_node(&"camera")
	f.context.select_frame(0)
	f.context.undo()
	check(not f.context.active.document.has(disposable) and f.context.selected_id() == "map" and f.context.active.selected_frame == -1 and f.workspace.inspector.row_for("position") == null, "Undo creation while a camera frame is selected rebinds Inspector to map before frame notification")
	f.context.redo()
	f.context.select(disposable)
	f.context.select_frame(0)
	f.context.delete_selected()
	check(not f.context.active.document.has(disposable) and f.context.selected_id() == "map" and f.context.active.selected_frame == -1 and f.workspace.inspector.row_for("position") == null, "Deleting a camera with a selected frame clears both selections without stale property access")
	f.context.select(id)
	await _render_and_cancel(f, id)
	await f.finish("Camera placement")
