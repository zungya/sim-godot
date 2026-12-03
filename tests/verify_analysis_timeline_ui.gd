## Read-only Analyse, retained docks and route breakpoints against an independent native replay.
extends VerifySuite

class Budget extends RefCounted:
	var cancelled := false
	func checkpoint(_force := false) -> bool: return true
	func update_progress(_fraction: float) -> void: pass
	func record_kernel_step(_usec: int) -> void: pass
	func record_kernel_init(_usec: int) -> void: pass

var f: UIFixture
var ids := {}
var settings := {}
var rules: Array = []
var plan: Array = []
var scene := {}
var path := {}

func _init() -> void: call_deferred("_run")

func _snapshot() -> Array:
	var session := f.context.active
	return [f.snapshot(session.document), session.history.state_id(), session.saved_state, session.is_dirty(),
		f.context.is_project_dirty(), session.analysis.settings(), SceneExport.text(session.document),
		FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST)), session.disk_texts.duplicate()]

func _fixture() -> void:
	var c := f.context
	c.edit("Timeline fixture", func(tx: SceneTransaction) -> void:
		ids.actor = SimulationFixture.node(tx, &"character")
		tx.set_value(ids.actor, "position", Vector2i(2, 2))
		tx.set_value(ids.actor, "facing", "right")
		tx.set_value(ids.actor, "actions", SimulationFixture.ACTIONS)
		ids.guard = SimulationFixture.node(tx, &"character")
		tx.set_value(ids.guard, "faction", "blue")
		tx.set_value(ids.guard, "collision_layer", 4)
		tx.set_value(ids.guard, "position", Vector2i(8, 5))
		tx.set_value(ids.guard, "actions", SimulationFixture.ACTIONS)
		tx.set_value(ids.guard, "route", [{"cell": Vector2i(8, 5), "wait": 0}, {"cell": Vector2i(8, 7), "wait": 0}])
		BehaviorFixture.assign(tx, ids.guard)
		tx.set_value("behaviorTree", "root", {"type": "patrol"})
		ids.camera = SimulationFixture.node(tx, &"camera")
		tx.set_value(ids.camera, "position", Vector2i(15, 10))
		tx.set_value(ids.camera, "detection_action", [{"ticks": 2, "cells": {Vector2i(3, 2): true}}, {"ticks": 1, "cells": {Vector2i(4, 2): true}}])
		ids.wall = SimulationFixture.terrain(tx, "wall_preset", {Vector2i(4, 2): true})
		tx.set_value(ids.wall, "destroy_quota_cost", 1)
		ids.door = SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(7, 2): true})
		SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [{"type": "open", "terrain": ids.door}], [], 1)
		SimulationFixture.logic(tx, [{"type": "every", "ticks": 3}], [{"type": "close", "terrain": ids.door}], [], 1))
	c.select(ids.actor)
	rules = [AnalysisFixture.rule("camera", "all", "camera_enter", 0.4), AnalysisFixture.rule("terrain", "kind:wall_preset", "destroy", 0.2)]
	settings = AnalysisRequest.parse(c.active.document, {"intruder": ids.actor, "goal": Vector2i(5, 2), "time_limit": 8}, rules, AnalysisRules.new()).value
	var from := Vector2i(2, 2)
	for pair in [["right", Vector2i(3, 2)], ["wait", Vector2i(3, 2)], ["wait", Vector2i(3, 2)], ["destroy", Vector2i(3, 2)], ["right", Vector2i(4, 2)], ["right", Vector2i(5, 2)]]:
		var action := {"name": pair[0], "time": (plan.size() + 1) * 60, "from": from, "to": pair[1]}
		if pair[0] == "destroy": action.source = ids.wall; action.cell = Vector2i(4, 2)
		plan.append(action)
		from = pair[1]
	var copy := AnalysisSceneCopy.review(c.active.document, ids.actor, settings.start)
	check(copy.ok, "Native playback fixture is built through a validated private transaction")
	scene = SceneExport.encode(copy.document)
	var forecast := AnalysisTimeline.new()
	var kernel := Simulation.new(SceneExport.encode(AnalysisSceneCopy.preplay(c.active.document, ids.actor).document))
	var budget := Budget.new()
	while true:
		await forecast.capture(kernel, "", budget.checkpoint)
		if kernel.time >= 480: break
		kernel.advance_to(mini(kernel.next_time(), 480))
	var review := AnalysisKernelReview.new()
	await review.run(scene, c.active.document, settings, rules, AnalysisRules.new(), AnalysisDynamicRules.new(c.active.document, ids.actor, rules, AnalysisRules.new()), plan, forecast, budget)
	check(review.result.ok, "Six-action route with a merged wait and breach passes real kernel review")
	path = review.result.path
	path.labels = ["selected", "fastest"]
	path.verification = {"selected": {"consistent": review.result.consistent, "deviation": review.deviation, "corrections": 0}}
	c.active.analysis.options = settings.duplicate(true)
	c.active.analysis.rules = rules.duplicate(true)
	check(f.workspace.project_controller.save(), "Save input baseline independently from in-memory results")
	c.active.analysis.clear_results()
	c.active.analysis.paths = [path]
	c.analysis_changed.emit()

func _compare_native() -> void:
	var kernel := Simulation.new(scene, PackedStringArray(["formatInput"]))
	var index := 0
	var errors := PackedStringArray()
	for time in [0, 30, 59, 60, 90, 120, 179, 180, 239, 240, 270, 300, 360]:
		while kernel.time < time:
			if ids.actor in kernel.waiting and index < plan.size():
				if not kernel.submit(ids.actor, plan[index].name): errors.append("submit %d" % index)
				index += 1
			kernel.advance_to(mini(time, kernel.next_time()))
		var frame := AnalysisPlayback.sample(f.context.active.document, ids.actor, path, time)
		if frame.position != kernel.properties(ids.actor).position or frame.facing != kernel.properties(ids.actor).facing: errors.append("intruder %d" % time)
		if frame.characters[ids.guard].position != kernel.properties(ids.guard).position or frame.characters[ids.guard].facing != kernel.properties(ids.guard).facing or frame.characters[ids.guard].vision != kernel.vision_cells(ids.guard): errors.append("guard %d" % time)
		if frame.cameras[ids.camera].frame != kernel.camera_frame(ids.camera) or frame.cameras[ids.camera].cells != kernel.display_cells(ids.camera): errors.append("camera %d" % time)
		if frame.open[ids.door] != kernel.is_open_terrain(ids.door) or frame.cells[ids.wall] != kernel.display_cells(ids.wall): errors.append("geometry %d" % time)
	check(errors.is_empty(), "Recorded display agrees with independently driven kernel at boundaries and between decisions: " + str(errors))
	var at_one := AnalysisPlayback.sample(f.context.active.document, ids.actor, path, 60)
	var at_four := AnalysisPlayback.sample(f.context.active.document, ids.actor, path, 240)
	check(at_one.open[ids.door] and not at_four.open[ids.door] and at_one.characters[ids.guard].position != at_four.characters[ids.guard].position and at_four.destroyed == [{"time": 240, "source": ids.wall, "cell": Vector2i(4, 2)}], "Fixture includes a moving guard, open/close door and a completed destruction")

func _readonly() -> void:
	var w := f.workspace
	var c := f.context
	w.inspector_dock.set_current_index(1)
	w.left_dock.scene_dock.set_current_index(1)
	w.bottom_dock.set_current_index(0)
	w.bottom_dock.set_collapsed(true)
	await frames()
	var old := [w.map_view, w.map_view.scene, w.map_view.texture, w.map_view.capture_view(), c.selected_id(), w.bottom_dock.current_index, w.bottom_dock.collapsed, w.bottom_dock.size.y]
	var before := _snapshot()
	await f.click(w.menu_bar.analyse_tab)
	check(w.inspector_dock.get_page_count() == 1 and w.inspector_dock.get_page(0) == w.analysis_panel and w.left_dock.scene_dock.get_page_count() == 1 and w.left_dock.scene_dock.get_page(0) == w.left_dock.timeline_panel, "Analyse exposes only the analysis and retained time-chain pages")
	var rejected := PackedStringArray()
	for action in [&"edit.undo", &"edit.redo", &"node.delete", &"map.new", &"map.delete", &"grid.resize", &"tool.select", &"tool.move", &"tool.terrain_brush"]:
		if w.actions.has(action) and (w.actions.is_enabled(action) or w.actions.trigger(action)): rejected.append(action)
	check(rejected.is_empty() and not c.can_edit(), "EditorActions uniformly disables editing registrations: " + str(rejected))
	for key in [KEY_DELETE, KEY_BACKSPACE]: f.key(key)
	f.key(KEY_Z, 0, true)
	f.key(KEY_N, 0, true)
	await f.drag(w.map_view, [Vector2i(2, 2), Vector2i(3, 3)])
	check(_snapshot() == before and c.selected_id() == old[4] and not w.new_map_dialog.visible, "Real edit shortcuts and ordinary canvas gestures cannot change a read-only map")
	var grid := w.map_view.show_grid
	f.key(KEY_G)
	f.key(KEY_C)
	check(w.map_view.show_grid != grid and w.map_view.show_coords and _snapshot() == before, "Grid and coordinate view operations work without writing the model or settings")
	# Restore the view flag before testing mode switching invariants.
	f.key(KEY_G)
	f.key(KEY_C)
	check([w.map_view, w.map_view.scene, w.map_view.texture, w.map_view.capture_view(), c.selected_id(), w.bottom_dock.current_index, w.bottom_dock.collapsed, w.bottom_dock.size.y] == old, "Entering Analyse retains camera, texture, selection and bottom dock exactly")
	var timeline := w.left_dock.timeline_panel
	await f.click(w.menu_bar.edit_tab)
	check(w.inspector_dock.current_index == 1 and w.left_dock.scene_dock.current_index == 1 and w.left_dock.timeline_panel == timeline and c.can_edit() and w.actions.is_enabled(&"map.new"), "Leaving restores both prior tabs and scene editing without rebuilding the timeline")
	await f.click(w.menu_bar.script_tab)
	check(c.can_edit() and w.inspector.name_edit.editable, "Script also restores model editing")
	await f.click(w.menu_bar.analyse_tab)

func _entry(panel: AnalysisTimelinePanel, index: int) -> void:
	var item := panel.tree.get_root().get_children()[index]
	panel.tree.scroll_to_item(item)
	await frames()
	var area := panel.tree.get_item_area_rect(item, 0)
	await f.pointer(panel.tree.global_position + Vector2(40, area.get_center().y))

func _pixels(image: Image, point: Vector2, color: Color, radius := 6) -> bool:
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * (point + Vector2(x, y))))
			if Vector3(pixel.r, pixel.g, pixel.b).distance_to(Vector3(color.r, color.g, color.b)) < 0.08: return true
	return false

func _navigation() -> void:
	var w := f.workspace
	var c := f.context
	var state := c.active.analysis
	var panel := w.left_dock.timeline_panel
	var before := _snapshot()
	check(panel.entries[0].kind == "start" and panel.entries[-1].kind == "goal" and panel.summary.text.contains("PD") and panel.summary.text.contains("CDP") and panel.summary.text.contains("Kernel review"), "Time-chain summary and ordered endpoints follow the selected successful route")
	check(panel.entries.filter(func(entry: Dictionary) -> bool: return entry.kind == "wait").size() == 1 and panel.entries.any(func(entry: Dictionary) -> bool: return entry.text.contains("Wait 2")) and panel.entries.any(func(entry: Dictionary) -> bool: return entry.text.contains("CDP")) and panel.entries.any(func(entry: Dictionary) -> bool: return entry.kind == "destroy"), "Key moments include merged consecutive waits, PD/CDP and destruction")
	await _entry(panel, 0)
	check(state.cursor_time == 0 and w.map_view.scene.analysis_snapshot().position == Vector2i(2, 2), "Clicking a time-chain item sets the canvas breakpoint")
	await f.click(panel.next)
	check(state.breakpoint_entry == 1 and state.cursor_time == panel.entries[1].time, "Next selects the next key moment")
	await f.click(panel.previous)
	check(state.breakpoint_entry == 0 and state.cursor_time == 0, "Previous returns to the prior key moment")
	var deviation: Dictionary = path.verification.selected.deviation
	check(panel.entries.any(func(entry: Dictionary) -> bool: return entry.kind == "deviation") == not deviation.is_empty(), "Preplay deviation moments match the selected route's actual review")
	var count := panel.entries.size()
	await f.click(panel.every_step)
	check(panel.entries.size() == count + plan.size() and panel.entries.filter(func(entry: Dictionary) -> bool: return entry.kind == "step").size() == plan.size(), "Show every step adds each completed action without losing key moments")
	await f.click(panel.every_step)
	var rect := panel.slider.get_global_rect()
	var start := rect.position + Vector2(rect.size.x * 0.15, rect.size.y / 2)
	var end := rect.position + Vector2(rect.size.x * 0.47, rect.size.y / 2)
	await f.move(start)
	f.mouse_button(start, true)
	await f.move(end, root, end - start, true)
	f.mouse_button(end, false)
	await frames()
	check(state.cursor_time > 0 and state.cursor_time < path.time and state.breakpoint_entry == -1 and panel.tick.text.contains("tick"), "Dragging the real tick slider chooses a time between key moments")
	await f.click(panel.next)
	check(state.breakpoint_entry >= 0 and state.cursor_time == panel.entries[state.breakpoint_entry].time, "Next also works from an arbitrary slider time")
	panel.seek(60)
	await frames()
	var first := w.map_view.scene.analysis_snapshot()
	check(first.position == Vector2i(3, 2) and first.open[ids.door] and w.map_view.scene.visible_markers().any(func(marker: Dictionary) -> bool: return marker.node_id == ids.guard and marker.cell == first.characters[ids.guard].position), "Canvas uses actual guard and door state at the breakpoint")
	var door_pixel := Color()
	var vision_pixel := Color()
	var vision_cell := Vector2i(-1, -1)
	if f.native:
		var image := root.get_texture().get_image()
		var scene_view := w.map_view.scene
		check(_pixels(image, scene_view.global_position + scene_view.analysis_center(Vector2i(3, 2)) + Vector2(0, 16), Color("f4f3a4")), "Native canvas paints the breakpoint intruder ring")
		var past := scene_view.global_position + (scene_view.analysis_center(Vector2i(2, 2)) + scene_view.analysis_center(Vector2i(3, 2))) / 2
		var future := scene_view.global_position + (scene_view.analysis_center(Vector2i(4, 2)) + scene_view.analysis_center(Vector2i(5, 2))) / 2
		check(_pixels(image, past, Color("50e3d2"), 1) and _pixels(image, future, Color("53727d"), 1), "Native past and future route segments use distinct colors")
		check(_pixels(image, scene_view.global_position + scene_view.analysis_center(Vector2i(2, 2)), Color("72ef91"), 1) and _pixels(image, scene_view.global_position + scene_view.analysis_center(Vector2i(5, 2)), Color("ff7eae"), 1), "Start and goal markers remain above the route")
		check(_pixels(image, scene_view.global_position + scene_view.analysis_center(Vector2i(3, 2)) + Vector2(0, 11), Color("4a91ff"), 1), "The wait ring remains above route and event strokes")
		var door_at := scene_view.global_position + scene_view.analysis_center(Vector2i(7, 2))
		door_pixel = image.get_pixelv(Vector2i(root.get_final_transform() * door_at))
		check(_pixels(image, scene_view.global_position + scene_view.analysis_center(first.characters[ids.guard].position), c.active.document.node(ids.guard).props.color), "Native guard marker is painted at its recorded position")
		var later := AnalysisPlayback.sample(c.active.document, ids.actor, path, 240)
		for cell: Vector2i in first.characters[ids.guard].vision:
			if cell.x > 7 and cell.y > 3 and not later.characters[ids.guard].vision.has(cell) and (cell - first.characters[ids.guard].position).length() >= 2 and (cell - later.characters[ids.guard].position).length() >= 2 and cell != Vector2i(15, 10):
				vision_cell = cell
				break
		check(vision_cell.x >= 0, "Native fixture contains an unobscured guard-vision cell that changes over time")
		vision_pixel = image.get_pixelv(Vector2i(root.get_final_transform() * (scene_view.global_position + scene_view.analysis_center(vision_cell))))
		var camera_at := scene_view.global_position + scene_view.analysis_center(Vector2i(3, 2)) + Vector2(0.42, -0.42) * c.active.document.cell_px() * w.map_view.zoom
		var camera_pixel := image.get_pixelv(Vector2i(root.get_final_transform() * camera_at))
		panel.seek(120)
		await frames()
		check(root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * camera_at)) != camera_pixel, "Native detection fill follows the recorded camera frame")
	panel.seek(240)
	await frames()
	check(not w.map_view.scene.analysis_snapshot().open[ids.door] and w.map_view.scene.analysis_snapshot().cells[ids.wall].is_empty(), "Canvas closes the door and removes breached cells at the later tick")
	if f.native:
		var image := root.get_texture().get_image()
		var scene_view := w.map_view.scene
		var door_at := scene_view.global_position + scene_view.analysis_center(Vector2i(7, 2))
		check(image.get_pixelv(Vector2i(root.get_final_transform() * (scene_view.global_position + scene_view.analysis_center(vision_cell)))) != vision_pixel, "Native guard vision changes with the recorded position and facing")
		check(image.get_pixelv(Vector2i(root.get_final_transform() * door_at)) != door_pixel and _pixels(image, scene_view.global_position + scene_view.analysis_center(Vector2i(4, 2)), Color("ff795b")), "Native door fill changes and completed destruction paints a red cross")
	check(_snapshot() == before, "All breakpoint controls preserve model, history, saved marker, analysis inputs, nodes and manifest bytes")
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		await frames()
		check(panel.get_combined_minimum_size().x <= panel.size.x and panel.tree.size.x <= panel.size.x and panel.slider.size.x > 80 and panel.tree.size.y > 40, "Retained time chain and controls fit the viewport at " + str(size))

func _states() -> void:
	var c := f.context
	var w := f.workspace
	var state := c.active.analysis
	var panel := w.left_dock.timeline_panel
	var static_path: Dictionary = SceneAnalysis.new().analyse(c.active.document, settings, []).paths[0]
	static_path.labels = ["stealthiest"]
	state.paths = [path, static_path]
	c.analysis_changed.emit()
	await frames()
	w.analysis_panel.get_node("Scroll").ensure_control_visible(w.analysis_panel.results)
	await frames()
	var item := w.analysis_panel.results.get_root().get_children()[1]
	w.analysis_panel.results.scroll_to_item(item)
	var area := w.analysis_panel.results.get_item_area_rect(item, 0)
	await f.pointer(w.analysis_panel.results.global_position + Vector2(20, area.get_center().y))
	check(state.selected == 1 and state.cursor_time == null and panel.summary.text.contains("Stealthiest") and panel.summary.text.contains("Static"), "Real result-row selection changes the chain and clears the previous route breakpoint")
	panel.seek(static_path.time)
	var frame := w.map_view.scene.analysis_snapshot()
	check(not frame.dynamic and frame.position == settings.goal and frame.characters.is_empty() and frame.cameras.is_empty() and w.map_view.scene.visible_markers().all(func(marker: Dictionary) -> bool: return marker.node_id != ids.guard and marker.node_id != ids.camera), "Static playback contains only intruder and static geometry, with no simulated guard or camera frame")
	state.custom_error = "未通过复核的候选"
	state.show_custom = true
	state.selected = 2
	c.analysis_changed.emit()
	check(panel.entries.is_empty() and panel.explanation.visible and w.map_view.scene.analysis_snapshot().is_empty(), "Failed custom candidate never enters the time chain")
	state.selected = 0
	state.running = true
	c.analysis_changed.emit()
	check(panel.entries.is_empty() and panel.explanation.text.contains("in progress") and not panel.slider.editable, "Running analysis shows an explanation and disables breakpoints")
	state.running = false
	state.invalidate()
	c.analysis_changed.emit()
	check(panel.entries.is_empty() and panel.explanation.text.contains("stale") and state.cursor_time == null, "Expired results show an explanation and clear the breakpoint")
	state.clear_results()
	c.analysis_changed.emit()
	check(panel.entries.is_empty() and panel.explanation.visible, "Empty results have no timeline selection")

func _route_pixel(image: Image, point: Vector2, color: Color) -> bool:
	var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * point))
	return Vector3(pixel.r, pixel.g, pixel.b).distance_to(Vector3(color.r, color.g, color.b)) < 0.16

func _stroke_width(image: Image, center: Vector2, color: Color) -> int:
	var width := 0
	for offset in range(-5, 6):
		if _route_pixel(image, center + Vector2(0, offset), color): width += 1
	return width

func _rounded_routes() -> void:
	var w := f.workspace
	var c := f.context
	root.size = Vector2i(1440, 900)
	await f.click(w.menu_bar.edit_tab)
	f.add_map("Rounded route", Vector2i(160, 160))
	c.edit("Rounded route fixture", func(tx: SceneTransaction) -> void:
		var actor := SimulationFixture.node(tx, &"character")
		tx.set_value(actor, "position", Vector2i(2, 3))
		tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
		var jump := SimulationFixture.node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i(5, 6))
		tx.set_value(jump, "end", Vector2i(8, 4)))
	var options := {"goal": Vector2i(10, 7), "waypoints": [Vector2i(5, 3), Vector2i(5, 6), Vector2i(8, 4), Vector2i(8, 7)]}
	var result := SceneAnalysis.new().custom_route(c.active.document, options)
	check(result.ok and result.path.actions.any(func(action: Dictionary) -> bool: return action.name == "jump"), "Rounded route fixture has both right-angle turns and a straight jump")
	var route: Dictionary = result.path
	route.labels = ["selected"]
	var state := c.active.analysis
	state.options = AnalysisRequest.parse(c.active.document, options, [], AnalysisRules.new()).value
	# Display the feasible route as a main result so waypoint discs do not cover its joins.
	state.options.waypoints = []
	state.paths = [route]
	c.analysis_changed.emit()
	await f.click(w.menu_bar.analyse_tab)
	var before := _snapshot()
	var breakpoint_time := 0
	for action: Dictionary in route.actions:
		if action.name == "jump": breakpoint_time = action.time
	var panel := w.left_dock.timeline_panel
	for zoom in [3.0, 5.0]:
		var camera := w.map_view.capture_view()
		camera.cam = Vector2(30, 10)
		camera.zoom = zoom
		camera.fit = false
		w.map_view.restore_view(camera)
		for with_breakpoint in [false, true]:
			if with_breakpoint: panel.seek(breakpoint_time)
			else:
				state.cursor_time = null
				c.analysis_changed.emit()
			await frames()
			if not f.native: continue
			var image := root.get_texture().get_image()
			var canvas := w.map_view.scene
			var cyan := Color("50e3d2")
			var future := Color("53727d") if with_breakpoint else cyan
			var first := canvas.global_position + canvas.analysis_center(Vector2i(5, 3))
			var last := canvas.global_position + canvas.analysis_center(Vector2i(8, 7))
			check(_route_pixel(image, first + Vector2(1, -1), cyan) and _route_pixel(image, last + Vector2(-1, 1), future), "Round outer corners have no segment gap, zoom=%s breakpoint=%s" % [zoom, with_breakpoint])
			check(not _route_pixel(image, first + Vector2(3, -3), cyan) and not _route_pixel(image, last + Vector2(-3, 3), future), "Round joins have no square or miter protrusion")
			var past_center := canvas.global_position + (canvas.analysis_center(Vector2i(2, 3)) + canvas.analysis_center(Vector2i(5, 3))) / 2
			var future_center := canvas.global_position + (canvas.analysis_center(Vector2i(8, 7)) + canvas.analysis_center(Vector2i(10, 7))) / 2
			var past_width := _stroke_width(image, past_center, cyan)
			var future_width := _stroke_width(image, future_center, future)
			check(past_width == future_width and past_width >= 3 and past_width <= 5, "Both portions remain approximately four screen pixels at zoom %s: %s/%s" % [zoom, past_width, future_width])
			var on_cell := image.get_pixelv(Vector2i(root.get_final_transform() * (canvas.global_position + canvas.analysis_center(Vector2i(3, 3)) + Vector2(0, 2))))
			var between := image.get_pixelv(Vector2i(root.get_final_transform() * (past_center + Vector2(0, 2))))
			check(Vector3(on_cell.r, on_cell.g, on_cell.b).distance_to(Vector3(between.r, between.g, between.b)) < 0.04, "Collinear cells do not add round-cap beads along a straight stroke")
			var jump_center := canvas.global_position + (canvas.analysis_center(Vector2i(5, 6)) + canvas.analysis_center(Vector2i(8, 4))) / 2
			check(_route_pixel(image, jump_center, cyan), "Jump is a straight continuous segment")
	check(_snapshot() == before, "Route painting and breakpoints do not change model, history or analysis settings")

func _run() -> void:
	f = UIFixture.new(self)
	await f.start(true, Vector2i(160, 120))
	await _fixture()
	_compare_native()
	await _readonly()
	await _navigation()
	await _states()
	await f.click(f.workspace.menu_bar.edit_tab)
	f.workspace.inspector_dock.set_current_index(0)
	await frames()
	var original: String = f.context.selected_node().props.name
	await f.type_text(f.workspace.inspector.name_edit, "Committed before Analyse")
	check(f.context.selected_node().props.name == original, "Inspector text remains pending while focused")
	f.workspace.actions.trigger(&"mode.analyse")
	await frames()
	check(f.context.selected_node().props.name == "Committed before Analyse" and not f.context.can_edit(), "Entering the read-only mode commits pending form input before locking")
	await _rounded_routes()
	await f.finish("Analysis timeline UI")
