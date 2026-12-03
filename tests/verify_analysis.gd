extends VerifySuite

const F := preload("res://tests/helpers/analysis_fixture.gd")
var solver := SceneAnalysis.new()

func _init() -> void: call_deferred("_run")

func _edit(doc: SceneDocument, build: Callable) -> void:
	var tx := SceneTransaction.new(doc, "Analysis test edit")
	build.call(tx)
	check(tx.validate().is_empty(), "Analysis fixture edit is valid: " + str(tx.validate().map(func(issue: Diagnostic) -> String: return issue.field + ": " + issue.message)))
	var edit := tx.commit()
	if edit != null: edit.apply(doc)

func _reject(doc: SceneDocument, options: Dictionary, rules: Variant, field: String) -> void:
	var result := solver.analyse(doc, options, rules)
	check(not result.ok and not result.has("paths"), "Invalid analysis produces diagnostics without searching: " + field)
	check(result.diagnostics.any(func(issue: Diagnostic) -> bool: return issue.field == field), "Diagnostic locates " + field)

func _boundary() -> void:
	var doc := F.document(4, 4)
	for entry in [["intruder", "missing"], ["intruder", "image"], ["intruder", false], ["start", Vector2i(-1, 0)],
		["goal", Vector2i(4, 0)], ["goal", [2, 2]], ["risk_cost", 0], ["risk_cost", -0.5], ["risk_cost", INF], ["risk_cost", NAN], ["risk_cost", "1"],
		["risk_cost", 100000.01], ["risk_cost", true], ["response_time", -1], ["response_time", 1000001],
		["response_time", 0.5], ["waypoints", "bad"], ["unexpected", 1]]:
		var options := {"goal": Vector2i(3, 3), entry[0]: entry[1]}
		_reject(doc, options, [], entry[0])
	_reject(doc, {}, [], "goal")
	_reject(doc, {"goal": Vector2i.ZERO}, [], "goal")
	_reject(doc, {"goal": Vector2i(3, 3), "waypoints": [null]}, [], "waypoints[0]")
	_reject(doc, {"goal": Vector2i(3, 3)}, {}, "rules")
	for row in [null, {}, {"type": "missing", "node_type": "terrain", "target": "all", "pd": 0.5},
		F.rule("character", "all", "pass", 0.5), F.rule("terrain", "node:missing", "pass", 0.5),
		F.rule("area", "kind:wall_preset", "enter", 0.5), F.rule("terrain", "kind:ground_preset", "pass", -0.1), F.rule("terrain", "kind:ground_preset", "pass", 1.1)]:
		var result := solver.analyse(doc, {"goal": Vector2i(3, 3)}, [row])
		check(not result.ok and result.diagnostics[0].field.begins_with("rules[0]"), "Invalid rule is localized: " + str(row))
	var rule := F.rule("terrain", "kind:ground_preset", "pass", 0.5)
	for value in [null, true, NAN, INF, "0.5"]:
		var row := rule.duplicate()
		row.pd = value
		_reject(doc, {"goal": Vector2i(3, 3)}, [row], "rules[0].pd")
	_reject(doc, {"goal": Vector2i(3, 3)}, [rule, rule], "rules[1]")
	_edit(doc, func(tx: SceneTransaction) -> void:
		var id := SimulationFixture.node(tx, &"character")
		tx.set_value(id, "action_priority", 2)
		tx.set_value(id, "position", Vector2i.ONE))
	_reject(doc, {"goal": Vector2i(3, 3)}, [], "intruder")
	check(solver.analyse(doc, {"goal": Vector2i(3, 3), "intruder": "character"}).ok, "Explicit intruder resolves ambiguous red actors")

func _objective_coefficients() -> void:
	var same := true
	for cost in [5e-324, 1e-300, 1e-281, 1e-280, 0.001, 0.5, 10.0, 100000.0]:
		for risk in [0, 1, 500000000, 123456789012345]:
			for time in [0, 1, 60, 5999999]:
				var ticks: float = 1.0 / cost
				var expected := [cost * risk / AnalysisGraph.RISK_SCALE + time / 60.0, time] if ticks > 1e280 else [1.0 * risk / AnalysisGraph.RISK_SCALE + ticks * time / 60.0, time]
				same = same and var_to_bytes(AnalysisObjective.key("selected", risk, time, {"risk_cost": cost})) == var_to_bytes(expected)
	check(same, "Shared coefficients preserve both original objective branches bit-for-bit")

func _risk_cost() -> void:
	var settings: Dictionary = AnalysisRequest.parse(F.document(3, 1), {"goal": Vector2i(2, 0)}, [], solver.registry).value
	check(settings.risk_cost == 10.0 and var_to_bytes(1.0 / settings.risk_cost) == var_to_bytes(0.1), "Default reciprocal is bit-identical to the former tick coefficient")
	for cost in [0.001, 0.5, 10.0, 100000.0]:
		settings.risk_cost = cost
		var key := AnalysisObjective.key("selected", 500000000, 180, settings)
		check(is_equal_approx(key[0] * cost, 3.0 + cost * 0.5) and key[1] == 180, "Compromise is normalized tick + risk_cost × risk with time as tie-breaker")
	settings.risk_cost = 2.0
	var earlier := AnalysisObjective.key("selected", 500000000, 60, settings)
	var later := AnalysisObjective.key("selected", 0, 120, settings)
	check(earlier[0] == later[0] and AnalysisObjective.before(earlier, later), "Equal compromise cost prefers fewer ticks")
	var doc := F.document(5, 3, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "position", Vector2i(0, 2))
		SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 1): true, Vector2i(2, 1): true, Vector2i(3, 1): true})
		var area := SimulationFixture.node(tx, &"area")
		tx.set_value(area, "cells", {Vector2i(2, 2): true}))
	var rules := [F.rule("area", "all", "enter", 0.8)]
	for cost in [1e-280, 1e-300]:
		var tiny := solver.analyse(doc, {"goal": Vector2i(4, 2), "risk_cost": cost}, rules)
		var path := F.labelled(tiny, "selected")
		check(tiny.ok and path.time == 240 and path.cells.back() == Vector2i(4, 2) and is_finite(AnalysisObjective.measured("selected", path, {"risk_cost": cost})[0]), "Very small positive risk costs remain searchable without overflowing")
	var small := solver.analyse(doc, {"goal": Vector2i(4, 2), "risk_cost": 0.001}, rules)
	var large := solver.analyse(doc, {"goal": Vector2i(4, 2), "risk_cost": 100000.0}, rules)
	check(F.labelled(small, "selected").actions == F.labelled(small, "fastest").actions and F.labelled(large, "selected").actions == F.labelled(large, "stealthiest").actions and F.labelled(small, "selected").actions != F.labelled(large, "selected").actions, "Same map trades a short risky route for a longer quiet one as risk cost grows")
	for mode in ["fastest", "stealthiest", "weakest"]:
		check(F.labelled(small, mode) == F.labelled(large, mode) or F.labelled(small, mode).actions == F.labelled(large, mode).actions, "Other objectives retain their actions: " + mode)

func _registry() -> void:
	for entry in [["terrain", ["pass", "destroy"]], ["area", ["pass", "enter"]], ["detection", ["pass", "enter"]],
		["object", ["destroy"]], ["character", []], ["camera", []]]:
		var ids := solver.registry.entries(entry[0]).map(func(type: AnalysisRuleType) -> String: return type.id)
		check(ids == entry[1], "Registered static rule choices: " + entry[0])
	var doc := F.document(3, 2, func(tx: SceneTransaction) -> void:
		var area := SimulationFixture.node(tx, &"area")
		tx.set_value(area, "cells", {Vector2i(1, 0): true, Vector2i(2, 0): true}))
	var modules: Array = AnalysisRules.MODULES.duplicate()
	modules.append(preload("res://tests/helpers/analysis_extra_rule.gd"))
	var extended := SceneAnalysis.new(AnalysisRules.new(modules))
	var result := extended.custom_route(doc, {"goal": Vector2i(2, 0)}, [F.rule("area", "all", "test_enter", 0.3)])
	check(result.ok and result.path.events.size() == 1 and is_equal_approx(result.path.pd, 0.3), "Test-only static hook works without changes to graph/search/path code")

func _rules_and_metrics() -> void:
	var doc := F.document(5, 2, func(tx: SceneTransaction) -> void:
		SimulationFixture.terrain(tx, "ground_preset", {Vector2i.ZERO: true, Vector2i(1, 0): true, Vector2i(2, 0): true})
		for type in [&"area", &"detection", &"detection"]:
			var id := SimulationFixture.node(tx, type)
			tx.set_value(id, "cells", {Vector2i.ZERO: true, Vector2i(1, 0): true})
		tx.set_value("detection", "faction", "blue")
		tx.set_value("detection_2", "faction", "red"))
	var rules := [F.rule("terrain", "kind:ground_preset", "pass", 0.8), F.rule("terrain", "node:terrain", "pass", 0.1),
		F.rule("area", "all", "enter", 0.2), F.rule("area", "all", "pass", 0.3),
		F.rule("detection", "all", "enter", 0.4), F.rule("detection", "all", "pass", 0.5)]
	var options := {"goal": Vector2i(4, 0), "waypoints": [Vector2i(2, 0), Vector2i.ZERO], "response_time": 1}
	var result := solver.custom_route(doc, options, rules)
	check(result.ok, "Custom route with reentry is accepted")
	var path: Dictionary = result.path
	var counts := [0, 0, 0, 0, 0, 0]
	for event: Dictionary in path.events: counts[event.rule] += 1
	check(counts == [0, 7, 2, 5, 2, 5], "Node override, start, reentry, per-cell and overlapping rules all count separately: " + str(counts))
	check(result.ignored_rules == [{"rule": 4, "source": "detection_2", "reason": "same_faction"}, {"rule": 5, "source": "detection_2", "reason": "same_faction"}], "Friendly detection rules are reported as ignored")
	check(F.kernel_replay(doc, "character", path, rules).ok, "Every static entry event agrees with kernel positions/times")
	var run := {"time": 180, "events": [{"pd": 0.2, "time": 0}, {"pd": 0.5, "time": 120}, {"pd": 1.0, "time": 180}],
		"actions": [], "cells": [], "steps": 0, "destructions": 0}
	var measured := AnalysisPath.measure(run, 1)
	check(measured.pd == 1.0 and is_equal_approx(measured.pi, 0.2) and measured.cdp == 0, "PD=1 is exact; event at response-time equality is not timely")
	check(not measured.events[1].timely and measured.events[1].remaining_ticks == 1.0, "Event details preserve strict response inequality")
	measured = AnalysisPath.measure(run, 3)
	check(measured.pi == 0 and measured.cdp == null, "No timely event produces PI zero and no CDP")
	var empty := solver.analyse(F.document(3, 1), {"goal": Vector2i(2, 0), "risk_cost": 0.001})
	check(empty.ok and F.labelled(empty, "selected").actions == F.labelled(empty, "fastest").actions, "Risk-free compromise agrees with fastest path")

func _breach_and_geometry() -> void:
	var doc := F.document(3, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "quota", 5)
		tx.set_value("character", "facing", "left")
		tx.set_value("character", "actions", [{"name": "right", "quota": 3}, {"name": "left", "quota": 2}, {"name": "destroy"}, {"name": "wait", "quota": 1}])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(1, 0))
		tx.set_value(camera, "destroy_quota_cost", 2)
		tx.set_value(camera, "can_be_destroyed", true)
		var object := SimulationFixture.node(tx, &"object")
		tx.set_value(object, "position", Vector2i(1, 0))
		tx.set_value(object, "destroy_quota_cost", 3)
		tx.set_value(object, "can_be_destroyed", true)
		SimulationFixture.terrain(tx, "ground_preset", {Vector2i(1, 0): true})
		tx.set_value("terrain", "can_be_destroyed", true)
		tx.set_value("terrain", "destroy_quota_cost", 1)
		SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
		tx.set_value("terrain_2", "destroy_quota_cost", 4))
	var rules := [F.rule("terrain", "kind:wall_preset", "destroy", 0.0), F.rule("terrain", "kind:ground_preset", "destroy", 0.0), F.rule("object", "all", "destroy", 0.4), F.rule("terrain", "kind:ground_preset", "pass", 0.9)]
	var result := solver.analyse(doc, {"goal": Vector2i(2, 0)}, rules)
	check(result.ok, "Destroyable blocked cell with zero PD is reachable")
	var path := F.labelled(result, "fastest")
	check(path.actions.map(func(a: Dictionary) -> String: return a.name) == ["right", "destroy", "destroy", "destroy", "destroy", "right", "right"], "Turn, camera, object, ground, wall then enter follow kernel order")
	check(path.destructions == 4 and path.time == 228 and path.events.size() == 3, "Exact quota time and destroyed-terrain passage suppression")
	check(F.kernel_replay(doc, "character", path, rules).ok, "Destruction sources and exact action/PD times match real kernel")
	var custom := solver.custom_route(doc, {"goal": Vector2i(2, 0), "waypoints": [Vector2i(2, 0), Vector2i.ZERO]}, rules)
	check(custom.ok and custom.path.destructions == 4 and custom.path.steps == 6, "Custom route revisits opened cells without destroying twice")
	check(F.kernel_replay(doc, "character", custom.path, rules).ok, "Custom route persistent destruction matches kernel")
	_reject(doc, {"goal": Vector2i(1, 0)}, rules, "goal")
	_reject(doc, {"goal": Vector2i(2, 0), "start": Vector2i(1, 0)}, rules, "start")
	_reject(doc, {"goal": Vector2i(2, 0), "waypoints": [Vector2i(1, 0)]}, rules, "waypoints[0]")
	var unruled := solver.analyse(doc, {"goal": Vector2i(2, 0)}, [])
	check(unruled.ok, "Scene destruction permission does not require a PD rule")
	var free_breach := F.labelled(unruled, "fastest")
	check(free_breach.destructions == 4 and free_breach.events.is_empty() and free_breach.pd == 0.0 and free_breach.time == 228, "Unruled destruction retains target order and exact quota time with zero PD")
	check(F.kernel_replay(doc, "character", free_breach, []).ok, "Unruled destruction replays with exact kernel timing")
	for change in ["action", "indestructible", "camera", "solid_camera"]:
		var altered := doc.overlay({}, PackedStringArray())
		_edit(altered, func(tx: SceneTransaction) -> void:
			if change == "action": tx.set_value("character", "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
			elif change == "indestructible": tx.set_value("terrain_2", "can_be_destroyed", false)
			else:
				tx.set_value("terrain_2", "independent_occupy", false)
				tx.set_value("camera", "collision_layer", 2)
				if change == "solid_camera": tx.set_value("camera", "can_be_destroyed", false))
		if change == "camera":
			var opened := solver.analyse(altered, {"goal": Vector2i(2, 0)}, rules)
			check(opened.ok and F.labelled(opened, "fastest").destructions == 1, "A destructible blocking camera opens without a destruction rule")
			check(F.kernel_replay(altered, "character", F.labelled(opened, "fastest"), rules).ok, "Blocking-camera destruction agrees with the kernel")
		else: _reject(altered, {"goal": Vector2i(2, 0)}, rules, "goal")
	for kind in ["wall_preset", "entrance_preset", "ground_preset", "floor_preset", ""]:
		var simple := F.document(3, 1, func(tx: SceneTransaction) -> void:
			tx.set_value("character", "actions", SimulationFixture.ACTIONS.filter(func(action: Dictionary) -> bool: return action.name != "destroy"))
			if kind == "":
				var terrain := SimulationFixture.node(tx, &"terrain")
				tx.set_value(terrain, "cells", {Vector2i(1, 0): true})
			else: SimulationFixture.terrain(tx, kind, {Vector2i(1, 0): true}))
		check(solver.analyse(simple, {"goal": Vector2i(2, 0)}).ok == (kind not in ["wall_preset", "entrance_preset"]), "Loaded terrain occupancy: " + kind)
	var open_door := F.document(3, 1, func(tx: SceneTransaction) -> void:
		SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(1, 0): true})
		tx.set_value("terrain", "independent_occupy", false)
		var character := SimulationFixture.node(tx, &"character")
		tx.set_value(character, "position", Vector2i(1, 0))
		tx.set_value(character, "action_priority", 2))
	check(solver.analyse(open_door, {"intruder": "character", "goal": Vector2i(2, 0)}).ok, "Opened door and another actor do not block analysis")
	var jumps := F.document(4, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "actions", [{"name": "jump"}, {"name": "wait", "quota": 1}])
		for end in [Vector2i(3, 0), Vector2i(1, 0)]:
			var jump := SimulationFixture.node(tx, &"jump")
			tx.set_value(jump, "start", Vector2i.ZERO)
			tx.set_value(jump, "end", end)
			tx.set_value(jump, "quota_cost", 3))
	var jumped := solver.analyse(jumps, {"goal": Vector2i(3, 0)})
	check(jumped.ok and jumped.paths[0].time == 180 and jumped.paths[0].steps == 1, "First jump at S works without movement actions")
	check(F.kernel_replay(jumps, "character", jumped.paths[0], []).ok, "Jump timing and destination match kernel")
	_edit(jumps, func(tx: SceneTransaction) -> void: SimulationFixture.terrain(tx, "wall_preset", {Vector2i(3, 0): true}))
	_reject(jumps, {"goal": Vector2i(1, 0)}, [], "goal")
	var disconnected := F.document(4, 2, func(tx: SceneTransaction) -> void:
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(2, 0): true, Vector2i(2, 1): true})
		tx.set_value(wall, "can_be_destroyed", false))
	var failed := solver.custom_route(disconnected, {"goal": Vector2i(3, 0), "waypoints": [Vector2i(1, 0)]})
	check(not failed.ok and failed.diagnostics[0].field == "segments[1]", "Unreachable custom route locates its second segment")

func _unruled_quota() -> void:
	for quota in range(1, 6):
		var doc := F.document(3, 1, func(tx: SceneTransaction) -> void:
			tx.set_value("character", "quota", quota)
			tx.set_value("character", "facing", "right")
			SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true}))
		for pd in [0.0, 0.3]:
			var rules: Array = [] if pd == 0.0 else [F.rule("terrain", "kind:wall_preset", "destroy", pd)]
			var result := solver.analyse(doc, {"goal": Vector2i(2, 0)}, rules)
			check(result.ok, "Default destroyable wall is reachable at quota " + str(quota))
			var path := F.labelled(result, "fastest")
			check(path.actions[0].name == "destroy" and path.actions[0].time == 300 / quota and path.time == 420 / quota, "QuotaCost / Quota controls destruction and movement completion to 1/60 tick")
			check(absf(path.pd - pd) < 1e-12 and path.events.size() == rules.size(), "Destruction rule only changes risk, including zero risk without a rule")
			check(F.kernel_replay(doc, "character", path, rules).ok, "Every quota and ruled/unruled breach matches the real kernel")
		var custom := solver.custom_route(doc, {"goal": Vector2i(2, 0), "waypoints": [Vector2i(2, 0), Vector2i.ZERO]}, [])
		check(custom.ok and custom.path.destructions == 1 and custom.path.time == 660 / quota and custom.path.pd == 0.0, "Unruled custom route preserves an opened cell on revisits")
		check(F.kernel_replay(doc, "character", custom.path, []).ok, "Unruled custom route timing matches the kernel")

func _opened_jump() -> void:
	for extra in [false, true]:
		var doc := F.document(3, 1, func(tx: SceneTransaction) -> void:
			tx.set_value("character", "facing", "up" if extra else "right")
			tx.set_value("character", "actions", [{"name": "right", "quota": 2}, {"name": "left", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "destroy"}, {"name": "jump"}])
			if extra:
				var camera := SimulationFixture.node(tx, &"camera")
				tx.set_value(camera, "position", Vector2i(1, 0))
				tx.set_value(camera, "can_be_destroyed", true)
				tx.set_value(camera, "destroy_quota_cost", 2)
				for cost in [1, 2]:
					var object := SimulationFixture.node(tx, &"object")
					tx.set_value(object, "position", Vector2i(1, 0))
					tx.set_value(object, "can_be_destroyed", true)
					tx.set_value(object, "destroy_quota_cost", cost)
				var ground := SimulationFixture.terrain(tx, "ground_preset", {Vector2i(1, 0): true})
				tx.set_value(ground, "can_be_destroyed", true)
				tx.set_value(ground, "destroy_quota_cost", 1)
			SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
			var jump := SimulationFixture.node(tx, &"jump")
			tx.set_value(jump, "start", Vector2i.ZERO)
			tx.set_value(jump, "end", Vector2i(1, 0))
			tx.set_value(jump, "quota_cost", 1))
		var rules := [F.rule("terrain", "kind:wall_preset", "destroy", 0.2), F.rule("object", "all", "destroy", 0.3)]
		var result := solver.analyse(doc, {"goal": Vector2i(2, 0)}, rules)
		check(result.ok, "Opened jump end is reachable")
		var path := F.labelled(result, "fastest")
		var names: Array = path.actions.map(func(row: Dictionary) -> String: return row.name)
		check(names == (["right", "destroy", "destroy", "destroy", "destroy", "destroy", "jump", "right"] if extra else ["destroy", "jump", "right"]), "R1 turn, ordered destruction and direct jump: " + str(names))
		check(path.time == (960 if extra else 480), "R1 precise opening + jump time")
		check(F.kernel_replay(doc, "character", path, rules).ok, "R1 opened jump and PD events agree with kernel")
		var custom := solver.custom_route(doc, {"goal": Vector2i(2, 0), "waypoints": [Vector2i(2, 0), Vector2i.ZERO]}, rules)
		check(custom.ok and custom.path.destructions == path.destructions, "Custom route jumps in after opening, then preserves destruction")
		check(F.kernel_replay(doc, "character", custom.path, rules).ok, "Custom opened jump replays in kernel")
	var jump_only := F.document(3, 1, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "actions", [{"name": "wait", "quota": 1}, {"name": "destroy"}, {"name": "jump"}])
		SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 0): true})
		for x in 2:
			var jump := SimulationFixture.node(tx, &"jump")
			tx.set_value(jump, "start", Vector2i(x, 0))
			tx.set_value(jump, "end", Vector2i(x + 1, 0))
			tx.set_value(jump, "quota_cost", 1))
	var rules := [F.rule("terrain", "kind:wall_preset", "destroy", 0.0)]
	var result := solver.analyse(jump_only, {"goal": Vector2i(2, 0)}, rules)
	check(result.ok and F.labelled(result, "fastest").time == 420, "Opening and jumping need no movement action when already facing the wall")
	check(F.kernel_replay(jump_only, "character", F.labelled(result, "fastest"), rules).ok, "Jump-only opening matches kernel")

func _risk_ties() -> void:
	var doc := F.document(4, 4, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "position", Vector2i(0, 1))
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(1, 1): true, Vector2i(2, 1): true, Vector2i(1, 2): true, Vector2i(2, 2): true})
		tx.set_value(wall, "can_be_destroyed", false)
		for cells in [{Vector2i(0, 1): true}, {Vector2i(1, 0): true, Vector2i(2, 3): true}, {Vector2i(2, 0): true, Vector2i(1, 3): true}]:
			var area := SimulationFixture.node(tx, &"area")
			tx.set_value(area, "cells", cells))
	var rules := [F.rule("area", "node:area", "pass", 0.1), F.rule("area", "node:area_2", "pass", 0.7), F.rule("area", "node:area_3", "pass", 0.5)]
	var result := solver.analyse(doc, {"goal": Vector2i(3, 1)}, rules)
	var quiet := F.labelled(result, "stealthiest")
	check(quiet.time == 300 and is_equal_approx(quiet.pd, 0.865), "R2 equal event sets in opposite orders choose the earlier corridor")
	var slow := solver.custom_route(doc, {"goal": Vector2i(3, 1), "waypoints": [Vector2i(0, 3), Vector2i(3, 3)]}, rules)
	check(slow.path.time == 420 and is_equal_approx(slow.path.pd, quiet.pd), "Longer corridor has the same real PD")
	check(AnalysisOracle.new().path_risk(slow.path) == AnalysisOracle.new().path_risk(quiet), "Risk sums are identical regardless of event order")
	for weight in [0.001, 0.3, 10.0, 70.0, 100000.0]:
		var empty := solver.analyse(F.document(4, 4), {"goal": Vector2i(3, 3), "risk_cost": weight})
		check(F.labelled(empty, "selected").actions == F.labelled(empty, "fastest").actions, "R2 blank 4x4 risk-free compromise at risk cost " + str(weight))

func _random_oracles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261123
	var oracle := AnalysisOracle.new()
	for with_jump in [false, true]:
		var exact := 0
		var attempts := 0
		var states := 0
		while exact < 100 and attempts < 2000:
			attempts += 1
			var data := F.random_scene(rng, 3 + attempts % 2, 3, 0.3)
			if attempts % 4 == 0: data.rules = data.rules.filter(func(rule: Dictionary) -> bool: return rule.type != "destroy")
			var tx := SceneTransaction.new(data.document, "Oracle action selection")
			if not with_jump:
				tx.set_value(data.intruder, "actions", data.document.node(data.intruder).props.actions.filter(func(row: Dictionary) -> bool: return row.name != "jump"))
			elif not data.document.ids().has("jump"):
				var jump := SimulationFixture.node(tx, &"jump")
				tx.set_value(jump, "start", Vector2i.ZERO)
				tx.set_value(jump, "end", Vector2i(1, 0))
				tx.set_value(jump, "quota_cost", 1)
			check(tx.validate().is_empty(), "Independent oracle fixture is valid")
			var edit := tx.commit()
			if edit != null: edit.apply(data.document)
			var model := oracle.model(data.document, data.intruder, data.rules)
			if model.bits > 10: continue
			var goal: int = data.goal.y * model.w + data.goal.x
			var graph := oracle.explore(model, 0, model.facing, 0, goal, with_jump)
			if not graph.ok: continue
			var opening := oracle.opening(model, 0)
			var fastest := oracle.best(graph, goal, oracle.solve(graph, 0, opening))
			var response := rng.randi_range(0, 6)
			var options := {"goal": data.goal, "response_time": response}
			var result := solver.analyse(data.document, options, data.rules)
			check(result.ok == (fastest[1] < 1 << 60), "Independent real-action reachability")
			if not result.ok: continue
			var quiet := oracle.best(graph, goal, oracle.solve(graph, 1, opening))
			var mixed := oracle.best(graph, goal, oracle.solve(graph, 2, opening))
			var stealth := F.labelled(result, "stealthiest")
			check(F.labelled(result, "fastest").time == fastest[1], "Independent fastest map %d, jump=%s" % [exact, with_jump])
			check(oracle.path_risk(stealth) == int(quiet[0]) and stealth.time == quiet[1], "Equal-risk paths prefer earliest arrival map %d" % exact)
			var selected := F.labelled(result, "selected")
			check(absf(oracle.path_risk(selected) / oracle.SCALE + 0.1 * selected.ticks - mixed[0]) < 1e-8, "Independent weighted optimum map %d" % exact)
			check(absf(F.labelled(result, "weakest").pi - oracle.lowest_pi(graph, goal, response * 60, opening)) < 1e-8, "Independent lowest PI map %d" % exact)
			check(result == solver.analyse(data.document, options, data.rules), "Repeated solve is deterministic map %d" % exact)
			for label in ["fastest", "stealthiest", "selected", "weakest"]:
				check(F.kernel_replay(data.document, data.intruder, F.labelled(result, label), data.rules).ok, "Independent optimum replays in kernel: " + label)
			for risk_cost in [0.3, 10.0, 70.0]:
				var varied := solver.analyse(data.document, {"goal": data.goal, "response_time": response, "risk_cost": risk_cost}, data.rules)
				var optimum := oracle.best(graph, goal, oracle.solve(graph, 2, opening, risk_cost))
				var compromise := F.labelled(varied, "selected")
				check(absf(oracle.path_risk(compromise) / oracle.SCALE + compromise.ticks / risk_cost - optimum[0]) < 1e-8, "Independent compromise optimum at risk cost %s" % risk_cost)
				for label in ["fastest", "stealthiest", "weakest"]:
					check(F.labelled(varied, label).actions == F.labelled(result, label).actions, "Risk cost does not affect " + label)
			states += graph.cells.size()
			exact += 1
		check(exact == 100, "Independent enumeration completes 100 maps per policy")
		print("Analysis independent actions: ", exact, " maps, ", states, " states, jump=", with_jump, "; four objectives and earliest equal-risk arrival agree")
	var replayed := 0
	var covered := {}
	var quotas := {}
	var directions := {}
	var with_destroy := 0
	var with_jump := 0
	while replayed < 120:
		var data := F.random_scene(rng, 24, 16, 0.4)
		var before := SceneExport.text(data.document)
		var result := solver.analyse(data.document, {"goal": data.goal, "response_time": rng.randi_range(0, 20)}, data.rules)
		if not result.ok: continue
		var label: String = ["fastest", "stealthiest", "selected", "weakest"][replayed % 4]
		var path := F.labelled(result, label)
		var replay := F.kernel_replay(data.document, data.intruder, path, data.rules)
		check(replay.ok, "Real-kernel replay %d (%s): %s" % [replayed, label, str(replay)])
		check(SceneExport.text(data.document) == before, "Analysis preserves scene/export map %d" % replayed)
		for event: Dictionary in path.events: covered[data.rules[event.rule].node_type + ":" + data.rules[event.rule].type] = true
		var actor: Dictionary = data.document.node(data.intruder).props
		quotas[actor.quota] = true
		directions[actor.facing] = true
		if path.destructions > 0: with_destroy += 1
		if path.actions.any(func(a: Dictionary) -> bool: return a.name == "jump"): with_jump += 1
		replayed += 1
	check(covered.size() == 7 and quotas.size() == 5 and directions.size() == 4 and with_destroy > 0 and with_jump > 0, "Random replay covers every static rule, quota, facing, breach and jump: " + str(covered))
	print("Analysis kernel: ", replayed, " maps, ", with_destroy, " with destruction, ", with_jump, " with jumps; seven static rule combinations, all quotas/facings")

func _run() -> void:
	_boundary()
	_risk_cost()
	_objective_coefficients()
	_registry()
	_rules_and_metrics()
	_breach_and_geometry()
	_unruled_quota()
	_opened_jump()
	_risk_ties()
	_random_oracles()
	finish("Analysis")
