extends VerifySuite

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"
const ACTIONS := [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}, {"name": "destroy"}, {"name": "jump"}]
func _init() -> void: call_deferred("_run")

func _node(tx: SceneTransaction, type: StringName) -> String:
	return tx.add_node(NodeTypes.item_parent(type), type).id

func _doc(positions: Array, build: Callable, quotas: Array = [], priorities: Array = []) -> SceneDocument:
	var doc := SceneDocument.create("Events", ASSET, Vector2i(120, 120), Vector2.ZERO, Vector2(60, 0), 60, 1, 12, 12)
	var tx := SceneTransaction.new(doc, "Simulation phase 2 fixture")
	for index in positions.size():
		var id := _node(tx, &"character")
		tx.set_value(id, "position", positions[index])
		tx.set_value(id, "actions", ACTIONS)
		if not quotas.is_empty(): tx.set_value(id, "quota", quotas[index])
		if not priorities.is_empty(): tx.set_value(id, "action_priority", priorities[index])
	build.call(tx)
	var errors := tx.validate()
	check(errors.is_empty(), "Phase 2 fixture passes validation: " + str(errors.map(func(issue: Diagnostic) -> String: return issue.message)))
	tx.commit().apply(doc)
	return doc

func _signal(tx: SceneTransaction, message: String) -> Dictionary:
	return SimulationFixture.signal_text(tx, message)

func _trigger(tx: SceneTransaction, actions: Array) -> String:
	return SimulationFixture.logic(tx, [], actions)

func _terrain(tx: SceneTransaction, kind: String, cells: Dictionary) -> String:
	var id := _node(tx, &"terrain")
	SceneOps.set_terrain_kind(tx, id, kind)
	tx.set_value(id, "cells", cells)
	return id

func _action(sim: Simulation, name: String, id := "character") -> Dictionary:
	for action in sim.available_actions(id):
		if action.name == name: return action
	return {}

func _act(sim: Simulation, choices: Dictionary) -> void:
	for id in sim.waiting.duplicate(): check(sim.submit(id, choices[id] if choices.has(id) else "wait"), "Requested action is available: " + id)
	sim.advance_to(sim.time + 6000)

func _kind(entries: Array, kind: String) -> Array:
	return entries.filter(func(entry: Dictionary) -> bool: return entry.kind == kind)

func _frames() -> void:
	var doc := _doc([], func(tx: SceneTransaction) -> void:
		var a := _node(tx, &"camera")
		var b := _node(tx, &"camera")
		var c := _node(tx, &"camera")
		tx.set_value(b, "position", Vector2i(1, 0))
		tx.set_value(c, "position", Vector2i(2, 0))
		tx.set_value(a, "detection_action", [{"ticks": 2, "cells": {Vector2i(2, 2): true}}, {"ticks": 1, "cells": {Vector2i(3, 3): true}}, {"ticks": 3, "cells": {Vector2i(4, 4): true}}])
		tx.set_value(b, "detection_action", [{"ticks": 1, "cells": {}}, {"ticks": 1, "cells": {Vector2i.ONE: true}}])
		tx.set_value(c, "detection_action", [{"ticks": 2147483647, "cells": {}}, {"ticks": 1, "cells": {}}]))
	var sim := Simulation.new(SceneExport.encode(doc))
	for entry in [[0, 0], [59, 0], [60, 0], [119, 0], [120, 1], [179, 1], [180, 2], [359, 2], [360, 0]]:
		sim.advance_to(entry[0])
		check(sim.camera_frame("camera") == entry[1] and sim.display_cells("camera") == doc.node("camera").props.detection_action[entry[1]].cells and sim.camera_frame("camera_2") == (entry[0] / 60) % 2 and sim.camera_frame("camera_3") == 0, "Camera loops respect exact integer boundaries and durations whose sum exceeds int32")

func _detection() -> void:
	var doc := _doc([Vector2i(0, 2)], func(tx: SceneTransaction) -> void:
		var enter := _trigger(tx, [_signal(tx, "enter")])
		var leave := _trigger(tx, [_signal(tx, "exit")])
		for type in [&"camera", &"detection"]:
			var id := _node(tx, type)
			if type == &"camera": tx.set_value(id, "detection_action", [{"ticks": 100, "cells": {Vector2i(1, 2): true}}])
			else: tx.set_value(id, "cells", {Vector2i(1, 2): true})
			SimulationFixture.listen(tx, enter, {"type": "enemy_enter", "detector": id})
			SimulationFixture.listen(tx, leave, {"type": "enemy_exit", "detector": id})
			tx.set_value(id, "visible", false), [5])
	var sim := Simulation.new(SceneExport.encode(doc))
	check(sim.drain_logs().is_empty(), "Outside actors do not trigger at tick zero")
	var collected: Array = []
	for action in ["right", "right", "left", "wait", "left"]:
		_act(sim, {"character": action})
		collected.append_array(sim.drain_logs())
	check(_kind(collected, "enter").map(func(e: Dictionary) -> Array: return [e.time, e.source_id]) == [[12, "camera"], [12, "detection"], [36, "camera"], [36, "detection"]], "Quota 5 crossing and reentry trigger both sources immediately in document order")
	check(_kind(collected, "exit").map(func(e: Dictionary) -> int: return e.time) == [24, 24, 60, 60] and _kind(collected, "signal").size() == 8, "Leaving and reentering retrigger, while staying inside does not repeat")
	var initial := Simulation.new(SceneExport.encode(_doc([Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)], func(tx: SceneTransaction) -> void:
		tx.set_value("character_3", "faction", "blue")
		for type in [&"camera", &"detection"]:
			var id := _node(tx, type)
			var cells := {Vector2i(1, 2): true, Vector2i(2, 2): true, Vector2i(3, 2): true}
			if type == &"camera": tx.set_value(id, "detection_action", [{"ticks": 1, "cells": cells}])
			else: tx.set_value(id, "cells", cells), [], [2, 1, 3])))
	var entries := _kind(initial.drain_logs(), "enter")
	check(entries.map(func(e: Dictionary) -> Array: return [e.time, e.source_id, e.actor_id]) == [[0, "camera", "character_2"], [0, "camera", "character"], [0, "detection", "character_2"], [0, "detection", "character"]], "Tick-zero entry is per source/actor, ordered by document then Priority, excluding friendly actors")
	_act(initial, {})
	check(initial.drain_logs().is_empty() and initial.last_action("character").action == "wait", "Static detection membership does not repeat on integer updates or waits")

func _event_order() -> void:
	var doc := _doc([Vector2i(1, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		var open_action := {"type": "open", "terrain": "terrain"}
		var door := _terrain(tx, "entrance_preset", {Vector2i(2, 1): true})
		var signal_enter := _signal(tx, "enter-A")
		var enter := _trigger(tx, [open_action, signal_enter, _signal(tx, "enter-B")])
		var leave := _trigger(tx, [_signal(tx, "exit")])
		var camera := _node(tx, &"camera")
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(0, 0): true}}, {"ticks": 2, "cells": {Vector2i(1, 1): true}}])
		SimulationFixture.listen(tx, enter, {"type": "enemy_enter", "detector": camera})
		SimulationFixture.listen(tx, leave, {"type": "enemy_exit", "detector": camera})
		for message in ["timer-1", "timer-2"]:
			var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
			tx.set_value(timer, "actions", [_signal(tx, message)]))
	var before := SceneExport.text(doc)
	var sim := Simulation.new(SceneExport.encode(doc))
	check(not sim.vision_cells("character").has(Vector2i(3, 1)), "Closed door blocks runtime vision")
	_act(sim, {"character": "right"})
	var entries := sim.drain_logs()
	check(_kind(entries, "signal").map(func(e: Dictionary) -> String: return e.rule_fields.fields[0].value) == ["enter-A", "enter-B", "timer-1", "timer-2", "exit"] and entries.all(func(e: Dictionary) -> bool: return e.time == 60), "Integer ordering is frame/detection/trigger/events, timers in document order, then action/detection")
	check(sim.properties("character").position == Vector2i(2, 1) and sim.last_action("character").success and not sim.properties("terrain").independent_occupy and sim.is_open_terrain("terrain") and sim.vision_cells("character").has(Vector2i(3, 1)), "Immediate rule opening affects the same-time movement and visibility")
	check(_kind(sim.events("character"), "action").size() == 1 and sim.events("character")[0].kind == "enter" and sim.events("character").back().kind == "exit" and SceneExport.text(doc) == before, "Related events stay in the actor history without replacing last action or changing the document")
	var boundary := Simulation.new(SceneExport.encode(_doc([Vector2i(1, 1)], func(tx: SceneTransaction) -> void:
		var camera := _node(tx, &"camera")
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(2, 1): true}}, {"ticks": 1, "cells": {}}]))))
	_act(boundary, {"character": "right"})
	check(boundary.drain_logs().is_empty(), "An expired frame cannot report a spurious entry at the completion boundary")
	var timers := Simulation.new(SceneExport.encode(_doc([], func(tx: SceneTransaction) -> void:
		for interval in [2, 3]:
			var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
			tx.set_value(timer, "when", [{"type": "every", "ticks": interval}])
			tx.set_value(timer, "actions", [_signal(tx, str(interval))]))))
	check(timers.drain_logs().is_empty(), "Timers do not fire at zero")
	timers.advance_to(360)
	check(_kind(timers.drain_logs(), "rule").map(func(e: Dictionary) -> Array: return [e.time, e.rule_fields.source]) == [[120, "rule_1"], [180, "rule_2"], [240, "rule_1"], [360, "rule_1"], [360, "rule_2"]], "Timer intervals repeat at exact multiples and same-time document order")

func _pick() -> void:
	var doc := _doc([Vector2i(1, 1)], func(tx: SceneTransaction) -> void:
		var actions: Array = ACTIONS.duplicate(true)
		actions[5].quota = 3
		tx.set_value("character", "actions", actions)
		for index in 3:
			var item := _node(tx, &"object")
			tx.set_value(item, "position", Vector2i(1, 1))
			tx.set_value(item, "can_be_picked", index != 0)
		SimulationFixture.listen(tx, _trigger(tx, [_signal(tx, "picked")]), {"type": "picked_up", "object": "object_2"}), [3])
	var sim := Simulation.new(SceneExport.encode(doc))
	check(_action(sim, "pick").target.id == "object_2" and _action(sim, "pick").cost == 3 and sim.submit("character", "pick"), "Pick skips unpickable items and locks the first eligible document item and local quota")
	sim.advance_to(59)
	check(sim.exists("object_2") and sim.carried("character").is_empty(), "Pending pick has no effect before its full duration")
	sim.advance_to(60)
	check(not sim.exists("object_2") and sim.carried("character") == ["object_2"] and sim.exists("object") and sim.exists("object_3") and sim.last_action("character").action == "pick" and _kind(sim.drain_logs(), "signal").size() == 1, "Pick removes one object, retains its carried identity and fires its trigger immediately")
	_act(sim, {"character": "pick"})
	check(sim.carried("character") == ["object_2", "object_3"] and not _action(sim, "pick").enabled and not sim.submit("character", "pick"), "Inventory is ordered and pick disables when no eligible target remains")
	var race := Simulation.new(SceneExport.encode(_doc([Vector2i.ONE, Vector2i.ONE], func(tx: SceneTransaction) -> void:
		for id in ["character", "character_2"]: tx.set_value(id, "independent_occupy", false)
		for index in 2:
			var item := _node(tx, &"object")
			tx.set_value(item, "position", Vector2i.ONE))))
	check(race.submit("character_2", "pick") and race.submit("character", "pick"), "Simultaneous picks see the same first item despite reversed submissions")
	race.advance_to(60)
	check(race.carried("character") == ["object"] and race.carried("character_2").is_empty() and race.exists("object_2") and not race.last_action("character_2").success and race.last_action("character_2").time == 60 and race.last_action("character_2").message.contains("no longer exists"), "Losing pick consumes full duration and does not retarget another remaining item")

func _destroy() -> void:
	var doc := _doc([Vector2i(1, 2)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		var unloaded := _node(tx, &"terrain")
		tx.set_value(unloaded, "cells", {Vector2i(2, 2): true})
		for index in 2:
			var item := _node(tx, &"object")
			tx.set_value(item, "position", Vector2i(2, 2))
			tx.set_value(item, "can_be_destroyed", true)
			tx.set_value(item, "destroy_quota_cost", 3 + index)
		for index in 2:
			var camera := _node(tx, &"camera")
			tx.set_value(camera, "position", Vector2i(2, 2))
			tx.set_value(camera, "collision_layer", 4 << index)
			tx.set_value(camera, "can_be_destroyed", true)
			tx.set_value(camera, "destroy_quota_cost", 2 + index)
		var wall := _terrain(tx, "wall_preset", {Vector2i(2, 2): true, Vector2i(3, 2): true})
		var other := _terrain(tx, "wall_preset", {Vector2i(2, 2): true})
		tx.set_value(wall, "destroy_quota_cost", 1)
		tx.set_value(other, "collision_layer", 16))
	var before := SceneExport.text(doc)
	var sim := Simulation.new(SceneExport.encode(doc))
	for entry in [["camera", 2], ["camera_2", 3], ["object", 3], ["object_2", 4], ["terrain_2", 1], ["terrain_3", 5]]:
		var action := _action(sim, "destroy")
		var start := sim.time
		check(action.enabled and action.target.id == entry[0] and action.cost == entry[1] and sim.submit("character", "destroy"), "Destroy prioritizes type then document order and locks target-owned quota: " + entry[0])
		sim.advance_to(start + entry[1] * 60 - 1)
		check(sim.last_action("character").is_empty() or sim.last_action("character").time < start + entry[1] * 60, "Destruction waits for the complete target-owned duration")
		sim.advance_to(start + entry[1] * 60)
		check(sim.last_action("character").success, "Locked destroy completes successfully")
	check(sim.properties("terrain_2").cells == {Vector2i(3, 2): true} and sim.properties("terrain").cells == {Vector2i(2, 2): true} and not _action(sim, "destroy").enabled and SceneExport.text(doc) == before, "Destroy removes a single loaded terrain cell, leaves unloaded cells and original data intact")
	var race := Simulation.new(SceneExport.encode(_doc([Vector2i(1, 2), Vector2i(3, 2)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character_2", "facing", "left")
		tx.set_value("character_2", "faction", "blue")
		var camera := _node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(2, 2))
		tx.set_value(camera, "can_be_destroyed", true)
		tx.set_value(camera, "destroy_quota_cost", 2)
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i(1, 2): true}}])
		SimulationFixture.listen(tx, _trigger(tx, [_signal(tx, "should-not-leave")]), {"type": "enemy_exit", "detector": camera})
		SimulationFixture.listen(tx, _trigger(tx, [_signal(tx, "destroyed")]), {"type": "destroyed", "target": camera}), [], [2, 1])))
	race.drain_logs()
	_act(race, {"character": "destroy", "character_2": "destroy"})
	var logs := race.drain_logs()
	check(not race.exists("camera") and race.last_action("character_2").success and not race.last_action("character").success and race.last_action("character").time == 120 and _kind(logs, "signal").size() == 1 and _kind(logs, "exit").is_empty(), "Destroy ignores faction; losing locked target fails with full cost; destroyed camera emits no exit")
	_act(race, {})
	check(race.drain_logs().is_empty() and not _action(race, "destroy").enabled, "Removed camera stops all later detection; characters are never destroy targets")
	var vision := Simulation.new(SceneExport.encode(_doc([Vector2i.ONE], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "vision_angle", 360)
		var wall := _terrain(tx, "wall_preset", {Vector2i(2, 1): true, Vector2i(2, 2): true})
		tx.set_value(wall, "destroy_quota_cost", 1))))
	check(not vision.vision_cells("character").has(Vector2i(3, 1)), "Intact terrain cell blocks sight")
	_act(vision, {"character": "destroy"})
	check(vision.vision_cells("character").has(Vector2i(3, 1)) and not vision.vision_cells("character").has(Vector2i(3, 3)), "Removing one cell invalidates vision while the other wall cell still blocks")

func _jump() -> void:
	for priorities in [[2, 1], [1, 2]]:
		var sim := Simulation.new(SceneExport.encode(_doc([Vector2i.ONE, Vector2i(5, 5)], func(tx: SceneTransaction) -> void:
			tx.set_value("character", "facing", "left")
			for end in [Vector2i(5, 5), Vector2i(6, 6)]:
				var jump := _node(tx, &"jump")
				tx.set_value(jump, "start", Vector2i.ONE)
				tx.set_value(jump, "end", end)
				tx.set_value(jump, "quota_cost", 3), [3, 1], priorities)))
		var choice := _action(sim, "jump")
		check(choice.enabled and choice.target.id == "jump" and choice.cost == 3 and not _action(sim, "jump", "character_2").enabled, "Jump locks first document S, target-owned cost and remains selectable with occupied E")
		_act(sim, {"character": "jump", "character_2": "up"})
		check(sim.last_action("character").success == (priorities[0] == 2) and sim.last_action("character").time == 60 and sim.properties("character").facing == "left" and sim.properties("character").position == (Vector2i(5, 5) if priorities[0] == 2 else Vector2i.ONE), "Jump checks occupancy at completion after earlier Priority effects and retains facing")
	var blocked := Simulation.new(SceneExport.encode(_doc([Vector2i.ONE, Vector2i(4, 5)], func(tx: SceneTransaction) -> void:
		var jump := _node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i.ONE)
		tx.set_value(jump, "end", Vector2i(5, 5)), [], [2, 1])))
	_act(blocked, {"character": "jump", "character_2": "right"})
	check(not blocked.last_action("character").success and blocked.properties("character").position == Vector2i.ONE and blocked.last_action("character").message.contains("destination"), "Jump fails if another actor occupies previously empty E before completion")
	var same := Simulation.new(SceneExport.encode(_doc([Vector2i.ONE], func(tx: SceneTransaction) -> void:
		var jump := _node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i.ONE)
		tx.set_value(jump, "end", Vector2i.ONE))))
	_act(same, {"character": "jump"})
	check(same.last_action("character").success and same.properties("character").position == Vector2i.ONE, "Coincident S/E does not collide with the actor itself")

func _determinism() -> void:
	var doc := _doc([Vector2i.ONE], func(tx: SceneTransaction) -> void:
		var object := _node(tx, &"object")
		tx.set_value(object, "position", Vector2i.ONE)
		SimulationFixture.listen(tx, _trigger(tx, [_signal(tx, "拾取信号")]), {"type": "picked_up", "object": object})
		var jump := _node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i.ONE)
		tx.set_value(jump, "end", Vector2i(4, 4))
		var detection := _node(tx, &"detection")
		tx.set_value(detection, "cells", {Vector2i(4, 4): true})
		SimulationFixture.listen(tx, _trigger(tx, [_signal(tx, "到达")]), {"type": "enemy_enter", "detector": detection})
		var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
		tx.set_value(timer, "when", [{"type": "every", "ticks": 2}])
		tx.set_value(timer, "actions", [_signal(tx, "计时")]))
	var input := SceneExport.encode(doc)
	var original := NodeCodec.write(input)
	var results: Array = []
	for run in 2:
		var sim := Simulation.new(input)
		var logs: Array = sim.drain_logs()
		for action in ["pick", "jump", "right", "wait", "left"]:
			_act(sim, {"character": action})
			logs.append_array(sim.drain_logs())
		results.append([sim.nodes.duplicate(true), sim.carried("character"), sim.events("character"), logs])
	check(results[0] == results[1] and SceneExport.text(doc) == original and NodeCodec.write(input) == original, "Full interaction/detection/timer sequence is deterministic and isolated from source document and encoded input")

func _run() -> void:
	_frames()
	_detection()
	_event_order()
	_pick()
	_destroy()
	_jump()
	_determinism()
	finish("Simulation phase 2")
