extends VerifySuite
const F := preload("res://tests/helpers/analysis_fixture.gd")
const D := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
const O := preload("res://tests/helpers/analysis_dynamic_oracle.gd")
var solver := SceneAnalysis.new()

class Budget extends RefCounted:
	var cancelled := false
	func checkpoint(_force := false) -> bool: return true
	func update_progress(_fraction: float) -> void: pass
	func record_kernel_step(_usec: int) -> void: pass
	func record_kernel_init(_usec: int) -> void: pass

func _init() -> void: call_deferred("_run")

func _drive(task: AnalysisTask) -> Dictionary:
	var previous := 0.0
	var monotone := true
	while not task.done:
		task.step()
		monotone = monotone and task.progress >= previous and task.progress <= 1.0
		previous = task.progress
		await frames(1)
	check(monotone and task.progress == 1.0, "Task progress is monotone and completes at one")
	return task.result

func _settings(doc: SceneDocument, options: Dictionary, rules: Array) -> Dictionary:
	var parsed := AnalysisRequest.parse(doc, options, rules, solver.registry)
	check(parsed.ok, "Dynamic test settings are valid")
	return parsed.value

func _edit(doc: SceneDocument, build: Callable) -> void:
	var tx := SceneTransaction.new(doc, "Dynamic test")
	build.call(tx)
	check(tx.validate().is_empty(), "Dynamic fixture transaction is valid")
	var edit := tx.commit()
	if edit != null: edit.apply(doc)

func _compare(doc: SceneDocument, settings: Dictionary, path: Dictionary, rules: Array) -> void:
	var replay := O.replay(doc, settings, path, rules)
	var expected: Array = path.events.map(func(event: Dictionary) -> Array: return [event.rule, event.source, event.kind, event.time, event.cell, event.pd])
	check(replay.ok and replay.time == path.time and replay.events == expected, "Independent kernel replay matches actions, event sources/times/order/cells")
	check(absf(replay.metrics.pd - path.pd) < 1e-12 and absf(replay.metrics.pi - path.pi) < 1e-12 and replay.metrics.cdp == path.cdp, "Independent PD/PI/CDP match native reported metrics")

func _selection(result: Dictionary, settings: Dictionary) -> void:
	if not result.ok: return
	for mode: String in AnalysisTask.MODES:
		var chosen := F.labelled(result, mode)
		check(not chosen.is_empty(), "Every successful candidate competes for all four objectives")
		var own := AnalysisObjective.measured(mode, chosen, settings)
		for other: Dictionary in result.paths:
			check(not AnalysisObjective.before(AnalysisObjective.measured(mode, other, settings), own), "No reported route is better for another route's automatic label: " + mode)
	for path: Dictionary in result.paths:
		var selected: Dictionary = path.verification[path.labels[0]]
		for mode: String in path.labels:
			var info: Dictionary = path.verification[mode]
			check(info == selected and info.consistent == info.deviation.is_empty() and info.review >= 1 and info.source_mode in AnalysisTask.MODES + ["custom"], "Merged labels retain the actual selected native review and its provenance")

func _readable_failure(run: AnalysisKernelReview, code: String, step: int, time: int, names: Array, detail: String) -> void:
	check(not run.result.ok, "Readable diagnostic is still a failed native review")
	var failure: Dictionary = run.result.failure
	check(failure.code == code and failure.step == step and failure.time == time and failure.tick == time / 60.0, "Readable failure preserves code, step and native time")
	check(failure.reason.contains("Step %d" % step) and failure.reason.contains("tick %s" % (str(time / 60) if time % 60 == 0 else String.num(time / 60.0, 6))) and failure.reason.contains(detail), "Failure describes step, tick and the specific problem: " + failure.reason)
	var quoted := "\"%s\""
	check(names.all(func(name: String) -> bool: return failure.reason.contains(quoted % name)), "Failure names the related scene objects")
	check(["{", "}", "actor_id", "target_missing", "success", "cause", "character_2"].all(func(token: String) -> bool: return not failure.reason.contains(token)), "Failure does not print dictionaries or internal fields")

func _camera_permissions() -> void:
	var doc := F.document(3, 2, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "collision_layer", 2)
		var solid := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(0, 1): true, Vector2i(1, 1): true, Vector2i(2, 1): true})
		tx.set_value(solid, "can_be_destroyed", false)
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(1, 0))
		tx.set_value(camera, "collision_layer", 2)
		tx.set_value(camera, "can_be_destroyed", true)
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "position", Vector2i(2, 1))
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "collision_layer", 4))
	var baseline := AnalysisGraph.new(doc, "character", [], solver.registry)
	var unruled := solver.analyse(doc, {"goal": Vector2i(2, 0)}, [])
	check(unruled.ok and unruled.paths[0].destructions == 1 and unruled.paths[0].pd == 0.0, "Scene permissions allow an unruled blocking camera in static analysis")
	for rules: Array in [[F.rule("camera", "all", "camera_enter", 0.4)], [F.rule("character", "all", "vision_enter", 0.4)], [F.rule("camera", "all", "camera_enter", 0.4), F.rule("character", "all", "vision_enter", 0.4)]]:
		var graph := AnalysisGraph.new(doc, "character", rules, solver.registry)
		check(graph.blocked == baseline.blocked and graph.breach == baseline.breach and graph.destroy_rules == baseline.destroy_rules and graph.to == baseline.to, "Dynamic rules never change static traversal or destruction permission")
		for strength in ["low", "medium", "high"]:
			var task := solver.create_task(doc, {"goal": Vector2i(2, 0), "strength": strength}, rules)
			var result := await _drive(task)
			check(result.ok and task.review_count > 0 and result.paths.all(func(path: Dictionary) -> bool: return path.destructions == 1 and path.events.all(func(event: Dictionary) -> bool: return event.kind != "destroy")), "Every strength reviews the unruled camera breach without a destruction PD event")
			for path: Dictionary in result.paths: _compare(doc, task.settings, path, rules)
		var custom_task := solver.create_task(doc, {"goal": Vector2i(2, 0)}, rules, null, true)
		var custom := await _drive(custom_task)
		check(custom.ok and custom.path.destructions == 1, "Dynamic custom route also reviews an unruled breach")
		_compare(doc, custom_task.settings, custom.path, rules)
	_edit(doc, func(tx: SceneTransaction) -> void: tx.set_value("camera", "can_be_destroyed", false))
	check(not solver.analyse(doc, {"goal": Vector2i(2, 0)}, []).ok, "An indestructible camera still blocks the only route")

func _registry() -> void:
	check(solver.registry.entries("character", true).map(func(type: AnalysisRuleType) -> String: return type.id) == ["vision_enter"], "Character has only the registered dynamic vision rule")
	check(solver.registry.entries("camera", true).map(func(type: AnalysisRuleType) -> String: return type.id) == ["camera_enter"], "Camera has only the registered dynamic detector rule")
	var doc := F.document(4, 2, func(tx: SceneTransaction) -> void:
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(3, 1))
		tx.set_value(camera, "faction", "red"))
	var rules := [F.rule("camera", "all", "camera_enter", 0.4), F.rule("character", "node:character", "vision_enter", 0.5)]
	var task := solver.create_task(doc, {"goal": Vector2i(3, 0)}, rules)
	var result := await _drive(task)
	check(result.ok and not result.has("dynamic") and task.review_count == 0 and task.timings.preplay == 0, "Inactive friendly/self rules use the unchanged static path without preplay/review")
	check(result.ignored_rules.size() == 2 and result.ignored_rules.any(func(row: Dictionary) -> bool: return row.reason == "intruder"), "Inactive dynamic rules list explicit reasons")
	for bad in [[F.rule("camera", "all", "vision_enter", 0.4)], [rules[0], rules[0]]]:
		check(not solver.analyse(doc, {"goal": Vector2i(3, 0)}, bad).ok, "Wrong rule type and duplicate target are rejected")
	for pair in [["time_limit", 0], ["time_limit", 100001], ["time_limit", 1.5], ["time_limit", true], ["strength", "ultra"]]:
		var request := solver.analyse(doc, {"goal": Vector2i(3, 0), pair[0]: pair[1]}, rules)
		check(not request.ok and request.diagnostics.any(func(issue: Diagnostic) -> bool: return issue.field == pair[0]), "Dynamic input boundary locates " + pair[0])
	var modules: Array = AnalysisRules.MODULES.duplicate()
	modules.append(preload("res://tests/helpers/analysis_dynamic_extra_rule.gd"))
	_edit(doc, func(tx: SceneTransaction) -> void:
		var area := SimulationFixture.node(tx, &"area")
		tx.set_value(area, "cells", {Vector2i.ZERO: true, Vector2i(1, 0): true, Vector2i(2, 0): true}))
	var extended := SceneAnalysis.new(AnalysisRules.new(modules))
	result = await _drive(extended.create_task(doc, {"goal": Vector2i(3, 0)}, [F.rule("area", "all", "test_tick_area", 0.4)]))
	check(result.ok and result.dynamic and result.paths.all(func(path: Dictionary) -> bool: return path.events.any(func(event: Dictionary) -> bool: return event.kind == "test_tick_area")), "A fixture dynamic hook participates without changes to search or review")

func _copies_cache() -> void:
	var doc := F.document(4, 3, func(tx: SceneTransaction) -> void:
		var second := SimulationFixture.node(tx, &"character")
		tx.set_value(second, "position", Vector2i(0, 2))
		tx.set_value(second, "controller", "formatInput")
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(3, 2))
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(1, 1): true}}])
		SimulationFixture.logic(tx, [{"type": "eliminated", "character": "character"}], [])
		SimulationFixture.logic(tx, [{"type": "every", "ticks": 2}], [], [{"type": "actor_is", "character": "character"}])
		SimulationFixture.logic(tx, [{"type": "eliminated", "character": "character"}, {"type": "every", "ticks": 3}], []))
	var original := SceneExport.text(doc)
	var original_nodes: Array = []
	for id in doc.ids(): original_nodes.append(doc.node(id))
	var session := DocumentSession.new()
	session.document = doc
	var state := session.history.state_id()
	var dirty := session.is_dirty()
	var copy := AnalysisSceneCopy.preplay(doc, "character")
	check(copy.ok and copy.document.node("character_2").props.controller == "directInput" and not copy.document.has("character") and not copy.document.has("rule_1") and not copy.document.has("rule_2") and copy.document.node("rule_3").props.when == [{"type": "every", "ticks": 3}], "Preplay removes referring timings/condition rules before validated deletion")
	var reviewed := AnalysisSceneCopy.review(doc, "character", Vector2i.ZERO)
	check(reviewed.ok and reviewed.document.node("character").props.controller == "formatInput" and reviewed.document.node("character_2").props.controller == "directInput", "Review uses a validated private external-input copy")
	var rules := [F.rule("camera", "all", "camera_enter", 0.4)]
	var cache := AnalysisTimelineCache.new()
	var task := solver.create_task(doc, {"intruder": "character", "goal": Vector2i(3, 0), "time_limit": 8, "strength": "low"}, rules, cache)
	var first := await _drive(task)
	check(first.ok and not first.preplay_reused, "Initial preplay is cached")
	var second := await _drive(solver.create_task(doc, {"intruder": "character", "goal": Vector2i(2, 0), "time_limit": 7, "strength": "low", "risk_cost": 20.0, "response_time": 1}, [F.rule("camera", "all", "camera_enter", 0.8)], cache))
	check(second.ok and second.preplay_reused, "PD, weights, response and goal changes reuse a longer forecast")
	check(cache.lookup(doc, "character", 9) == null and cache.lookup(doc, "character_2", 8) == null, "Longer horizon or changed intruder invalidate lookup")
	var timeline := cache.lookup(doc, "character", 8)
	var native := Simulation.new(SceneExport.encode(copy.document), PackedStringArray())
	for frame: Dictionary in timeline.frames:
		native.advance_to(frame.time)
		check(native.time == frame.time and frame.cameras.camera.cells == native.display_cells("camera") and frame.cameras.camera.frame == native.camera_frame("camera"), "Cached camera frames match an independent native run")
	check(SceneExport.text(doc) == original and session.history.state_id() == state and session.is_dirty() == dirty, "Preplay and review leave document/history untouched")
	var index := 0
	for id in doc.ids():
		check(doc.node(id) == original_nodes[index], "Private kernel copies preserve frozen model identity")
		index += 1
	var switched := await _drive(solver.create_task(doc, {"intruder": "character_2", "goal": Vector2i(1, 2), "time_limit": 6, "strength": "low"}, rules, cache))
	check(switched.ok and not switched.preplay_reused, "A different valid intruder gets a new forecast")
	_edit(doc, func(tx: SceneTransaction) -> void: tx.set_value("map", "name", "Changed map"))
	check(cache.lookup(doc, "character", 8) == null, "A map edit invalidates the cached timeline")

func _forecast(doc: SceneDocument, settings: Dictionary) -> AnalysisTimeline:
	var copy := AnalysisSceneCopy.preplay(doc, settings.intruder)
	check(copy.ok, "Forecast copy is valid")
	var kernel := Simulation.new(SceneExport.encode(copy.document), PackedStringArray())
	var timeline := AnalysisTimeline.new()
	timeline.horizon = settings.time_limit
	var budget := Budget.new()
	while true:
		await timeline.capture(kernel, "", budget.checkpoint)
		if kernel.time >= settings.time_limit * 60: break
		kernel.advance_to(mini(kernel.next_time(), settings.time_limit * 60))
	return timeline

func _review(doc: SceneDocument, settings: Dictionary, rules: Array, actions: Array) -> AnalysisKernelReview:
	var run := AnalysisKernelReview.new()
	var scene := AnalysisSceneCopy.review(doc, settings.intruder, settings.start)
	check(scene.ok, "Manual review scene is valid")
	await run.run(SceneExport.encode(scene.document), doc, settings, rules, solver.registry, AnalysisDynamicRules.new(doc, settings.intruder, rules, solver.registry), actions, await _forecast(doc, settings), Budget.new())
	return run

func _events_failures() -> void:
	var doc := F.document(5, 2, func(tx: SceneTransaction) -> void:
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(4, 1))
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(1, 0): true}}, {"ticks": 1, "cells": {Vector2i(2, 0): true}}]))
	_edit(doc, func(tx: SceneTransaction) -> void: tx.set_value("character", "name", "入侵者"))
	var rules := [F.rule("camera", "all", "camera_enter", 0.5)]
	var settings := _settings(doc, {"goal": Vector2i(2, 0), "time_limit": 8}, rules)
	var actions: Array = []
	var position := Vector2i.ZERO
	for name: String in ["right", "right", "wait", "right", "left"]:
		var next: Vector2i = position + Simulation.MOVES[name] if name != "wait" else position
		actions.append({"name": name, "time": (actions.size() + 1) * 60, "from": position, "to": next})
		position = next
	var run := await _review(doc, settings, rules, actions)
	check(run.result.ok and run.result.path.events.map(func(event: Dictionary) -> int: return event.time) == [120, 180, 300], "Integer departures check old cells first; waits and re-entry count only enters")
	_compare(doc, settings, run.result.path, rules)
	var bad := actions.duplicate(true)
	bad[0].name = "attack"
	run = await _review(doc, settings, rules, bad)
	check(not run.result.ok and run.result.failure.step == 1 and run.result.failure.code == "unavailable" and run.result.failure.time == 0, "Unavailable action records first step and native time")
	_readable_failure(run, "unavailable", 1, 0, ["入侵者"], "attacking unavailable")
	settings.time_limit = 1
	run = await _review(doc, settings, rules, actions)
	check(not run.result.ok and run.result.failure.code == "time_limit" and run.result.failure.time == 60, "Horizon failure records its native deadline")
	_readable_failure(run, "time_limit", 2, 60, ["入侵者"], "time limit")
	settings.time_limit = 8
	bad = actions.duplicate(true)
	bad[0].time = 120
	run = await _review(doc, settings, rules, bad)
	_readable_failure(run, "mismatch", 1, 60, ["入侵者"], "Expected completion at tick 2; completed at tick 1")
	bad = actions.duplicate(true)
	bad[0].to = Vector2i(2, 0)
	run = await _review(doc, settings, rules, bad)
	_readable_failure(run, "mismatch", 1, 60, ["入侵者"], "Expected cell")
	bad = actions.duplicate(true)
	bad[0].source = "camera"
	run = await _review(doc, settings, rules, bad)
	_readable_failure(run, "mismatch", 1, 60, ["入侵者", doc.node("camera").props.name], "Expected target")
	run = await _review(doc, settings, rules, actions.slice(0, 1))
	_readable_failure(run, "goal", 2, 60, ["入侵者"], "without reaching goal")
	_edit(doc, func(tx: SceneTransaction) -> void:
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "position", Vector2i(1, 0))
		tx.set_value(guard, "name", "拦路守卫")
		tx.set_value(guard, "faction", "blue"))
	settings.time_limit = 8
	run = await _review(doc, settings, rules, actions)
	check(not run.result.ok and run.result.failure.code == "mismatch" and run.result.failure.step == 1, "Unexpected character blocking rejects the candidate")
	_readable_failure(run, "mismatch", 1, 60, ["入侵者", "拦路守卫"], "Blocked")
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.set_value("character_2", "collision_layer", 4)
		tx.set_value("map", "interaction_rule", "capture")
		tx.set_value("map", "capture_catcher", "blue"))
	run = await _review(doc, settings, rules, actions)
	check(not run.result.ok and run.result.failure.code == "eliminated" and run.result.failure.step == 1, "Capture rejects even a nonblocking destination")
	_readable_failure(run, "eliminated", 1, 60, ["入侵者", "拦路守卫"], "captured")
	# Destruction at a frame-switch tick retains the prior enter, never later camera events.
	doc = F.document(3, 2, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "name", "入侵者")
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
		tx.set_value(wall, "destroy_quota_cost", 1)
		tx.set_value(wall, "name", "通道墙")
		var solid := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(0, 1): true, Vector2i(1, 1): true, Vector2i(2, 1): true})
		tx.set_value(solid, "can_be_destroyed", false)
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(1, 0))
		tx.set_value(camera, "name", "门前摄像头")
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "can_be_destroyed", true)
		tx.set_value(camera, "destroy_quota_cost", 1)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {}}, {"ticks": 1, "cells": {Vector2i.ZERO: true}}]))
	rules.append(F.rule("terrain", "kind:wall_preset", "destroy", 0.3))
	settings = _settings(doc, {"goal": Vector2i(2, 0), "time_limit": 8}, rules)
	var result := await _drive(solver.create_task(doc, settings, rules, null, true))
	check(result.ok and result.path.destructions == 2 and result.path.events.map(func(event: Dictionary) -> Array: return [event.kind, event.time]) == [["camera_enter", 60], ["destroy", 120]], "Native camera enter before destruction is retained and destroyed cameras stop producing events")
	check(result.path.actions.filter(func(action: Dictionary) -> bool: return action.name == "destroy").map(func(action: Dictionary) -> String: return action.source) == ["camera", "terrain"], "Camera precedes the blocking wall in the kernel destruction order")
	_compare(doc, settings, result.path, rules)

	bad = result.path.actions.duplicate(true)
	bad[0].source = "terrain"
	run = await _review(doc, settings, rules, bad)
	_readable_failure(run, "mismatch", 1, 60, ["入侵者", "通道墙", "门前摄像头"], "Expected target \"通道墙\"; actual target \"门前摄像头\"")

func _reaction_history() -> void:
	var doc := F.document(4, 2, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "collision_layer", 1)
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
		tx.set_value(wall, "collision_layer", 3)
		tx.set_value(wall, "destroy_quota_cost", 1)
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "collision_layer", 2)
		tx.set_value(guard, "position", Vector2i(2, 0))
		tx.set_value(guard, "facing", "left")
		tx.set_value(guard, "vision_range", 3)
		tx.set_value(guard, "awareness_range", 0)
		tx.set_value(guard, "route", [{"cell": Vector2i(2, 0), "wait": 10}])
		BehaviorFixture.assign(tx, guard))
	var rules := D.rules().slice(0, 2)
	var settings := _settings(doc, {"goal": Vector2i(3, 0), "waypoints": [Vector2i(2, 0), Vector2i.ZERO, Vector2i(2, 0)], "time_limit": 12}, rules)
	var result := await _drive(solver.create_task(doc, settings, rules, null, true))
	check(result.ok and result.path.destructions == 1 and result.path.actions.filter(func(action: Dictionary) -> bool: return action.name == "destroy").size() == 1, "B1 route revisits its own breach without repeating destruction")
	check(result.path.events.any(func(event: Dictionary) -> bool: return event.kind == "vision_enter" and event.time == 60), "Guard observes through the new breach at the completed native time")
	_compare(doc, settings, result.path, rules)
	var task := solver.create_task(doc, {"goal": Vector2i(3, 0), "time_limit": 12, "strength": "high"}, rules)
	result = await _drive(task)
	check(result.ok and result.corrections.values().all(func(count: int) -> bool: return count <= AnalysisTask.HIGH_ROUNDS), "Reactive high analysis is bounded and native verified")
	for path: Dictionary in result.paths: _compare(doc, _settings(doc, {"goal": Vector2i(3, 0), "time_limit": 12}, rules), path, rules)
	# Histories compare sets exactly, regardless of insertion order, even on forced hash collisions.
	var history := AnalysisBreachHistory.new()
	var a := history.push(history.push(-1, 1), 2)
	var b := history.push(history.push(-1, 2), 1)
	check(history.same(a, b) and history.contains(a, 1), "Persistent breach histories compare exact membership")
	var c := history.push(history.push(-1, 3), 4)
	history.fingerprints[c] = history.fingerprints[a]
	check(not history.same(a, c), "A fingerprint collision never merges different breach records")

func _accurate(trial: int, rng: RandomNumberGenerator) -> Dictionary:
	var doc := F.document(3, 2, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1)
		var actions: Array = []
		for name in AnalysisGraph.NAMES: actions.append({"name": name, "quota": 1 if name in ["right", "down"] else rng.randi_range(1, 2)})
		actions.append({"name": "wait", "quota": 1})
		tx.set_value("character", "actions", actions)
		if trial % 4 == 0:
			var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
			tx.set_value(wall, "collision_layer", 3)
			tx.set_value(wall, "can_be_destroyed", false)
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "position", Vector2i(2, 0))
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "collision_layer", 2)
		tx.set_value(guard, "quota", trial % 5 + 1)
		tx.set_value(guard, "awareness_range", trial % 2)
		tx.set_value(guard, "vision_range", 2)
		tx.set_value(guard, "vision_angle", 90)
		tx.set_value(guard, "route", [{"cell": Vector2i(2, 0), "wait": trial % 2}, {"cell": Vector2i(1, 1), "wait": 0}])
		tx.set_value(guard, "route_mode", "loop")
		BehaviorFixture.assign(tx, guard)
		tx.set_value("behaviorTree", "root", {"type": "patrol"})
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(0, 1))
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "detection_action", [{"ticks": 1 + trial % 3, "cells": {Vector2i.ZERO: true, Vector2i(1, 0): true}}, {"ticks": 1 + trial % 2, "cells": {Vector2i(1, 1): true, Vector2i(2, 1): true}}]))
	var options := {"goal": Vector2i(2, 1), "time_limit": 4 + trial % 2, "response_time": trial % 4, "risk_cost": [10.0, 4.0, 3.0][trial % 3]}
	return {"doc": doc, "options": options, "rules": [F.rule("character", "all", "vision_enter", [0.2, 0.4, 1.0][trial % 3]), F.rule("camera", "all", "camera_enter", 0.4)]}

func _exhaustive() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026112507
	for trial in 100:
		var data := _accurate(trial, rng)
		var settings := _settings(data.doc, data.options, data.rules)
		var expected := O.new().exhaustive(data.doc, settings, data.rules)
		check(expected.goals > 0, "Oracle exhausts legal wait/move sequences with reachable goals")
		var previous := {}
		for level in ["low", "medium", "high"]:
			if level == "medium": previous.clear() # P2 preserves old medium; new low has an independent candidate pool.
			var options: Dictionary = data.options.duplicate()
			options.strength = level
			var result := await _drive(solver.create_task(data.doc, options, data.rules))
			check(result.ok, "Accurate forecast returns a verified route")
			_selection(result, settings)
			for mode in AnalysisTask.MODES:
				var path := F.labelled(result, mode)
				check(not path.is_empty(), "Every mode has a result in an accurate forecast")
				var metrics: Dictionary = O.replay(data.doc, settings, path, data.rules).metrics
				var key := O.key(mode, metrics, path.time, settings)
				if previous.has(mode): check(not (key[0] > previous[mode][0] or (key[0] == previous[mode][0] and key[1] > previous[mode][1])), "Higher intensity includes every lower-level candidate")
				if level != "low": check(absf(key[0] - expected.best[mode].key[0]) < 1e-7 and key[1] == expected.best[mode].key[1], "Exact forecast agrees with exhaustive optimum: %d %s %s got %s expected %s" % [trial, level, mode, key, expected.best[mode].key])
				previous[mode] = key
			for path: Dictionary in result.paths: _compare(data.doc, settings, path, data.rules)
		await frames(1)

func _random() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026112508
	var inherited_after_repair := false
	for trial in 100:
		var data := D.small(rng, trial)
		var original := SceneExport.text(data.doc)
		var rules := D.rules()
		var previous := {}
		var known_reviews := {}
		for level in ["low", "medium", "high"]:
			if level == "medium":
				previous.clear()
				known_reviews.clear() # Only medium -> high retains the same legacy proposal/review sequence.
			var task := solver.create_task(data.doc, {"intruder": data.intruder, "goal": data.goal, "strength": level, "time_limit": 10 + trial % 4}, rules)
			var result := await _drive(task)
			var settings := _settings(data.doc, {"intruder": data.intruder, "goal": data.goal, "time_limit": 10 + trial % 4}, rules)
			if result.ok:
				_selection(result, settings)
				for path: Dictionary in result.paths:
					var key := str(path.actions)
					var info: Dictionary = path.verification[path.labels[0]]
					if known_reviews.has(key):
						check(info == known_reviews[key], "Inherited paths keep their selected review metadata across later levels and repairs")
						inherited_after_repair = inherited_after_repair or result.corrections[info.source_mode] > info.corrections
					else: known_reviews[key] = info.duplicate(true)
				for path: Dictionary in result.paths: _compare(data.doc, settings, path, rules)
				for mode in AnalysisTask.MODES:
					var path := F.labelled(result, mode)
					if path.is_empty(): continue
					var replay := O.replay(data.doc, settings, path, rules)
					var value := O.key(mode, replay.metrics, path.time, settings)
					if previous.has(mode): check(not (value[0] > previous[mode][0] or (value[0] == previous[mode][0] and value[1] > previous[mode][1])), "Reactive results are monotone across intensities")
					previous[mode] = value
			for failure: Dictionary in result.failures:
				var failed := O.replay(data.doc, settings, {"actions": failure.actions}, rules)
				check(not failed.ok and failed.failure.step == failure.step and failed.failure.code == failure.code and failed.time == failure.time, "Independent failed replay matches step/code/tick")
				check(failure.step >= 1 and not failure.reason.is_empty() and failure.time <= settings.time_limit * 60, "Failed native candidates identify step/reason/time")
		check(SceneExport.text(data.doc) == original, "Random reactive analysis is nonmutating")
		await frames(1)
	check(inherited_after_repair, "Review provenance regression covers an inherited winner after its source category ran more repairs")

func _determinism_cancel() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var data := D.small(rng, 1, false)
	var options := {"goal": data.goal, "time_limit": 16, "strength": "medium"}
	var rules := D.rules()
	var task := solver.create_task(data.doc, options, rules)
	var result := await _drive(task)
	check(result == solver.analyse(data.doc, options, rules), "One-shot and stepped task results are identical")
	for when in ["pending", "preplay", "forecast", "medium:search", "review"]:
		var cancel_task := solver.create_task(data.doc, options, rules)
		if when != "pending":
			var count := 0
			while not cancel_task.done and not cancel_task.phase.begins_with(when) and count < 10000:
				cancel_task.step(100)
				count += 1
		cancel_task.cancel()
		check(cancel_task.done and (cancel_task.result.is_empty() if cancel_task.cancelled else true), "Cancellation produces no partial result at " + when)
	var wait_doc := F.document(3, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 2}])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(2, 0))
		tx.set_value(camera, "collision_layer", 4))
	result = await _drive(solver.create_task(wait_doc, {"goal": Vector2i(2, 0)}, [F.rule("camera", "all", "camera_enter", 0.5)]))
	var invalid := SceneTransaction.new(wait_doc, "Missing wait")
	invalid.set_value("character", "actions", [{"name": "right", "quota": 1}])
	check(not invalid.validate().is_empty(), "The existing model boundary requires wait; analysis does not relax that contract")
	check(result.ok and result.time_limit == 4 and result.paths.all(func(path: Dictionary) -> bool: return path.actions.all(func(action: Dictionary) -> bool: return action.name != "wait")), "Automatic horizon is twice static fastest; direct shortest candidates need no waiting")

func _settled_vision() -> void:
	# At t=1 the intruder briefly occupies the guard's old cell; only the completed world counts.
	var doc := F.document(4, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1)
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "position", Vector2i(1, 0))
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "facing", "right")
		tx.set_value(guard, "vision_range", 1)
		tx.set_value(guard, "awareness_range", 0)
		BehaviorFixture.assign(tx, guard)
		tx.set_value("behaviorTree", "root", {"type": "act", "action": "right"}))
	var rules := [F.rule("character", "all", "vision_enter", 0.4)]
	var settings := _settings(doc, {"goal": Vector2i(2, 0), "time_limit": 4}, rules)
	var actions := [{"name": "right", "time": 60, "from": Vector2i.ZERO, "to": Vector2i(1, 0)}, {"name": "right", "time": 120, "from": Vector2i(1, 0), "to": Vector2i(2, 0)}]
	var run := await _review(doc, settings, rules, actions)
	check(run.result.ok and run.result.path.events.is_empty(), "Transient same-time visibility is absent in the completed native world")
	_compare(doc, settings, run.result.path, rules)
	# A guard completes actions at thirds of a tick while the intruder is still waiting.
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.set_value("character_2", "position", Vector2i(3, 0))
		tx.set_value("character_2", "facing", "left")
		tx.set_value("character_2", "quota", 3)
		tx.set_value("character_2", "vision_range", 2)
		tx.set_value("behaviorTree", "root", {"type": "act", "action": "left"}))
	settings.goal = Vector2i(1, 0)
	actions = [{"name": "wait", "time": 60, "from": Vector2i.ZERO, "to": Vector2i.ZERO}, {"name": "right", "time": 120, "from": Vector2i.ZERO, "to": Vector2i(1, 0)}]
	run = await _review(doc, settings, rules, actions)
	check(run.result.ok and run.result.path.events.map(func(event: Dictionary) -> int: return event.time) == [20], "Vision enters at a noninteger guard decision time, not the intruder's next decision")
	_compare(doc, settings, run.result.path, rules)
	# Awareness reaches behind the facing cone; eliminated providers cease observing.
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.set_value("character_2", "position", Vector2i(1, 0))
		tx.set_value("character_2", "controller", "directInput")
		tx.set_value("character_2", "facing", "right")
		tx.set_value("character_2", "awareness_range", 1))
	var kernel := Simulation.new(SceneExport.encode(doc))
	var timeline := AnalysisTimeline.new()
	var budget := Budget.new()
	var events := AnalysisKernelEvents.new(doc, "character", rules, solver.registry, AnalysisDynamicRules.new(doc, "character", rules, solver.registry))
	events.observe(kernel, await timeline.capture(kernel, "character", budget.checkpoint))
	check(events.events.size() == 1 and events.events[0].time == 0, "Awareness outside the facing cone produces an initial vision enter")
	kernel.eliminate("character_2", "character", "capture", "test provider elimination")
	check(kernel.submit("character", "right"), "Elimination test can submit its movement")
	kernel.advance_to(60)
	events.observe(kernel, await timeline.capture(kernel, "character", budget.checkpoint))
	check(events.events.size() == 1 and kernel.vision_cells("character_2").is_empty(), "Eliminated characters never emit later vision enters")

func _preplay_guards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var data := D.small(rng, 1, false)
	var settings := _settings(data.doc, {"goal": data.goal, "time_limit": 6}, D.rules())
	var timeline := await _forecast(data.doc, settings)
	# The independently run original scene contains the stationary intruder; patrol-only guards ignore it.
	var kernel := Simulation.new(SceneExport.encode(data.doc), PackedStringArray())
	for frame: Dictionary in timeline.frames:
		kernel.advance_to(frame.time)
		for id: String in frame.characters:
			check(frame.characters[id].position == kernel.properties(id).position and frame.characters[id].facing == kernel.properties(id).facing and frame.characters[id].vision == kernel.vision_cells(id), "Preplay guard pose and vision match an independent native run at every recorded time")
		for id: String in frame.cameras: check(frame.cameras[id].cells == kernel.display_cells(id) and frame.cameras[id].frame == kernel.camera_frame(id), "Preplay camera state matches the independent native timeline")

func _repair_scale() -> void:
	var doc := F.document(3, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1)
		tx.set_value("character", "facing", "right")
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
		tx.set_value(wall, "collision_layer", 3)
		tx.set_value(wall, "destroy_quota_cost", 1)
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "position", Vector2i(2, 0))
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "facing", "left")
		tx.set_value(guard, "vision_range", 3)
		tx.set_value(guard, "awareness_range", 0)
		tx.set_value(guard, "route", [{"cell": Vector2i(2, 0), "wait": 10}])
		BehaviorFixture.assign(tx, guard)
		tx.set_value("map", "interaction_rule", "capture")
		tx.set_value("map", "capture_catcher", "blue"))
	for strength in ["medium", "high"]:
		var result := await _drive(solver.create_task(doc, {"goal": Vector2i(2, 0), "time_limit": 6, "strength": strength}, D.rules().slice(0, 2)))
		check(not result.ok and not result.failures.is_empty() and result.diagnostics[0].message.contains("Increase"), "All captured candidates produce failure guidance, never metrics")
		check(result.repair_log.any(func(row: Dictionary) -> bool: return row.method == "observed") and result.repair_log.all(func(row: Dictionary) -> bool: return row.retained == 1), "Corrections replan only one retained history from the native decision checkpoint")
		check(result.corrections.values().all(func(value: int) -> bool: return value <= (2 if strength == "medium" else AnalysisTask.HIGH_ROUNDS)), "Repair rounds obey their level budget")
		if strength == "high": check(result.repair_log.any(func(row: Dictionary) -> bool: return row.method == "penalized_original"), "High corrections also use the original forecast with a location penalty")
	# Large static state count but only one reachable action chain: exercise both scale limits cheaply.
	doc = F.document(100, 100, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(99, 99)))
	var rule := [F.rule("camera", "all", "camera_enter", 0.4)]
	var task := solver.create_task(doc, {"goal": Vector2i(1, 0), "time_limit": 1000, "strength": "high"}, rule)
	var result := await _drive(task)
	check(result.ok and not result.search_skipped and task.search_count >= 2 and result.max_time_limit == 749 and result.corridor.level == "high" and not result.warnings.is_empty(), "N11 high inherits the bounded medium wide corridor above 30 million and never falls back to wait insertion")
	task = solver.create_task(doc, {"goal": Vector2i(1, 0), "time_limit": 600, "strength": "high"}, rule)
	result = await _drive(task)
	check(result.ok and not result.search_skipped and result.retained == 3 and not result.warnings.is_empty(), "High width is reduced by the 80-million label scale")

func _many_sources() -> void:
	var doc := F.document(8, 8, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1)
		for index in 64:
			var id := SimulationFixture.node(tx, &"camera")
			tx.set_value(id, "position", Vector2i(index % 8, index / 8))
			tx.set_value(id, "detection_action", [{"ticks": 1, "cells": {Vector2i(1, 0): true}}]))
	var rules := [F.rule("camera", "all", "camera_enter", 0.4)]
	var result := await _drive(solver.create_task(doc, {"goal": Vector2i(1, 0), "time_limit": 2}, rules))
	check(result.ok and F.labelled(result, "fastest").events.size() == 64, "Dynamic source sets above 63 use exact signatures without dropping detectors")
	_compare(doc, _settings(doc, {"goal": Vector2i(1, 0), "time_limit": 2}, rules), F.labelled(result, "fastest"), rules)

func _run() -> void:
	await _registry()
	await _camera_permissions()
	await _copies_cache()
	await _events_failures()
	await _reaction_history()
	await _determinism_cancel()
	await _repair_scale()
	await _settled_vision()
	await _preplay_guards()
	await _many_sources()
	await _exhaustive()
	await _random()
	finish("Dynamic analysis")
