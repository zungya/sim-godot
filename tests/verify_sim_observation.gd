extends VerifySuite

func _init() -> void: call_deferred("_run")

func _visibility() -> void:
	var doc := SimulationFixture.create([Vector2i(2, 2), Vector2i(3, 2), Vector2i(12, 12)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "vision_range", 3)
		tx.set_value("character", "awareness_range", 0)
		tx.set_value("character_2", "faction", "blue")
		for position in [Vector2i(3, 3), Vector2i(12, 12)]:
			var id := SimulationFixture.node(tx, &"object")
			tx.set_value(id, "position", position)
			tx.set_value(id, "visible", false)
		for position in [Vector2i(4, 2), Vector2i(13, 12)]:
			var id := SimulationFixture.node(tx, &"camera")
			tx.set_value(id, "position", position)
		SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(4, 3): true})
		tx.set_value("terrain", "independent_occupy", false))
	var kernel := Simulation.new(SceneExport.encode(doc))
	var observation := SimulationObservation.encode(kernel, "character")
	check(observation.keys() == ["time", "self", "visible_cells", "seen", "actions", "events"] and observation.time == 0 and observation.self.keys() == ["id", "faction", "position", "facing", "quota", "carried", "last_action"] and observation.self.last_action.is_empty(), "Observation and self have the exact ordered fields, time zero and no completed action")
	check(observation.seen.characters == [{"id": "character_2", "faction": "blue", "position": [3, 2], "facing": "up", "blocked": true}] and observation.seen.objects == [{"id": "object", "position": [3, 3]}] and observation.seen.cameras == [{"id": "camera", "faction": "blue", "position": [4, 2], "frame": 0, "blocked": false}], "Sight filters each object type, excludes self, and ignores editor visibility")
	check(observation.visible_cells == SimulationObservation.sorted_cells(kernel.vision_cells("character")).map(SimulationObservation.cell) and observation.seen.terrain == [{"terrain": "terrain", "kind": "entrance_preset", "cell": [4, 3], "blocked": false}], "Visible cells are sorted y/x; current loaded terrain includes initially open doors")
	check(observation.actions[5] == {"name": "pick", "cost": 1, "enabled": false, "reason": "no_target"} and observation.actions[6] == {"name": "destroy", "cost": 0, "enabled": false, "reason": "no_target"} and observation.actions[7] == {"name": "jump", "cost": 0, "enabled": false, "reason": "not_on_jump"}, "Unavailable interactions expose stable reason codes and no invented target cost")
	check(observation.actions.slice(0, 5).all(func(row: Dictionary) -> bool: return row.enabled and not row.has("reason")), "Directions and wait stay enabled without an unavailable reason")

func _changes() -> void:
	var doc := SimulationFixture.create([Vector2i.ONE, Vector2i(8, 7)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "observation_level", "global")
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "awareness_range", 0)
		tx.set_value("character_2", "facing", "down")
		var open_action := {"type": "open", "terrain": "terrain"}
		var second_open := {"type": "open", "terrain": "terrain_2"}
		for position in [Vector2i(4, 1), Vector2i(7, 8)]:
			var id := SimulationFixture.terrain(tx, "entrance_preset", {position: true})
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(2, 1): true, Vector2i(8, 8): true})
		tx.set_value(wall, "destroy_quota_cost", 1)
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "position", Vector2i.ONE)
		SimulationFixture.listen(tx, SimulationFixture.logic(tx, [], [open_action, second_open, SimulationFixture.signal_text(tx, "秘密警报 Ω")] ), {"type": "picked_up", "object": item})
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(2, 1))
		tx.set_value(camera, "can_be_destroyed", true)
		tx.set_value(camera, "destroy_quota_cost", 1)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i.ONE: true}}])
		var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
		tx.set_value(timer, "actions", [SimulationFixture.signal_text(tx, "定时")])
		var jump := SimulationFixture.node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i.ONE)
		tx.set_value(jump, "end", Vector2i(10, 10))
		tx.set_value(jump, "quota_cost", 3), [5, 1])
	var initial := SceneExport.text(doc)
	var kernel := Simulation.new(SceneExport.encode(doc))
	var first := SimulationObservation.encode(kernel, "character")
	check(first.events == [{"time": 0, "kind": "enter", "source": "camera"}] and first.actions[7].cost == 3, "Initial detection is observable and jump cost comes from its target")
	var cursor := kernel.events("character").size()
	for action in ["destroy", "pick", "destroy", "wait", "wait"]:
		SimulationFixture.act(kernel, {"character": action, "character_2": "destroy"})
	var observation := SimulationObservation.encode(kernel, "character", cursor)
	check(observation.time == 60 and observation.time * observation.self.quota / 60 == 5 and observation.self.carried == ["object"] and observation.self.last_action == {"action": "wait", "success": true}, "Scenario time, opportunities, carried stable id and last action follow the runtime")
	check(observation.seen.cameras.is_empty() and observation.seen.objects.is_empty() and observation.seen.terrain == [{"terrain": "terrain", "kind": "entrance_preset", "cell": [4, 1], "blocked": false}], "Removed entities disappear and terrain reports remaining visible cells and their current blocking state")
	check(observation.events.size() == 5 and observation.events.all(func(event: Dictionary) -> bool: return event.kind == "action") and not JSON.stringify(observation).contains("秘密警报"), "Actor events contain only its actions/detection; notice text never enters an observation")
	var world := SimulationObservation.world_state(kernel)
	check(observation.global.terrain == world.terrain and observation.global.cameras.is_empty() and observation.global.objects.is_empty(), "Global carries full terrain changes outside FOV and omits removed objects/cameras")
	check(world.objects == [{"id": "object", "exists": false, "position": [1, 1]}] and not world.cameras[0].exists and world.terrain.destroyed.size() == 2 and world.terrain.open.size() == 2, "Full world state retains removed identities and terrain changes outside the actor's FOV")
	var events := SimulationObservation.world_events(kernel, 0)
	check(events.any(func(event: Dictionary) -> bool: return event.kind == "signal" and event.fields[0].value == "秘密警报 Ω" and event.rule == "rule_1" and event.source == "signalFormatOut") and events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == "character_2" and event.cell == [8, 8]), "World events retain original notice text, signal identity and precise destroyed cell")
	var before := [world, kernel.world_events.duplicate(true), kernel.events("character"), kernel.waiting.duplicate()]
	check(SimulationObservation.encode(kernel, "character", cursor) == observation and before == [SimulationObservation.world_state(kernel), kernel.world_events, kernel.events("character"), kernel.waiting] and SceneExport.text(doc) == initial, "Repeated observation is pure and does not consume cursor events or alter source data")

func _failures() -> void:
	var boundary := Simulation.new(SceneExport.encode(SimulationFixture.create([Vector2i.ZERO], func(_tx: SceneTransaction) -> void: pass)))
	SimulationFixture.act(boundary, {"character": "up"})
	check(SimulationObservation.encode(boundary, "character").self.last_action == {"action": "up", "success": false, "reason": "out_of_grid"}, "Out-of-grid failure has stable reason without a fabricated blocker")
	var blocked := Simulation.new(SceneExport.encode(SimulationFixture.create([Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
		var jump := SimulationFixture.node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i.ONE)
		tx.set_value(jump, "end", Vector2i(2, 1)))))
	SimulationFixture.act(blocked, {"character": "right"})
	check(SimulationObservation.encode(blocked, "character").self.last_action == {"action": "right", "success": false, "reason": "blocked", "by": "character_2"}, "Blocked movement identifies the blocker and still turns")
	SimulationFixture.act(blocked, {"character": "jump"})
	check(SimulationObservation.encode(blocked, "character").self.last_action == {"action": "jump", "success": false, "reason": "destination_blocked", "by": "character_2"}, "Jump failure identifies the occupied destination's blocker")
	var missing := Simulation.new(SceneExport.encode(SimulationFixture.create([Vector2i.ONE, Vector2i.ONE], func(tx: SceneTransaction) -> void:
		for id in ["character", "character_2"]: tx.set_value(id, "independent_occupy", false)
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "position", Vector2i.ONE))))
	SimulationFixture.act(missing, {"character": "pick", "character_2": "pick"})
	check(SimulationObservation.encode(missing, "character_2").self.last_action == {"action": "pick", "success": false, "reason": "target_missing", "target": "object"}, "Losing a locked item reports target_missing and its stable id")

func _levels() -> void:
	var doc := SimulationFixture.create([Vector2i(2, 2), Vector2i(3, 2), Vector2i(12, 12), Vector2i(14, 12)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "vision_range", 2)
		tx.set_value("character", "awareness_range", 0)
		for id in ["character_2", "character_3"]: tx.set_value(id, "faction", "blue")
		tx.set_value("character_4", "independent_occupy", false)
		for position in [Vector2i(3, 3), Vector2i(12, 12)]:
			var id := SimulationFixture.node(tx, &"object")
			tx.set_value(id, "position", position)
		for position in [Vector2i(4, 2), Vector2i(11, 12)]:
			var id := SimulationFixture.node(tx, &"camera")
			tx.set_value(id, "position", position)
		tx.set_value("camera_2", "collision_layer", 2)
		var ground := SimulationFixture.terrain(tx, "ground_preset", {Vector2i(3, 3): true})
		tx.set_value(ground, "collision_layer", 0)
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(3, 3): true, Vector2i(10, 10): true})
		tx.set_value(wall, "collision_layer", 2)
		var unloaded := SimulationFixture.node(tx, &"terrain")
		tx.set_value(unloaded, "cells", {Vector2i(4, 1): true}))
	var observations := {}
	for level in ["local", "map", "global"]:
		var tx := SceneTransaction.new(doc, "Observation level")
		tx.set_value("character", "observation_level", level)
		assert(tx.validate().is_empty())
		var change := tx.commit()
		if change != null: change.apply(doc)
		var kernel := Simulation.new(SceneExport.encode(doc))
		var observed := SimulationObservation.encode(kernel, "character")
		observations[level] = observed
		check(observed.has("global") == (level == "global") and observed.seen.characters.size() == 1 and observed.seen.objects.size() == 1 and observed.seen.cameras.size() == 1, "Only global adds omniscient information; seen remains FOV-limited: " + level)
		check(observed.seen.terrain == [{"terrain": "terrain", "kind": "ground_preset", "cell": [3, 3], "blocked": false}, {"terrain": "terrain_2", "kind": "wall_preset", "cell": [3, 3], "blocked": true}] and observed.seen.characters[0].blocked and not observed.seen.cameras[0].blocked, "Terrain includes current loaded cells in y/x/document order and blocking uses both independent flags and shared layers: " + level)
		if level != "global": continue
		check(observed.keys() == ["time", "self", "visible_cells", "seen", "global", "actions", "events"] and observed.global.characters.size() == 3 and observed.global.characters[2].id == "character_4" and not observed.global.characters[2].blocked and observed.global.objects.size() == 2 and observed.global.cameras.size() == 2 and observed.global.cameras[1].blocked and observed.global.terrain == {"destroyed": [], "open": []}, "Global contains all other characters including allies, all extant objects/cameras and full terrain changes in specified field order")
		SimulationFixture.act(kernel, {"character_3": "pick"})
		observed = SimulationObservation.encode(kernel, "character")
		check(observed.global.characters[1].carried == ["object_2"] and observed.global.objects.size() == 1 and SimulationObservation.world_state(kernel).objects[1].exists == false, "Global reports other characters' carried IDs and omits removed objects while world.state still retains identities")
	check(observations.local == observations.map and observations.local.seen == observations.global.seen, "Local and map have the same instantaneous observation; map knowledge comes from initial hello rather than hidden runtime information")
	var tx := SceneTransaction.new(doc, "Nonoccupying observer")
	tx.set_value("character", "independent_occupy", false)
	assert(tx.validate().is_empty())
	tx.commit().apply(doc)
	var observed := SimulationObservation.encode(Simulation.new(SceneExport.encode(doc)), "character")
	check(observed.seen.terrain.all(func(entry: Dictionary) -> bool: return not entry.blocked) and observed.global.characters.all(func(entry: Dictionary) -> bool: return not entry.blocked) and observed.global.cameras.all(func(entry: Dictionary) -> bool: return not entry.blocked), "A nonoccupying observer is not blocked by terrain, characters or cameras")

func _run() -> void:
	_levels()
	_visibility()
	_changes()
	_failures()
	finish("Simulation observation")
