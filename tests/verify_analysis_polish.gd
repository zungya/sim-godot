## Stage 1 corridor domain, quality, bounds, cancellation and compact-cost contracts.
extends VerifySuite
const F := preload("res://tests/helpers/analysis_fixture.gd")

class Budget extends RefCounted:
	var cancelled := false
	func checkpoint(_force := false) -> bool: return true
	func update_progress(_fraction: float) -> void: pass

func _init() -> void: call_deferred("_run")

func _drive(task: AnalysisTask) -> Dictionary:
	while not task.done:
		task.step(12000)
		await frames(1)
	return task.result

func _detour() -> void:
	var doc := F.document(5, 3, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "position", Vector2i(0, 1))
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(4, 2))
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(1, 1): true, Vector2i(2, 1): true, Vector2i(3, 1): true}}]))
	var rules := [F.rule("camera", "all", "camera_enter", 0.9)]
	var options := {"goal": Vector2i(4, 1), "strength": "low", "time_limit": 8}
	var before := SceneExport.text(doc)
	var cache := AnalysisTimelineCache.new()
	var solver := SceneAnalysis.new()
	var task := solver.create_task(doc, options, rules, cache)
	var result := await _drive(task)
	check(result.ok and result.has("corridor") and not result.search_skipped and result.corridor.scale <= 30000000 and task.search_count == 1 and task.review_count <= 4, "Low runs one bounded time search and at most one native review per objective")
	check(result.corrections.values().all(func(value: int) -> bool: return value == 0), "Low never repairs candidates")
	for mode in AnalysisTask.MODES: check(not F.labelled(result, mode).is_empty(), "Each objective has a natively verified route: " + mode)
	var fastest := F.labelled(result, "fastest")
	var stealth := F.labelled(result, "stealthiest")
	check(fastest.ticks == 4 and fastest.pd > 0.0 and stealth.pd == 0.0 and stealth.ticks > fastest.ticks, "Low can take a spatial detour rather than only insert waits")
	check(SceneExport.text(doc) == before, "Corridor search and replay do not modify the source model/export")
	var settings: Dictionary = AnalysisRequest.parse(doc, options, rules, solver.registry).value
	var sources := AnalysisDynamicRules.new(doc, "character", rules, solver.registry)
	var timeline := cache.lookup(doc, "character", 8)
	var graph := AnalysisGraph.new(doc, "character", rules, solver.registry)
	var budget := Budget.new()
	var back: Dictionary = await AnalysisCooperativeSearch.reverse(graph, graph.index(options.goal), -1, budget.checkpoint)
	var corridor := AnalysisCorridor.new()
	await corridor.build(graph, settings, sources, timeline, back, false, budget)
	check(corridor.routes.size() >= 2 and corridor.routes.size() <= 3 and corridor.routes.all(func(plan: Array) -> bool: return corridor.routes.count(plan) == 1), "Proposals are distinct and include alternatives to the static fastest route")
	check(absf(corridor.exposure[graph.index(Vector2i(2, 1))] - 0.9 * timeline.frames.size()) < 1e-9, "Coverage exposure counts every preplay frame weighted by rule PD")
	var shorter := settings.duplicate()
	shorter.time_limit = 4
	var clipped := AnalysisCorridor.new()
	await clipped.build(graph, shorter, sources, timeline, back, false, budget)
	var frame_count := timeline.frames.filter(func(frame: Dictionary) -> bool: return frame.time <= 4 * 60).size()
	check(absf(clipped.exposure[graph.index(Vector2i(2, 1))] - 0.9 * frame_count) < 1e-9, "Exposure statistics truncate reused longer timelines at the current horizon")
	var full := AnalysisDynamicCosts.new()
	var compact := AnalysisDynamicCosts.new()
	var allowed := {0: true, 1: true, 2: true, 3: true, 4: true}
	await full.build(doc, settings, sources, timeline, budget)
	await compact.build(doc, settings, sources, timeline, budget, false, allowed)
	var same := true
	for layer in full.layers + 1:
		for cell: int in allowed:
			if compact.settled[layer].size() != allowed.size() or compact.detector[layer].size() != allowed.size(): same = false
			if compact.opening(cell) != full.opening(cell): same = false
			if layer > 0:
				for target: int in allowed:
					if compact.edge(layer - 1, layer, cell, target) != full.edge(layer - 1, layer, cell, target): same = false
	check(same and compact.storage_count == 5 and full.storage_count == 15, "Compact tables store corridor cells only and preserve exact entry/occupancy costs")

func _wide() -> void:
	var doc := F.document(100, 100, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(99, 99)))
	var task := SceneAnalysis.new().create_task(doc, {"goal": Vector2i(1, 0), "strength": "medium", "time_limit": 1000}, [F.rule("camera", "all", "camera_enter", 0.4)])
	var result := await _drive(task)
	check(result.ok and result.scale > 30000000 and not result.search_skipped and result.corridor.level == "medium" and result.corridor.scale <= 30000000 and task.search_count > 0, "Over-limit medium uses a bounded wide corridor and keeps medium intensity")
	check(result.paths.all(func(path: Dictionary) -> bool: return path.has("trace") and not path.trace.is_empty() and not path.verification.is_empty()), "Wide-corridor results still contain native traces and successful review provenance")
	check(result.warnings.any(func(text: String) -> bool: return text.contains("Medium wide corridor")), "Medium reports its actual wide-corridor choice")

func _reduction_cancel() -> void:
	var doc := F.document(100, 100, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(99, 99)))
	var rules := [F.rule("camera", "all", "camera_enter", 0.4)]
	var registry := AnalysisRules.new()
	var budget := Budget.new()
	var graph := AnalysisGraph.new(doc, "character", rules, registry)
	var settings: Dictionary = AnalysisRequest.parse(doc, {"goal": Vector2i(99, 0), "time_limit": 20000}, rules, registry).value
	var copy := AnalysisSceneCopy.preplay(doc, "character")
	var timeline := AnalysisTimeline.new()
	await timeline.capture(Simulation.new(SceneExport.encode(copy.document), PackedStringArray()), "", budget.checkpoint)
	var sources := AnalysisDynamicRules.new(doc, "character", rules, registry)
	var back: Dictionary = await AnalysisCooperativeSearch.reverse(graph, graph.index(settings.goal), -1, budget.checkpoint)
	var corridor := AnalysisCorridor.new()
	await corridor.build(graph, settings, sources, timeline, back, true, budget)
	check(not corridor.cells.is_empty() and corridor.radius < 6 and corridor.scale <= 30000000 and corridor.attempts[0].scale > 30000000, "Wide corridors progressively narrow before a bounded search")
	settings.time_limit = 100000
	await frames(1)
	# Even the one-route, zero-radius domain exceeds the cap: selection must report fallback.
	corridor = AnalysisCorridor.new()
	await corridor.build(graph, settings, sources, timeline, back, false, budget)
	check(corridor.cells.is_empty() and corridor.radius == 0 and corridor.route_count == 1 and corridor.scale > 30000000 and corridor.attempts.size() >= 5, "Only exhausted radius/route reductions permit wait-insertion fallback")
	var task := SceneAnalysis.new().create_task(doc, {"goal": Vector2i(1, 0), "time_limit": 8, "strength": "low"}, rules)
	var original := SceneExport.text(doc)
	for index in 10000:
		task.step(100)
		if task.done or task.phase == "low:corridor": break
		if index % 100 == 0: await frames(1)
	check(not task.done and task.phase == "low:corridor", "Corridor proposal work cooperatively yields")
	task.cancel()
	check(task.done and task.cancelled and task.result.is_empty() and SceneExport.text(doc) == original, "Cancelling corridor construction releases work without publishing or mutating the scene")

func _run() -> void:
	await _detour()
	await _wide()
	await _reduction_cancel()
	finish("Analysis polish")
