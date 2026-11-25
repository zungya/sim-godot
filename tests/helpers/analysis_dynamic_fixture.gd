## Shared in-memory fixtures; benchmark geometry and seed order match the accepted probe.
class_name AnalysisDynamicFixture extends RefCounted

static func rules() -> Array:
	return [AnalysisFixture.rule("terrain", "kind:wall_preset", "destroy", 0.3),
		AnalysisFixture.rule("character", "all", "vision_enter", 0.4), AnalysisFixture.rule("camera", "all", "camera_enter", 0.4)]

static func generate(columns: int, rows: int, room: int, guards: int, cameras: int, rng: RandomNumberGenerator, quota: int, guard_quotas: Array, reactive := true) -> Dictionary:
	var walls := {}
	var vertical: Array = []
	var horizontal: Array = []
	for x in range(room, columns - 1, room): vertical.append(x)
	for y in range(room, rows - 1, room): horizontal.append(y)
	for x in vertical:
		for y in rows: walls[Vector2i(x, y)] = true
	for y in horizontal:
		for x in columns: walls[Vector2i(x, y)] = true
	var ys: Array = [-1] + horizontal + [rows]
	var xs: Array = [-1] + vertical + [columns]
	for x in vertical:
		for i in ys.size() - 1:
			if ys[i + 1] - ys[i] > 1: walls.erase(Vector2i(x, rng.randi_range(ys[i] + 1, ys[i + 1] - 1)))
	for y in horizontal:
		for i in xs.size() - 1:
			if xs[i + 1] - xs[i] > 1: walls.erase(Vector2i(rng.randi_range(xs[i] + 1, xs[i + 1] - 1), y))
	var start := Vector2i(0, 0)
	var goal := Vector2i(columns - 1, rows - 1)
	walls.erase(start)
	walls.erase(goal)
	var free: Array[Vector2i] = []
	for y in rows:
		for x in columns:
			var cell := Vector2i(x, y)
			if not walls.has(cell) and cell != start and cell != goal and maxi(cell.x, cell.y) > 3: free.append(cell)
	for index in range(free.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held := free[index]
		free[index] = free[other]
		free[other] = held
	var doc := SceneDocument.create("Spike", SimulationFixture.ASSET, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, columns, rows)
	var tx := SceneTransaction.new(doc, "spike")
	var wall := SimulationFixture.terrain(tx, "wall_preset", walls)
	# Walls block both sides; the intruder and the guards never block each other.
	tx.set_value(wall, "collision_layer", 3)
	var intruder := SimulationFixture.node(tx, &"character")
	tx.set_value(intruder, "position", start)
	tx.set_value(intruder, "quota", quota)
	tx.set_value(intruder, "collision_layer", 1)
	tx.set_value(intruder, "actions", SimulationFixture.ACTIONS)
	var guard_ids: Array[String] = []
	var cursor := 0
	for index in guards:
		var id := SimulationFixture.node(tx, &"character")
		tx.set_value(id, "faction", "blue")
		tx.set_value(id, "position", free[cursor])
		cursor += 1
		tx.set_value(id, "quota", guard_quotas[rng.randi_range(0, guard_quotas.size() - 1)])
		tx.set_value(id, "facing", ["up", "down", "left", "right"][rng.randi_range(0, 3)])
		tx.set_value(id, "vision_range", rng.randi_range(3, 7))
		tx.set_value(id, "vision_angle", [60, 90, 120][rng.randi_range(0, 2)])
		tx.set_value(id, "observation_level", "map")
		var route: Array = []
		for point in rng.randi_range(2, 5):
			route.append({"cell": free[cursor], "wait": rng.randi_range(0, 3)})
			cursor += 1
		tx.set_value(id, "route", route)
		tx.set_value(id, "route_mode", "loop" if rng.randi_range(0, 1) == 0 else "pingpong")
		BehaviorFixture.assign(tx, id)
		guard_ids.append(id)
	if guards > 0: tx.set_value("behaviorTree", "root", BehaviorTemplates.patrol_guard() if reactive else {"type": "patrol"})
	var camera_ids: Array[String] = []
	for index in cameras:
		var id := SimulationFixture.node(tx, &"camera")
		var origin := free[cursor]
		cursor += 1
		tx.set_value(id, "position", origin)
		var frames: Array = []
		for frame in rng.randi_range(2, 4):
			var cells := {}
			var anchor := origin + Vector2i(rng.randi_range(-3, 1), rng.randi_range(-3, 1))
			for y in range(anchor.y, anchor.y + 3):
				for x in range(anchor.x, anchor.x + 3):
					var cell := Vector2i(x, y)
					if CellShapes.contains(Vector2i(columns, rows), cell): cells[cell] = true
			frames.append({"ticks": rng.randi_range(1, 4), "cells": cells})
		tx.set_value(id, "detection_action", frames)
		camera_ids.append(id)
	var errors := tx.validate()
	assert(errors.is_empty(), str(errors.map(func(issue: Diagnostic) -> String: return issue.message)))
	tx.commit().apply(doc)
	return {"doc": doc, "intruder": intruder, "start": start, "goal": goal, "guards": guard_ids, "cameras": camera_ids}

static func small(rng: RandomNumberGenerator, trial: int, reactive := true) -> Dictionary:
	var walls := {}
	for y in 3:
		for x in range(1, 4):
			if rng.randf() < 0.15: walls[Vector2i(x, y)] = true
	var quota := trial % 5 + 1
	var doc := AnalysisFixture.document(5, 4, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1)
		tx.set_value("character", "quota", quota)
		var actions: Array = []
		for name in AnalysisGraph.NAMES: actions.append({"name": name, "quota": rng.randi_range(1, 3)})
		actions.append({"name": "wait", "quota": rng.randi_range(1, 3)})
		actions.append({"name": "destroy"})
		tx.set_value("character", "actions", actions)
		if not walls.is_empty():
			var wall := SimulationFixture.terrain(tx, "wall_preset", walls)
			tx.set_value(wall, "collision_layer", 3)
			tx.set_value(wall, "destroy_quota_cost", rng.randi_range(1, 3))
		var guard := SimulationFixture.node(tx, &"character")
		tx.set_value(guard, "faction", "blue")
		tx.set_value(guard, "position", Vector2i(3, 3))
		tx.set_value(guard, "collision_layer", 2)
		tx.set_value(guard, "quota", (trial * 3) % 5 + 1)
		tx.set_value(guard, "vision_range", 3)
		tx.set_value(guard, "vision_angle", 90)
		tx.set_value(guard, "actions", [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		tx.set_value(guard, "route", [{"cell": Vector2i(3, 3), "wait": 0}, {"cell": Vector2i(4, 1), "wait": 1}])
		tx.set_value(guard, "route_mode", "loop")
		BehaviorFixture.assign(tx, guard)
		tx.set_value("behaviorTree", "root", BehaviorTemplates.patrol_guard() if reactive else {"type": "patrol"})
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(4, 0))
		tx.set_value(camera, "collision_layer", 4)
		tx.set_value(camera, "detection_action", [{"ticks": 1 + trial % 3, "cells": {Vector2i(1, 0): true, Vector2i(2, 0): true}}, {"ticks": 1 + trial % 2, "cells": {Vector2i(2, 1): true, Vector2i(3, 1): true}}])
		var area := SimulationFixture.node(tx, &"area")
		tx.set_value(area, "cells", {Vector2i(1, 0): true})
		SimulationFixture.logic(tx, [{"type": "area_enter", "area": area}], [SimulationFixture.signal_text(tx, "intruder passed")], [{"type": "actor_is", "character": "character"}])
		if trial % 4 == 0:
			tx.set_value("map", "interaction_rule", "capture")
			tx.set_value("map", "capture_catcher", "blue"))
	return {"doc": doc, "intruder": "character", "goal": Vector2i(4, 3), "guards": ["character_2"], "cameras": ["camera"]}
