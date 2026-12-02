extends VerifySuite

const ACTIONS := [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 4}, {"name": "pick", "quota": 1}, {"name": "destroy"}, {"name": "jump"}]
const BASE := Color("718db4")
var _logs: Array[String] = []
func _init() -> void: call_deferred("_run")

func _node(tx: SceneTransaction, type: StringName) -> String:
	return tx.add_node(NodeTypes.item_parent(type), type).id

func _signal(tx: SceneTransaction, messages: Array) -> Array:
	var result: Array = []
	for message in messages: result.append(SimulationFixture.signal_text(tx, message))
	return result

func _trigger(tx: SceneTransaction, messages: Array) -> String:
	return SimulationFixture.logic(tx, [], _signal(tx, messages))

func _baseline(f: UIFixture) -> Array:
	var session := f.context.active
	return [f.snapshot(session.document), session.history.state_id(), session.saved_state, session.files.duplicate(), session.disk_texts.duplicate(), ProjectStorage.fingerprint(f.folder)]

func _act(f: UIFixture, action: String, time: int) -> void:
	var button := f.workspace.simulation_panel.action_button(action)
	check(button.visible and not button.disabled, "Requested interaction is selectable: " + action)
	await f.click(button)
	var started := Time.get_ticks_msec()
	while f.context.simulation.current_actor().is_empty() and Time.get_ticks_msec() - started < 3000: await frames(1)
	check(f.context.simulation.current_actor() == "character" and f.context.simulation.kernel.time == time, "Real button completes at the exact expected time: " + action)
	await frames(3)

func _pixel(f: UIFixture, cell: Vector2i, expected: Color, message: String) -> void:
	if not f.native: return
	var image := root.get_texture().get_image()
	var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(f.workspace.map_view, cell)))
	check(absf(pixel.r - expected.r) < 0.03 and absf(pixel.g - expected.g) < 0.03 and absf(pixel.b - expected.b) < 0.03, message + ": " + str(pixel))

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var doc := c.active.document
	c.log_message.connect(func(message: String, _severity: StringName) -> void: _logs.append(message))
	var errors := c.edit("Phase 2 UI fixture", func(tx: SceneTransaction) -> void:
		var actor := _node(tx, &"character")
		tx.set_value(actor, "position", Vector2i(10, 10))
		tx.set_value(actor, "facing", "right")
		tx.set_value(actor, "quota", 5)
		tx.set_value(actor, "vision_range", 3)
		tx.set_value(actor, "awareness_range", 0)
		tx.set_value(actor, "actions", ACTIONS)
		var item := _node(tx, &"object")
		tx.set_value(item, "name", "钥匙")
		tx.set_value(item, "position", Vector2i(10, 10))
		SimulationFixture.listen(tx, _trigger(tx, ["拾取完成"]), {"type": "picked_up", "object": item})
		var front := _node(tx, &"object")
		tx.set_value(front, "position", Vector2i(11, 10))
		tx.set_value(front, "can_be_destroyed", true)
		tx.set_value(front, "destroy_quota_cost", 1)
		SimulationFixture.listen(tx, _trigger(tx, ["物品摧毁"]), {"type": "destroyed", "target": front})
		for index in 2:
			var camera := _node(tx, &"camera")
			tx.set_value(camera, "position", Vector2i(11, 10) if index == 0 else Vector2i(13, 8))
			tx.set_value(camera, "can_be_destroyed", true)
			tx.set_value(camera, "destroy_quota_cost", 2)
			tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(8, 8 - index): true}}, {"ticks": 1, "cells": {Vector2i(9, 8 - index): true}}])
			SimulationFixture.listen(tx, _trigger(tx, ["摄像头摧毁"]), {"type": "destroyed", "target": camera})
		var wall := _node(tx, &"terrain")
		SceneOps.set_terrain_kind(tx, wall, "wall_preset")
		tx.set_value(wall, "cells", {Vector2i(11, 10): true, Vector2i(11, 11): true})
		tx.set_value(wall, "destroy_quota_cost", 1)
		SimulationFixture.listen(tx, _trigger(tx, ["地形摧毁"]), {"type": "destroyed", "target": wall})
		var door := _node(tx, &"terrain")
		SceneOps.set_terrain_kind(tx, door, "entrance_preset")
		tx.set_value(door, "cells", {Vector2i(15, 10): true})
		var open_action := {"type": "open", "terrain": door}
		var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
		tx.set_value(timer, "when", [{"type": "every", "ticks": 2}])
		tx.set_value(timer, "actions", [open_action] + _signal(tx, ["计时开门"]))
		SimulationFixture.logic(tx, [{"type": "every", "ticks": 3}, {"type": "every", "ticks": 4}], [{"type": "close", "terrain": door}], [], 2)
		var jump := _node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i(10, 10))
		tx.set_value(jump, "end", Vector2i(14, 10))
		var detection := _node(tx, &"detection")
		tx.set_value(detection, "cells", {Vector2i(10, 10): true})
		tx.set_value(detection, "visible", false)
		SimulationFixture.listen(tx, _trigger(tx, ["初始进入 A", "初始进入 B"]), {"type": "enemy_enter", "detector": detection})
		SimulationFixture.listen(tx, _trigger(tx, ["离开检测区"]), {"type": "enemy_exit", "detector": detection}))
	check(errors.is_empty(), "UI scenario passes the same transaction boundary as authored scenes")
	check(w.project_controller.save(), "Save original objects, frames, doors and source files")
	var baseline := _baseline(f)
	var view := w.map_view
	var state := view.capture_view()
	state.zoom = 3.0
	state.fit = false
	state.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(11.5, 9.5) * doc.cell_px() * state.zoom
	view.restore_view(state)
	c.select("character")
	await frames()
	_pixel(f, Vector2i(8, 7), BASE, "An unselected camera has no editor frame fill")
	await f.click(w.menu_bar.run_button)
	var sim := c.simulation.kernel
	var panel := w.simulation_panel
	check(c.selected_id() == "character" and sim.time == 0 and not panel.action_button("pick").disabled and panel.action_button("pick").text.contains("1/5 tick") and panel.action_button("destroy").text.contains("2/5 tick") and not panel.action_button("jump").disabled, "Runtime shows interaction availability and target-owned costs")
	var output := w.viewport_workspace.output_panel.output_label.get_parsed_text()
	check(output.contains("[tick 0]") and output.find("初始进入 A") < output.find("初始进入 B") and output.contains("初始进入 B"), "Hidden semantic detection still emits initial notices to real Output in signals order")
	var camera_fill := BASE.blend(Color(doc.node("camera").props.color, doc.node("camera").props.opacity))
	_pixel(f, Vector2i(8, 8), camera_fill, "First camera frame draws even while the character is selected")
	_pixel(f, Vector2i(8, 7), camera_fill, "Every unselected camera draws its current frame")
	_pixel(f, Vector2i(9, 7), BASE, "The next camera frame is not drawn early")
	await _act(f, "pick", 12)
	check(sim.carried("character") == ["object"] and view.scene.marker_at(Vector2i(10, 10), "object").is_empty() and panel.carried_label.text.contains("钥匙") and panel.result_label.text.contains("pick") and panel.result_label.text.contains("Picked up \"钥匙\"") and panel.action_button("pick").disabled, "Pickup removes the marker and shows the item name and action result after its notice")
	check(w.viewport_workspace.output_panel.output_label.get_parsed_text().contains("[tick 1/5] Rule \"rule\" -> \"signalFormatOut\": text=拾取完成"), "Output includes the exact fractional tick and event/target names")
	await _act(f, "destroy", 36)
	check(not sim.exists("camera") and view.scene.marker_at(Vector2i(11, 10), "camera").is_empty() and not view.scene.marker_at(Vector2i(11, 10), "object_2").is_empty() and panel.action_button("destroy").text.contains("1/5 tick"), "Destroy hides the camera and next targets the object with its own cost")
	_pixel(f, Vector2i(8, 8), BASE, "Destroyed camera no longer draws its detection frame")
	await _act(f, "destroy", 48)
	check(not sim.exists("object_2") and view.scene.marker_at(Vector2i(11, 10), "object_2").is_empty(), "Destroyed object no longer has a canvas marker")
	await _act(f, "destroy", 60)
	check(sim.properties("terrain").cells == {Vector2i(11, 11): true} and panel.action_button("destroy").disabled and panel.result_label.text.contains("destroy") and view.scene.runtime_cell_geometry("terrain").runs.size() == 1, "Destroy removes one terrain cell and refreshes geometry instead of retaining its old cached fill")
	_pixel(f, Vector2i(11, 10), BASE.blend(Color(doc.node("character").props.color, MapScene.VISION_FILL_ALPHA)), "Removed terrain cell clears its fill and reveals the runtime FOV")
	_pixel(f, Vector2i(8, 7), BASE, "Integer frame switch clears the old camera cells")
	_pixel(f, Vector2i(9, 7), camera_fill, "Integer frame switch draws the new unselected camera frame")
	await _act(f, "jump", 72)
	check(sim.properties("character").position == Vector2i(14, 10) and sim.properties("character").facing == "right" and panel.action_button("jump").disabled and panel.result_label.text.contains("jump") and not view.scene.vision_cells().has(Vector2i(16, 10)), "Jump completes, retains facing, leaves detection and still sees the closed door blocking FOV")
	_pixel(f, Vector2i(11, 11), Color(0.5, 0.5, 0.5), "The other terrain cell remains after single-cell destruction")
	await f.click(w.menu_bar.pause_button)
	check(panel.action_button("wait").disabled and panel.action_button("destroy").disabled and sim.time == 72, "Pause disables newly enabled interaction controls without changing the runtime")
	await f.click(w.menu_bar.run_button)
	await _act(f, "wait", 120)
	check(sim.is_open_terrain("terrain_2") and not sim.properties("terrain_2").independent_occupy and view.scene.vision_cells().has(Vector2i(16, 10)) and panel.result_label.text.contains("wait"), "Periodic rule opens the door, immediately updates FOV and leaves the last action result intact")
	var open_fill := BASE.blend(Color(doc.node("terrain_2").props.color, MapScene.OPEN_DOOR_ALPHA)).blend(Color(doc.node("character").props.color, MapScene.VISION_FILL_ALPHA))
	_pixel(f, Vector2i(15, 10), open_fill, "Open door uses a visibly lighter fill in the native canvas")
	_pixel(f, Vector2i(8, 7), camera_fill, "Camera animation loops to its first frame")
	await _act(f, "right", 132)
	check(sim.properties("character").position == Vector2i(15, 10) and panel.result_label.text.contains("Move complete"), "Opened door permits passage")
	await _act(f, "wait", 180)
	check(sim.is_open_terrain("terrain_2") and panel.logic_label.text.contains("blocked by \"character\""), "Closing while the character occupies the door reports the named blocker in the runtime tab")
	await _act(f, "right", 192)
	await _act(f, "wait", 240)
	check(not sim.is_open_terrain("terrain_2") and sim.properties("terrain_2").independent_occupy and w.viewport_workspace.output_label.get_parsed_text().contains("closed"), "Leaving the door permits a later rule to close it")
	_pixel(f, Vector2i(15, 10), doc.node("terrain_2").props.color, "Successful close restores native door fill while simulation continues")
	output = w.viewport_workspace.output_panel.output_label.get_parsed_text()
	var ordered := ["拾取完成", "摄像头摧毁", "物品摧毁", "地形摧毁", "离开检测区", "计时开门"]
	var previous := -1
	for message: String in ordered:
		var index := output.find(message)
		check(index > previous, "Output keeps chronological notices: " + message)
		previous = index
	check(output.contains("Executed rule") and output.contains("opened") and output.contains("Picked up") and output.contains("Destroyed") and output.contains("complete") and output.contains("entered") and output.contains("exited"), "Output includes each planned event category")
	w.inspector_dock.set_current_index(0)
	c.select("character")
	await frames()
	check(w.inspector.row_for("position").cell_x.text == "10" and not w.inspector.row_for("position").cell_x.editable and _baseline(f) == baseline, "Read-only Inspector, history and disk retain initial data after all interactions")
	var path := temp_dir("phase_2_export").path_join("initial.simscene.json")
	check(w.project_controller.export_scene(c.active, path) and FileAccess.get_file_as_string(path) == SceneExport.text(doc), "Runtime export writes the initial objects, cells and closed door")
	check(w.project_controller.save(), "Runtime save remains available")
	var saved := _baseline(f)
	check(saved.slice(0, 5) == baseline.slice(0, 5), "Explicit save reuses the unchanged initial node files and preserves model, history and save point")
	baseline.assign(saved) # Explicit save publishes a new manifest revision as usual.
	await f.click(w.menu_bar.stop_button)
	check(c.simulation == null and _baseline(f) == baseline and not view.scene.marker_at(Vector2i(10, 10), "object").is_empty() and not view.scene.marker_at(Vector2i(11, 10), "camera").is_empty() and not view.scene.marker_at(Vector2i(11, 10), "object_2").is_empty() and doc.node("terrain_2").props.independent_occupy and view.scene.cell_geometry(CellTarget.new("terrain", "cells")).runs.size() == 2, "End restores picked/destroyed objects, all terrain cells and the closed door without editing the document")
	await frames()
	_pixel(f, Vector2i(8, 7), BASE, "End restores editor-only camera frame visibility")
	_pixel(f, Vector2i(15, 10), doc.node("terrain_2").props.color, "End restores the closed door's original native appearance")
	await f.finish("Simulation phase 2 UI")
