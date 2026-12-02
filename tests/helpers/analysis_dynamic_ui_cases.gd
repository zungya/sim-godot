## Authored dynamic Analyse controls and native overlay checks; all projects/settings are disposable.
class_name AnalysisDynamicUICases extends RefCounted
var suite: VerifySuite
var f: UIFixture
var seen: Array[String] = []
var samples: Array[float] = []
var ids := {}

func _init(owner: VerifySuite) -> void:
	suite = owner

func _check(ok: bool, message: String) -> void:
	suite.check(ok, message)

func _pick(button: OptionButton, value: String) -> void:
	await f.click(button)
	var index := -1
	for candidate in button.item_count:
		if str(button.get_item_metadata(candidate)) == value: index = candidate
	_check(index >= 0, "Dynamic dropdown contains " + value)
	await f.menu_pick(button.get_popup(), index)

func _done(state: AnalysisState) -> void:
	for frame in 1500:
		if not state.running: break
		await suite.frames(1)
	_check(not state.running and state.progress == 1.0, "Dynamic task finishes with progress one")

func _run_done() -> void:
	seen.clear()
	samples.clear()
	await f.click(f.workspace.analysis_panel.run_button)
	await _done(f.context.active.analysis)
	await suite.frames(4)
	var monotone := true
	for index in range(1, samples.size()): monotone = monotone and samples[index] >= samples[index - 1]
	_check(monotone, "Displayed progress is monotone across main and separate custom tasks")

func _disk(folder: String) -> Dictionary:
	var result := {}
	for file in DirAccess.get_files_at(folder): result[file] = FileAccess.get_file_as_bytes(folder.path_join(file))
	for child in DirAccess.get_directories_at(folder): result[child] = _disk(folder.path_join(child))
	return result

func _snapshot() -> Array:
	var state := f.context.active
	return [SceneExport.text(state.document), f.snapshot(state.document), state.history.state_id(), state.saved_state]

func _long_start() -> AnalysisState:
	var controller := f.workspace.analysis_controller
	controller.set_option("time_limit", 10000)
	controller.set_option("strength", "medium")
	controller.set_route([])
	controller.run()
	await suite.frames(3)
	var state := f.context.active.analysis
	_check(state.running and state.paths.is_empty() and state.options.time_limit == 10000, "Long job is live and publishes no partial routes")
	return state

func _cancelled(state: AnalysisState, reason: String) -> void:
	_check(not state.running and state.paths.is_empty() and state.custom.is_empty() and state.notice.contains(reason) and state.notice.contains("cancel"), "Cancellation clears results and explains %s: running=%s paths=%d custom=%d notice=%s" % [reason, state.running, state.paths.size(), state.custom.size(), state.notice])
	await suite.frames(4)
	_check(state.paths.is_empty(), "Cancelled task cannot publish a late result")
	var worker := f.workspace.analysis_controller.worker
	var start := Time.get_ticks_usec()
	while worker.pending_count() > 0:
		_check(Time.get_ticks_usec() - start < 1000000, "Cancelled worker retires within one second: " + reason)
		await suite.frames(1)
	_check(worker.last_cancel_usec < 1000000, "Request-to-join latency is below one second: " + reason)
	print("Analysis cancellation ", reason, ": ", worker.last_cancel_usec, " usec")

func _color(image: Image, at: Vector2, kind: String) -> bool:
	for y in range(-15, 16):
		for x in range(-15, 16):
			var pixel := image.get_pixelv(Vector2i(suite.root.get_final_transform() * (at + Vector2(x, y))))
			if kind == "wait" and pixel.b > 0.85 and pixel.g < 0.75 and pixel.r < 0.65: return true
			if kind == "event" and pixel.r > 0.85 and pixel.g > 0.6 and pixel.b < 0.6: return true
			if kind == "cdp" and pixel.r > 0.7 and pixel.g < 0.7 and pixel.b > 0.8: return true
	return false

func run() -> void:
	f = UIFixture.new(suite)
	await f.start(true, Vector2i(200, 150))
	var c := f.context
	var w := f.workspace
	var panel := w.analysis_panel
	c.edit("Dynamic UI fixture", func(tx: SceneTransaction) -> void:
		ids.actor = SimulationFixture.node(tx, &"character")
		tx.set_value(ids.actor, "position", Vector2i(2, 2))
		tx.set_value(ids.actor, "name", "入侵者")
		tx.set_value(ids.actor, "actions", SimulationFixture.ACTIONS)
		tx.set_value(ids.actor, "route", [{"cell": Vector2i(2, 3), "wait": 0}, {"cell": Vector2i(7, 3), "wait": 0}])
		ids.guard = SimulationFixture.node(tx, &"character")
		tx.set_value(ids.guard, "position", Vector2i(5, 4))
		tx.set_value(ids.guard, "name", "守卫")
		tx.set_value(ids.guard, "collision_layer", 4)
		tx.set_value(ids.guard, "faction", "blue")
		tx.set_value(ids.guard, "facing", "up")
		tx.set_value(ids.guard, "vision_range", 3)
		tx.set_value(ids.guard, "vision_angle", 60)
		tx.set_value(ids.guard, "awareness_range", 0)
		ids.camera = SimulationFixture.node(tx, &"camera")
		tx.set_value(ids.camera, "position", Vector2i(12, 10))
		tx.set_value(ids.camera, "collision_layer", 4)
		tx.set_value(ids.camera, "name", "扫描摄像头")
		tx.set_value(ids.camera, "detection_action", [{"ticks": 2, "cells": {Vector2i(3, 2): true}}, {"ticks": 4, "cells": {}}])
		ids.fixed = SimulationFixture.node(tx, &"camera")
		tx.set_value(ids.fixed, "position", Vector2i(13, 10))
		tx.set_value(ids.fixed, "collision_layer", 4)
		tx.set_value(ids.fixed, "detection_action", [{"ticks": 1, "cells": {Vector2i(5, 2): true}}])
		ids.friendly = SimulationFixture.node(tx, &"camera")
		tx.set_value(ids.friendly, "position", Vector2i(14, 10))
		tx.set_value(ids.friendly, "collision_layer", 4)
		tx.set_value(ids.friendly, "faction", "red")
		tx.set_value(ids.friendly, "name", "友方摄像头"))
	c.select(ids.actor)
	_check(w.project_controller.save(), "Save dynamic fixture before ephemeral operations")
	var baseline := _snapshot()
	var disk := _disk(f.folder)
	await f.click(w.menu_bar.analyse_tab)
	var state := c.active.analysis
	c.analysis_progress_changed.connect(func() -> void:
		if c.active != null and c.active.analysis.running:
			seen.append(c.active.analysis.phase)
			samples.append(c.active.analysis.progress))
	_check(state.options.time_limit == null and state.options.strength == "medium" and panel.get_node("%TimeLimit").text.is_empty() and panel.get_node("%Strength").get_item_metadata(panel.get_node("%Strength").selected) == "medium", "Default dynamic form uses automatic horizon and medium intensity")
	await f.click(panel.get_node("%LoadRoute"))
	await f.click(panel.get_node("%GoalTool"))
	await f.pointer(f.cell_point(w.map_view, Vector2i(7, 2)))
	for type in ["camera", "character"]:
		await f.click(panel.get_node("%AddRule"))
		var row: AnalysisRuleRow = panel.rules_box.get_child(panel.rules_box.get_child_count() - 1)
		await _pick(row.node_type, type)
		_check(row.kind.item_count == 1 and row.kind.get_item_metadata(0) == ("camera_enter" if type == "camera" else "vision_enter"), "Dynamic kinds derive from the registry for " + type)
	await f.type_text(panel.get_node("%TimeLimit"), "12", true)
	for invalid in ["0", "100001", "1.5", "true", "bad", "null"]:
		await f.type_text(panel.get_node("%TimeLimit"), invalid, true)
		_check(state.options.time_limit == 12 and panel.get_node("%TimeLimit").text == "12", "Invalid time limit is rejected and restored: " + invalid)
	await f.type_text(panel.get_node("%TimeLimit"), "", true)
	await _pick(panel.get_node("%Strength"), "low")
	w.analysis_controller.set_option("strength", "ultra")
	await suite.frames(3)
	_check(state.options.time_limit == null and state.options.strength == "low" and panel.get_node("%Strength").get_item_metadata(panel.get_node("%Strength").selected) == "low", "Blank restores automatic mode and invalid strength preserves the prior choice")
	await _run_done()
	_check(state.auto_time_limit == 10 and panel.get_node("%TimeHint").text.contains("10 tick"), "Automatic numeric horizon is displayed after preparation")
	_check(seen.any(func(phase: String) -> bool: return phase.contains("Preplay")) and seen.any(func(phase: String) -> bool: return phase.contains("Reviewing candidate")), "Live status presents preplay and numbered native reviews")
	await _select_label("fastest") # New low can avoid all events on the selected route.
	_check(not state.paths.is_empty() and not state.custom.is_empty() and panel.events.text.contains("kernel review") and panel.events.text.contains(" repair") and panel.events.text.contains("Increase on vision entry") and panel.events.text.contains("Increase on camera entry"), "Result details include native review and both dynamic event kinds")
	_check(panel.rules_box.get_child(0).get_node("Invalid").text.contains("Same faction") and panel.rules_box.get_child(1).get_node("Invalid").text.contains("intruder itself"), "Rules display friendly and intruder-self inactive reasons")
	var options := state.options.duplicate(true)
	options.waypoints = []
	var reference := SceneAnalysis.new().analyse(c.active.document, options, state.rules, state.cache)
	_check(state.paths == reference.paths and state.paths.all(func(path: Dictionary) -> bool: return "custom" not in path.labels), "N9 main analysis excludes user waypoints and preserves all four automatic results")
	var custom := SceneAnalysis.new().custom_route(c.active.document, state.options, state.rules, state.cache)
	_check(state.custom.actions == custom.path.actions and state.custom.events == custom.path.events, "Separate stepped custom review equals the public custom_route result")
	var timeline := state.cache.lookup(c.active.document, ids.actor, 10)
	for change in [["PD", "0.25"], ["RiskCost", "15"], ["Response", "1"]]:
		await f.type_text(panel.rules_box.get_child(0).pd if change[0] == "PD" else panel.get_node("%" + change[0]), change[1], true)
		await _run_done()
		_check(state.cache.lookup(c.active.document, ids.actor, 10) == timeline and state.outcome.preplay_reused and panel.get_node("%Status").text.contains("preplay cache reused"), "PD, weight and response-only edits reuse per-map preplay: " + change[0])
	_check(_snapshot() == baseline and _disk(f.folder) == disk and c.active.is_dirty(), "Dynamic inputs dirty only their settings while preserving model, history, export and on-disk bytes until save")
	await _wait_overlay() # Exercise renderer with a deliberately waited, natively verified route.
	_check(not state.waits().is_empty() and state.waits()[0].ticks > 0 and state.selected_path().cdp != null, "Solved overlay contains a real wait and dynamic CDP")
	if f.native:
		await suite.frames(4)
		var image := suite.root.get_texture().get_image()
		var scene := w.map_view.scene
		_check(_color(image, scene.global_position + scene.analysis_center(state.waits()[0].cell), "wait"), "Native canvas paints the blue wait marker")
		var path := state.selected_path()
		_check(_color(image, scene.global_position + scene.analysis_center(path.events[0].cell), "event") and _color(image, scene.global_position + scene.analysis_center(path.events[path.cdp].cell), "cdp"), "Native canvas paints dynamic events and their CDP")
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		suite.root.size = size
		await suite.frames(8)
		panel.get_node("Scroll").ensure_control_visible(panel.results)
		await suite.frames(4)
		var width := 0
		for column in 7: width += panel.results.get_column_width(column)
		_check(panel.get_combined_minimum_size().x <= panel.size.x and width <= panel.results.size.x and panel.get_node("Scroll").get_h_scroll_bar().max_value <= panel.get_node("Scroll").size.x + 1, "Dynamic parameters and seven result columns fit at " + str(size))
	var a := c.active
	w.analysis_controller.set_option("time_limit", 37)
	w.analysis_controller.set_option("strength", "high")
	w.viewport_workspace.show_2d()
	var b := f.add_map("Independent parameters", Vector2i(200, 150))
	w.viewport_workspace.show_analyse()
	await suite.frames(4)
	_check(b.analysis.options.time_limit == null and b.analysis.options.strength == "medium", "Another map starts with independent dynamic defaults")
	await f.type_text(panel.get_node("%TimeLimit"), "23", true)
	await _pick(panel.get_node("%Strength"), "low")
	c.activate(a)
	await suite.frames(4)
	_check(state.options.time_limit == 37 and state.options.strength == "high" and panel.get_node("%TimeLimit").text == "37", "Returning to a map restores its time limit and strength")
	await _cancellations(a, b)
	await _failure()
	state = await _long_start()
	c.close_project()
	await _cancelled(state, "closed")
	f.application.queue_free()
	await suite.frames()

class ReviewBudget extends RefCounted:
	var cancelled := false
	func checkpoint(_force := false) -> bool: return true
	func record_kernel_step(_value: int) -> void: pass
	func record_kernel_init(_value: int) -> void: pass

func _select_label(label: String) -> void:
	var panel := f.workspace.analysis_panel
	var rows := f.context.active.analysis.rows()
	for index in rows.size():
		if label not in rows[index].labels: continue
		var item := panel.results.get_root().get_children()[index]
		panel.get_node("Scroll").ensure_control_visible(panel.results)
		await suite.frames(3)
		panel.results.scroll_to_item(item)
		await suite.frames(3)
		await f.pointer(panel.results.global_position + panel.results.get_item_area_rect(item, 0).get_center())
		return

func _wait_overlay() -> void:
	var c := f.context
	var state := c.active.analysis
	var doc := c.active.document
	var registry := AnalysisRules.new()
	var settings: Dictionary = AnalysisRequest.parse(doc, state.options, state.rules, registry).value
	settings.time_limit = state.auto_time_limit
	var fastest := AnalysisFixture.labelled({"paths": state.paths}, "fastest")
	var plan: Array = [{"name": "wait", "from": settings.start, "to": settings.start, "time": 60}]
	for action: Dictionary in fastest.actions:
		var shifted := action.duplicate()
		shifted.time += 60
		plan.append(shifted)
	var copy := AnalysisSceneCopy.review(doc, settings.intruder, settings.start)
	var reviewed := AnalysisKernelReview.new()
	await reviewed.run(SceneExport.encode(copy.document), doc, settings, state.rules, registry,
		AnalysisDynamicRules.new(doc, settings.intruder, state.rules, registry), plan, state.cache.lookup(doc, settings.intruder, state.auto_time_limit), ReviewBudget.new())
	_check(reviewed.result.ok, "Overlay fixture's deliberate wait is verified by the real kernel")
	state.custom = reviewed.result.path
	state.custom.verification = {"custom": {"consistent": reviewed.result.consistent, "deviation": reviewed.deviation, "corrections": 0, "source_mode": "custom", "review": 1}}
	state.selected = state.rows().size() - 1
	c.analysis_changed.emit()
	await suite.frames(4)

func _cancellations(a: DocumentSession, b: DocumentSession) -> void:
	var c := f.context
	var w := f.workspace
	var panel := w.analysis_panel
	var state := await _long_start()
	for frame in 1000:
		if state.phase.contains("Searching"): break
		await suite.frames(1)
	_check(state.phase.contains("Searching") and panel.run_button.disabled and not panel.get_node("%TimeLimit").editable and panel.get_node("%Strength").disabled and panel.rules_box.get_child(0).pd.editable == false, "Search runs across frames with all analysis inputs locked")
	var inputs := [state.options.duplicate(true), state.rules.duplicate(true)]
	var points: Array = state.options.waypoints.duplicate()
	w.analysis_controller.set_option("risk_cost", 99.0)
	w.analysis_controller.set_rule(-1, AnalysisFixture.rule("area", "all", "enter", 0.1))
	w.analysis_controller.begin_tool("route")
	await f.pointer(f.cell_point(w.map_view, Vector2i(8, 3)))
	_check(state.options == inputs[0] and state.rules == inputs[1] and state.options.waypoints == points and not w.map_view.tool.active, "Locked controls and canvas tools cannot change analysis inputs")
	var progress := state.progress
	await f.click(w.menu_bar.script_tab)
	_check(state.running and state.progress >= progress, "Switching to Script keeps the dynamic task running")
	await f.click(w.menu_bar.edit_tab)
	_check(state.running, "Switching to 2D keeps the task running")
	await f.click(w.menu_bar.analyse_tab)
	await f.click(panel.get_node("%Cancel"))
	await _cancelled(state, "settings retained")
	_check(state.options == inputs[0] and state.rules == inputs[1] and not panel.run_button.disabled and panel.get_node("%TimeLimit").editable, "Explicit cancel keeps settings and unlocks inputs")
	# Cancellation from a public progress observer can occur before _advance returns.
	var cancel_on_progress := func() -> void: w.analysis_controller.cancel()
	c.analysis_progress_changed.connect(cancel_on_progress, CONNECT_ONE_SHOT)
	w.analysis_controller.run()
	await _cancelled(state, "settings retained")
	await _long_start()
	w.viewport_workspace.show_2d()
	c.edit("Cancel on map edit", func(tx: SceneTransaction) -> void: tx.set_value(ids.guard, "name", "守卫改名"))
	w.viewport_workspace.show_analyse()
	await _cancelled(state, "changed")
	await _long_start()
	w.viewport_workspace.show_2d()
	c.undo()
	w.viewport_workspace.show_analyse()
	await _cancelled(state, "changed")
	await _long_start()
	w.viewport_workspace.show_2d()
	c.redo()
	w.viewport_workspace.show_analyse()
	await _cancelled(state, "changed")
	await _long_start()
	c.activate(b)
	await _cancelled(state, "Map switched")
	c.activate(a)
	await suite.frames(4)
	_check(w.project_controller.save(), "Save before clean external reload")
	await _long_start()
	var before := state.options.duplicate(true)
	var value := NodeCodec.encode(a.document.node(ids.guard))
	value.properties.name = "外部重载守卫"
	var file := FileAccess.open(c.project_root.path_join(a.files[ids.guard]), FileAccess.WRITE)
	file.store_string(NodeCodec.write(value))
	file.close()
	w.project_controller.check_external_changes()
	await _cancelled(state, "reloaded")
	_check(c.active != a and c.active.uid == a.uid and c.active.analysis != state and c.active.analysis.options == before and c.active.document.node(ids.guard).props.name == "外部重载守卫" and c.active.analysis.cache.lookup(c.active.document, ids.actor, 10) == null, "External reload restores saved inputs in a fresh state and cancels the old job")
	state = await _long_start()
	c.actions.trigger(&"simulation.run")
	await _cancelled(state, "Simulation started")
	_check(c.simulation != null, "Real simulation start path remains available")
	w.simulation_controller.stop_simulation()
	await f.click(w.menu_bar.analyse_tab)

func _failure() -> void:
	var c := f.context
	var w := f.workspace
	var state := c.active.analysis
	w.analysis_controller.set_option("time_limit", 6)
	w.analysis_controller.set_option("goal", Vector2i(4, 2))
	w.analysis_controller.set_option("strength", "high")
	w.viewport_workspace.show_2d()
	c.edit("Reactive failure UI", func(tx: SceneTransaction) -> void:
		tx.set_value(ids.actor, "collision_layer", 1)
		tx.set_value(ids.actor, "facing", "right")
		tx.set_value(ids.actor, "actions", [{"name": "right", "quota": 1}, {"name": "destroy"}, {"name": "wait", "quota": 1}])
		tx.set_value(ids.guard, "position", Vector2i(4, 2))
		tx.set_value(ids.guard, "collision_layer", 2)
		tx.set_value(ids.guard, "facing", "left")
		tx.set_value(ids.guard, "route", [{"cell": Vector2i(4, 2), "wait": 10}])
		BehaviorFixture.assign(tx, ids.guard)
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(3, 2): true})
		tx.set_value(wall, "collision_layer", 3)
		tx.set_value(wall, "destroy_quota_cost", 1)
		tx.set_value("map", "interaction_rule", "capture")
		tx.set_value("map", "capture_catcher", "blue"))
	w.viewport_workspace.show_analyse()
	w.analysis_controller.set_rule(-1, AnalysisFixture.rule("terrain", "kind:wall_preset", "destroy", 0.3))
	await _run_done()
	_check(state.paths.is_empty() and not state.outcome.failures.is_empty() and seen.any(func(phase: String) -> bool: return phase.contains("Repair round")), "Reactive failure displays numbered correction phases and no successful result")
	_check(w.analysis_panel.events.text.contains("captured") and w.analysis_panel.events.text.contains("Step ") and w.analysis_panel.events.text.contains("tick") and not w.analysis_panel.events.text.contains("{ "), "Readable failed-candidate details are visible even when every route fails")
