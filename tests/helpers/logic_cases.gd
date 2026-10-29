## Deterministic, valid projects used by both runtime assertions and real CLI parity.
class_name LogicCases extends RefCounted

const CASES := ["logic_pick", "logic_destroy", "logic_detection", "logic_close", "logic_fps", "logic_capture", "logic_every", "logic_nochange", "signal_fields"]

static func create(scenario: String) -> SceneDocument:
	var positions: Array = [Vector2i.ONE]
	if scenario == "logic_pick": positions.append(Vector2i(5, 5))
	if scenario in ["logic_fps", "logic_capture"]: positions.append(Vector2i(2, 1))
	if scenario == "logic_detection": positions.append_array([Vector2i(1, 2), Vector2i(1, 3)])
	if scenario == "logic_close": positions.append(Vector2i(3, 1))
	var controllers: Array = []
	for index in positions.size(): controllers.append("formatInput")
	var build := func(tx: SceneTransaction) -> void:
		for index in positions.size():
			var actor: String = "character" if index == 0 else "character_%d" % (index + 1)
			tx.set_value(actor, "vision_angle", 360)
			tx.set_value(actor, "observation_level", "global")
			tx.set_value(actor, "facing", "right" if index == 0 else "left")
			tx.set_value(actor, "independent_occupy", false)
		var channel := SimulationFixture.node(tx, &"signalFormatOut")
		tx.set_value(channel, "name", "任务😀" + String.chr(1))
		tx.set_value(channel, "fields", [{"key": "阵营😀" + String.chr(1), "value": "默认"}, {"key": "empty", "value": ""}])
		var custom := {"type": "signal", "target": channel, "payload": {"fields": [{"key": "阵营😀" + String.chr(1), "value": "红方😀" + String.chr(11)}, {"key": "empty", "value": ""}]}}
		match scenario:
			"signal_fields":
				var empty := SimulationFixture.node(tx, &"signalFormatOut")
				tx.set_value(empty, "name", "无字段😀")
				var ordered := SimulationFixture.node(tx, &"signalFormatOut")
				tx.set_value(ordered, "name", "得分😀")
				tx.set_value(ordered, "fields", [{"key": "team", "value": "red"}, {"key": "points", "value": "0"}, {"key": "note", "value": ""}])
				var values := [{"key": "team", "value": "blue"}, {"key": "points", "value": "10"}, {"key": "note", "value": "中文😀" + String.chr(7)}]
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [custom, {"type": "signal", "target": empty, "payload": {"fields": []}}, {"type": "signal", "target": ordered, "payload": {"fields": values}}], [], 2)
			"logic_pick":
				var item := SimulationFixture.node(tx, &"object")
				tx.set_value(item, "position", Vector2i.ONE)
				var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(2, 1): true})
				var when := [{"type": "picked_up", "object": item}, {"type": "picked_up", "object": item}]
				SimulationFixture.logic(tx, when, [SimulationFixture.signal_text(tx, "第一条"), {"type": "open", "terrain": door}, custom], [{"type": "actor_faction", "faction": "red"}, {"type": "actor_is", "character": "character"}, {"type": "actor_carries", "object": item}], 1)
				SimulationFixture.logic(tx, when, [SimulationFixture.signal_text(tx, "第二条")])
				SimulationFixture.logic(tx, when, [SimulationFixture.signal_text(tx, "不应执行")], [{"type": "actor_faction", "faction": "blue"}])
				var other_item := SimulationFixture.node(tx, &"object")
				tx.set_value(other_item, "position", Vector2i(5, 6))
				SimulationFixture.logic(tx, when, [custom], [{"type": "actor_is", "character": "character_2"}])
				SimulationFixture.logic(tx, when, [custom], [{"type": "actor_carries", "object": other_item}])
				SimulationFixture.logic(tx, [], [custom])
			"logic_destroy":
				var camera := SimulationFixture.node(tx, &"camera")
				tx.set_value(camera, "position", Vector2i(2, 1))
				tx.set_value(camera, "independent_occupy", false)
				tx.set_value(camera, "can_be_destroyed", true)
				tx.set_value(camera, "destroy_quota_cost", 1)
				var item := SimulationFixture.node(tx, &"object")
				tx.set_value(item, "position", Vector2i(2, 1))
				tx.set_value(item, "can_be_destroyed", true)
				tx.set_value(item, "destroy_quota_cost", 1)
				var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(2, 1): true, Vector2i(3, 1): true})
				tx.set_value(wall, "independent_occupy", false)
				tx.set_value(wall, "destroy_quota_cost", 1)
				SimulationFixture.logic(tx, [{"type": "destroyed", "target": camera}, {"type": "destroyed", "target": item}, {"type": "destroyed", "target": wall}], [custom])
			"logic_detection":
				SceneOps.set_unique_value(tx, "character_3", "action_priority", 1)
				tx.set_value("character_2", "faction", "blue")
				for type in [&"camera", &"area", &"detection"]:
					var source := SimulationFixture.node(tx, type)
					var cells := {Vector2i.ONE: true, Vector2i(1, 2): true, Vector2i(1, 3): true}
					if type == &"camera": tx.set_value(source, "detection_action", [{"ticks": 1, "cells": cells}, {"ticks": 1, "cells": {Vector2i(2, 1): true, Vector2i(2, 2): true, Vector2i(2, 3): true}}])
					else: tx.set_value(source, "cells", cells)
					for suffix in ["enter", "exit"]:
						var timing := {"type": ("area_" if type == &"area" else "enemy_") + suffix, "area" if type == &"area" else "detector": source}
						SimulationFixture.logic(tx, [timing, timing], [custom])
			"logic_close":
				for entry in [["character", 1], ["character_2", 2]]:
					tx.set_value(entry[0], "independent_occupy", true)
					tx.set_value(entry[0], "collision_layer", entry[1])
				SceneOps.set_unique_value(tx, "character_2", "action_priority", 1)
				var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(2, 1): true})
				tx.set_value(door, "collision_layer", 3)
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [{"type": "open", "terrain": door}], [], 1)
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 2}], [{"type": "close", "terrain": door}, custom])
				var camera := SimulationFixture.node(tx, &"camera")
				tx.set_value(camera, "position", Vector2i(0, 3))
				tx.set_value(camera, "collision_layer", 3)
			"logic_fps", "logic_capture":
				tx.set_value("map", "interaction_rule", "fps" if scenario == "logic_fps" else "capture")
				tx.set_value("map", "fps_health", 1)
				tx.set_value("character", "faction", "blue")
				for index in positions.size():
					var actor: String = "character" if index == 0 else "character_2"
					var item := SimulationFixture.node(tx, &"object")
					tx.set_value(item, "position", positions[index])
					SimulationFixture.logic(tx, [{"type": "eliminated", "character": ""}, {"type": "eliminated", "character": actor}], [custom], [{"type": "actor_is", "character": actor}, {"type": "actor_carries", "object": item}])
				SimulationFixture.logic(tx, [{"type": "eliminated", "character": ""}], [custom])
				var area := SimulationFixture.node(tx, &"area")
				tx.set_value(area, "cells", {Vector2i.ONE: true, Vector2i(2, 1): true})
				SimulationFixture.logic(tx, [{"type": "area_exit", "area": area}], [custom])
			"logic_every":
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 2}, {"type": "every", "ticks": 3}, {"type": "every", "ticks": 2}], [custom], [], 3)
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 2}], [custom])
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [SimulationFixture.signal_text(tx, "不应执行")], [{"type": "actor_is", "character": "character"}])
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [custom], [{"type": "actor_faction", "faction": "red"}])
				var item := SimulationFixture.node(tx, &"object")
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [custom], [{"type": "actor_carries", "object": item}])
			"logic_nochange":
				var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(2, 1): true})
				tx.set_value(door, "independent_occupy", false)
				SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [{"type": "close", "terrain": door}, {"type": "open", "terrain": door}])
	return SimulationFixture.create(positions, build, [], controllers)

static func trace(scenario: String) -> Array:
	match scenario:
		"logic_pick": return [{"character": "pick"}, {"character": "right"}, {"character": "left"}]
		"logic_destroy": return [{"character": "destroy"}, {"character": "destroy"}, {"character": "destroy"}, {"character": "right"}, {"character": "destroy"}]
		"logic_detection": return [{"character": "right", "character_2": "right", "character_3": "right"}, {"character": "down", "character_2": "down", "character_3": "down"}]
		"logic_close": return [{"character": "right", "character_2": "left"}, {}, {"character": "left", "character_2": "right"}, {}, {}, {}]
		"logic_fps": return [{"character": "pick", "character_2": "pick"}, {"character": "attack", "character_2": "attack"}]
		"logic_capture": return [{"character": "pick", "character_2": "pick"}, {"character_2": "left"}]
		_: return [{}, {}, {}, {}, {}, {}, {}, {}]
