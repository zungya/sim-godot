## High repair incident geometry, bounded proposals, frozen reactive dataset and native metrics.
extends VerifySuite
const F := preload("res://tests/helpers/analysis_fixture.gd")

class Budget extends RefCounted:
	var cancelled := false
	func checkpoint(_force := false) -> bool: return true
	func record_kernel_step(_usec: int) -> void: pass
	func record_kernel_init(_usec: int) -> void: pass

func _init() -> void: call_deferred("_run")

func _incident() -> void:
	var doc := F.document(5, 3, func(tx: SceneTransaction) -> void:
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(4, 2))
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(1, 0): true, Vector2i(1, 1): true, Vector2i(2, 1): true}}]))
	var rules := [F.rule("camera", "all", "camera_enter", 0.4)]
	var registry := AnalysisRules.new()
	var settings: Dictionary = AnalysisRequest.parse(doc, {"goal": Vector2i(4, 0), "time_limit": 8}, rules, registry).value
	var sources := AnalysisDynamicRules.new(doc, "character", rules, registry)
	var budget := Budget.new()
	var forecast := AnalysisTimeline.new()
	var before := AnalysisSceneCopy.preplay(doc, "character")
	await forecast.capture(Simulation.new(SceneExport.encode(before.document), PackedStringArray()), "", budget.checkpoint)
	var copy := AnalysisSceneCopy.review(doc, "character", Vector2i.ZERO)
	var plan: Array = []
	for index in 4: plan.append({"name": "right", "from": Vector2i(index, 0), "to": Vector2i(index + 1, 0), "time": (index + 1) * 60})
	var run := AnalysisKernelReview.new()
	await run.run(SceneExport.encode(copy.document), doc, settings, rules, registry, sources, plan, forecast, budget)
	check(run.result.ok and run.result.path.events.size() == 1, "Incident fixture is an actual successful native review with a camera enter")
	var graph := AnalysisGraph.new(doc, "character", rules, registry)
	var incident := await AnalysisRepairProposals.incident(graph, run, forecast, sources, budget.checkpoint)
	check(incident.cells.size() == 3 and incident.cells.has(graph.index(Vector2i(2, 1))) and incident.sources[0].source == "camera", "Source penalty covers the entire actual detection frame, including unvisited cells")
	var penalties := await AnalysisRepairProposals.penalties(graph, incident.cells, {3: true}, 2, budget.checkpoint)
	check(penalties.size() == 4 and penalties[graph.index(Vector2i(2, 1))] > 0 and penalties[3] > 0, "Source geometry and used suffix cells independently diversify proposals")
	var same := plan.duplicate(true)
	same[0].forecast_risk = 9
	check(AnalysisRepairProposals.key(plan) == AnalysisRepairProposals.key(same), "Native duplicate detection ignores forecast-only annotations")
	check(run.result.path.pd == 0.4 and run.result.path.events[0].pd == 0.4, "Proposal penalties never alter the native PD or events")

func _repairs() -> void:
	var doc := F.document(7, 5, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1)
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "position", Vector2i(3, 2))
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "collision_layer", 2)
		tx.set_value(guard, "facing", "up")
		tx.set_value(guard, "vision_range", 5)
		tx.set_value(guard, "vision_angle", 90)
		tx.set_value(guard, "awareness_range", 0)
		BehaviorFixture.assign(tx, guard)
		tx.set_value("behaviorTree", "root", BehaviorTemplates.all()["Stationary guard"]))
	var task := SceneAnalysis.new().create_task(doc, {"goal": Vector2i(6, 0), "time_limit": 14, "strength": "high"}, [F.rule("character", "all", "vision_enter", 0.4)])
	while not task.done:
		task.step(12000)
		await frames(1)
	var result := task.result
	var counts := {}
	var broad := false
	for record: Dictionary in result.repair_log:
		if not record.has("proposal"): continue
		var key := "%s:%d" % [record.mode, record.round]
		if record.outcome in ["verified", "failed"]: counts[key] = counts.get(key, 0) + 1
		broad = broad or record.coverage_cells > 1
	check(result.ok and broad and counts.values().any(func(count: int) -> bool: return count >= 3), "Reactive high repairs natively review at least three distinct continuations and penalize whole source coverage")
	check(counts.values().all(func(count: int) -> bool: return count <= AnalysisTask.HIGH_PROPOSALS) and result.corrections.values().all(func(count: int) -> bool: return count <= AnalysisTask.HIGH_ROUNDS), "Distinct repair proposals and cumulative rounds stay within the high budgets")

func _dataset() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = AnalysisChasingFixture.SEED
	b.seed = AnalysisChasingFixture.SEED
	var same := true
	var types := true
	for trial in 3:
		var first := AnalysisChasingFixture.generate(a, trial)
		var second := AnalysisChasingFixture.generate(b, trial)
		var x := SceneExport.encode(first.doc)
		var y := SceneExport.encode(second.doc)
		x.erase("uid")
		y.erase("uid")
		same = same and x == y
		var stationary: SceneNode = first.doc.node(first.guards[0])
		var patrol: SceneNode = first.doc.node(first.guards[1])
		types = types and stationary.props.route.is_empty() and not patrol.props.route.is_empty() and first.doc.node(stationary.props.behavior).props.root == BehaviorTemplates.all()["Stationary guard"] and first.doc.node(patrol.props.behavior).props.root == BehaviorTemplates.patrol_guard()
	check(same and AnalysisChasingFixture.COUNT == 30, "AC-P7 fixed seed reproduces the 30-map dataset layout and configuration")
	check(types, "Each chasing map has both stationary and patrolling guards that chase and remember")

func _fallback() -> void:
	var doc := F.document(100, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "quota", 5)
		tx.set_value("character", "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(99, 0)))
	var budget := Budget.new()
	# No guards, doors or changing camera cells: this single-frame forecast is exactly constant.
	var timeline := AnalysisTimeline.new()
	timeline.horizon = 100000
	var copy := AnalysisSceneCopy.preplay(doc, "character")
	await timeline.capture(Simulation.new(SceneExport.encode(copy.document), PackedStringArray()), "", budget.checkpoint)
	var cache := AnalysisTimelineCache.new()
	cache.store(doc, "character", timeline)
	var results := {}
	for level in ["medium", "high"]:
		var task := SceneAnalysis.new().create_task(doc, {"goal": Vector2i(16, 0), "time_limit": 100000, "strength": level}, [F.rule("camera", "all", "camera_enter", 0.4)], cache)
		while not task.done:
			task.step(12000)
			await frames(1)
		results[level] = task.result
		check(task.result.ok and task.result.corridor.wait_fallback and task.result.search_skipped and task.search_count == 0,
			"N14 exhausted narrow corridor falls back to native-reviewed wait-insertion candidates: " + level)
		check(task.result.warnings.any(func(text: String) -> bool: return text.contains("wait insertion")) and task.result.paths.all(func(path: Dictionary) -> bool: return not path.trace.is_empty()), "Fallback explains the reduction and retains actual native traces: " + level)
	check(F.labelled(results.medium, "fastest").actions == F.labelled(results.high, "fastest").actions, "High fallback includes the same verified medium action chain")
	check(results.high.warnings == results.medium.warnings, "High fallback reports exactly the medium warnings, without a corridor width reduction")

func _copy_yields() -> void:
	var doc := F.document(3, 2, func(tx: SceneTransaction) -> void:
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(2, 1)))
	var task := SceneAnalysis.new().create_task(doc, {"goal": Vector2i(2, 0), "time_limit": 4}, [F.rule("camera", "all", "camera_enter", 0.4)])
	task.step(1000000)
	check(not task.done and task.phase == "prepare:review_copy", "N15 yields before copying/exporting the review scene, even with a large slice budget")
	task.step(1000000)
	check(not task.done and task.phase == "prepare:preplay_copy", "N15 yields between the review and preplay copy/export pairs")
	task.cancel()
	check(task.done and task.cancelled and task.result.is_empty() and not task.max_analysis_step_phase.is_empty(), "Copy-boundary cancellation releases work and exposes the measured phase")

func _dense_comparison() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = AnalysisDenseFixture.TUNING_SEED
	b.seed = AnalysisDenseFixture.TUNING_SEED
	var first := AnalysisDenseFixture.generate(a)
	var second := AnalysisDenseFixture.generate(b)
	var x := SceneExport.encode(first.doc)
	var y := SceneExport.encode(second.doc)
	x.erase("uid")
	y.erase("uid")
	check(x == y and first.guards.size() == 6 and first.cameras.size() == 3 and first.doc.grid_size() == Vector2i(30, 20), "P12 tuning fixture reproduces the dense 30x20 layout with six guards and three cameras")
	check(first.doc.node("map").props.interaction_rule == "capture" and first.doc.node("map").props.capture_catcher == "blue" and first.guards.all(func(id: String) -> bool: return first.doc.node(first.doc.node(id).props.behavior).props.root == BehaviorTemplates.patrol_guard()), "Dense fixture really captures and all six guards chase and remember")
	var medium := {"ok": true, "objective": [50, 0], "ticks": 50, "pd": 0.0}
	var high := {"ok": true, "objective": [48, 999], "ticks": 48, "pd": 0.4}
	check(AnalysisObjectiveComparison.classify(medium, high) == "better", "Fastest compares tick before PD, including a useful PD-for-time tradeoff")
	check(AnalysisObjectiveComparison.classify({"ok": false}, high) == "high_only" and AnalysisObjectiveComparison.classify(medium, {"ok": false}) == "medium_only" and AnalysisObjectiveComparison.classify({"ok": false}, {"ok": false}) == "neither", "Per-map comparison distinguishes unique routes and jointly failed maps")

func _run() -> void:
	await _incident()
	_dataset()
	await _repairs()
	await _fallback()
	await _copy_yields()
	_dense_comparison()
	finish("Analysis polish high")
