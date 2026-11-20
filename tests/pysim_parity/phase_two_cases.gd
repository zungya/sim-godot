## Validated geometry, controllers and rule fixtures for Python phase 2 parity.
class_name PysimPhaseTwoCases extends RefCounted

const FIXED := ["mutual_fps", "capture_many", "runner_into_catcher", "drop_pick", "drop_destroy", "auto_fraction", "locked_hidden", "attack_missing", "jump_capture", "equal_target", "first_fatal", "capture_priority", "capture_blocked", "behavior_memory", "behavior_patrol", "runner_into_catchers", "fps_detection_order"]

static func create(asset: String, seed: int, scenario: String) -> SceneDocument:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 29417
	var side := rng.randi_range(8, 14) if scenario == "random" else 8
	var doc := SceneDocument.create("阶段2-%d 中文😀" % seed, asset, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, side, side)
	doc.uid = "00000000-0000-4000-8000-%012x" % (seed + 100001)
	var tx := SceneTransaction.new(doc, "Phase 2 parity %d" % seed)
	if scenario == "random": _random(tx, rng, seed, side)
	else: _fixed(tx, scenario)
	var issues := tx.validate()
	assert(issues.is_empty(), str(issues.map(func(d: Diagnostic) -> String: return d.code + ":" + d.message)))
	tx.commit().apply(doc)
	return doc

static func _cell(rng: RandomNumberGenerator, side: int) -> Vector2i:
	return Vector2i(rng.randi_range(0, side - 1), rng.randi_range(0, side - 1))

static func _free(rng: RandomNumberGenerator, side: int, used: Dictionary) -> Vector2i:
	var cell := _cell(rng, side)
	while used.has(cell): cell = _cell(rng, side)
	used[cell] = true
	return cell

static func _cells(rng: RandomNumberGenerator, side: int, count: int) -> Dictionary:
	var cells := {}
	for index in count: cells[_cell(rng, side)] = true
	return cells

static func _actor(tx: SceneTransaction, position: Vector2i, faction: String, controller := "formatInput", quota := 1) -> String:
	var id := SimulationFixture.node(tx, &"character")
	tx.set_value(id, "position", position)
	tx.set_value(id, "faction", faction)
	tx.set_value(id, "actions", SimulationFixture.ACTIONS)
	tx.set_value(id, "independent_occupy", false)
	tx.set_value(id, "vision_angle", 360)
	tx.set_value(id, "vision_range", 20)
	tx.set_value(id, "awareness_range", 0)
	tx.set_value(id, "observation_level", "global")
	tx.set_value(id, "quota", quota)
	if controller == "behaviorTree":
		var tree := _tree(tx, {"type": "act", "action": "attack"})
		tx.set_value(id, "behavior", tree)
	tx.set_value(id, "controller", controller)
	return id

static func _tree(tx: SceneTransaction, root: Dictionary) -> String:
	var id := SimulationFixture.node(tx, &"behaviorTree")
	tx.set_value(id, "root", root)
	return id

static func _random_tree(rng: RandomNumberGenerator, side: int, depth := 0) -> Dictionary:
	var kinds := BehaviorTreeData.PARAMETERS.keys()
	kinds.erase("wander") # Wander cases are assigned explicitly, leaving the older random stream intact.
	if depth >= 3: kinds = kinds.filter(func(kind: String) -> bool: return kind not in BehaviorTreeData.BRANCHES)
	var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
	var node := {"type": kind}
	for parameter: String in BehaviorTreeData.PARAMETERS[kind]:
		match parameter:
			"ticks": node[parameter] = rng.randi_range(1, 4)
			"max_distance": node[parameter] = rng.randi_range(0, 7)
			"key": node[parameter] = "last_enemy"
			"target":
				node[parameter] = ["home", "cell", "last_enemy"][rng.randi_range(0, 2)]
				if node.target == "cell": node["cell"] = _cell(rng, side)
			"action": node[parameter] = (PropertySpec.ACTION_NAMES + ["attack"])[rng.randi_range(0, 8)]
	if kind in BehaviorTreeData.BRANCHES:
		node["children"] = []
		for index in rng.randi_range(0, 3 if kind in ["selector", "sequence"] else 1): node.children.append(_random_tree(rng, side, depth + 1))
	return node

static func _random(tx: SceneTransaction, rng: RandomNumberGenerator, seed: int, side: int) -> void:
	var rule: String = ["none", "capture", "fps"][seed % 3]
	tx.set_value("map", "interaction_rule", rule)
	tx.set_value("map", "capture_catcher", "red" if (seed / 3) % 2 == 0 else "blue")
	tx.set_value("map", "fps_health", rng.randi_range(1, 8))
	tx.set_value("map", "fps_attack_quota", rng.randi_range(1, 4))
	tx.set_value("map", "fps_attack_damage", rng.randi_range(1, 4))
	tx.set_value("grid", "cell_m", [0.1, 1.0 / 3.0, 1e-15, 1e15][seed % 4])
	var trees: Array[String] = []
	var templates := BehaviorTemplates.all()
	for label in ["巡逻", "巡逻守卫", "定点守卫", "逃跑者"]: trees.append(_tree(tx, templates[label]))
	trees.append(_tree(tx, _random_tree(rng, side)))
	var combat_tree := _tree(tx, {"type": "selector", "children": [{"type": "act", "action": "attack"}, {"type": "chase"}, {"type": "patrol"}]}) if rule == "fps" else ""
	var used := {}
	var actors: Array[String] = []
	for index in rng.randi_range(3, 7):
		var actor := _actor(tx, _free(rng, side, used), "red" if index % 2 == 0 else "blue", "formatInput", (seed + index) % 5 + 1)
		actors.append(actor)
		tx.set_value(actor, "controller", "formatInput" if index == 0 else ["behaviorTree", "behaviorTree", "directInput", "formatInput"][0 if index == 1 else rng.randi_range(0, 3)])
		if seed % 4 == 2 and index < 2: tx.set_value(actor, "faction_sharing", true)
		tx.set_value(actor, "behavior", trees[(seed / 3 + index) % trees.size()])
		if rule == "fps" and index == 1 and (seed / 3) % 2 == 0: tx.set_value(actor, "behavior", combat_tree)
		tx.set_value(actor, "observation_level", ["local", "map", "global"][(seed / 15 + index) % 3])
		tx.set_value(actor, "independent_occupy", rng.randf() < 0.7)
		tx.set_value(actor, "collision_layer", [2, 1 << 31, 4294967295][rng.randi_range(0, 2)])
		tx.set_value(actor, "facing", ["up", "down", "left", "right"][rng.randi_range(0, 3)])
		tx.set_value(actor, "vision_range", rng.randi_range(1, 12))
		tx.set_value(actor, "vision_angle", [45, 90, 180, 270, 360][rng.randi_range(0, 4)])
		tx.set_value(actor, "awareness_range", rng.randi_range(0, 3))
		var actions := SimulationFixture.ACTIONS.duplicate(true)
		if seed % 4 == 0: actions = actions.filter(func(a: Dictionary) -> bool: return a.name != "up")
		for action: Dictionary in actions:
			if action.has("quota"): action.quota = rng.randi_range(1, 3)
		tx.set_value(actor, "actions", actions)
		var route: Array = []
		for index_point in rng.randi_range(0, 5): route.append({"cell": _cell(rng, side), "wait": rng.randi_range(0, 3)})
		tx.set_value(actor, "route", route)
		tx.set_value(actor, "route_mode", "loop" if (seed + index) % 2 == 0 else "pingpong")
	# Deliberately separate document and scheduling order.
	for actor in actors: SceneOps.set_unique_value(tx, actor, "action_priority", rng.randi_range(1, actors.size()))
	var open_actions: Array = []
	var signal_event := SimulationFixture.signal_text(tx, JsonControlFixture.text())
	var trigger := SimulationFixture.logic(tx, [], [signal_event])
	for index in rng.randi_range(3, 5):
		var cells := {}
		for cell_index in rng.randi_range(1, 6): cells[_free(rng, side, used)] = true
		var terrain := SimulationFixture.terrain(tx, ["entrance_preset", "wall_preset", "ground_preset"][index % 3], cells)
		if index % 3 == 0: open_actions.append({"type": "open", "terrain": terrain})
		tx.set_value(terrain, "can_be_destroyed", true)
		tx.set_value(terrain, "destroy_quota_cost", rng.randi_range(1, 3))
		SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": terrain})
		if index % 3 == 2: tx.set_value(terrain, "independent_occupy", false)
	tx.set_value(trigger, "actions", [signal_event] + open_actions)
	var unloaded := SimulationFixture.terrain(tx, "wall_preset", _cells(rng, side, 3))
	SceneOps.set_terrain_kind(tx, unloaded, "")
	for index in rng.randi_range(0, 3):
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", _free(rng, side, used))
		tx.set_value(camera, "can_be_destroyed", true)
		SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": camera})
		SimulationFixture.listen(tx, trigger, {"type": "enemy_enter", "detector": camera})
		SimulationFixture.listen(tx, trigger, {"type": "enemy_exit", "detector": camera})
		var frames: Array = []
		for frame_index in rng.randi_range(1, 4): frames.append({"ticks": rng.randi_range(1, 3), "cells": _cells(rng, side, rng.randi_range(0, 8))})
		tx.set_value(camera, "detection_action", frames)
	for index in rng.randi_range(0, 6):
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "position", tx.preview().node(actors[index % actors.size()]).props.position if rng.randf() < 0.5 else _cell(rng, side))
		tx.set_value(item, "can_be_picked", rng.randf() < 0.65)
		tx.set_value(item, "can_be_destroyed", true)
		SimulationFixture.listen(tx, trigger, {"type": "picked_up", "object": item})
		SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": item})
	for index in rng.randi_range(0, 2):
		var detector := SimulationFixture.node(tx, &"detection")
		tx.set_value(detector, "cells", _cells(rng, side, rng.randi_range(0, 10)))
		SimulationFixture.listen(tx, trigger, {"type": "enemy_enter", "detector": detector})
		SimulationFixture.listen(tx, trigger, {"type": "enemy_exit", "detector": detector})
	for index in rng.randi_range(0, 3):
		var jump := SimulationFixture.node(tx, &"jump")
		tx.set_value(jump, "start", tx.preview().node(actors[index % actors.size()]).props.position)
		tx.set_value(jump, "end", _cell(rng, side))
		tx.set_value(jump, "quota_cost", rng.randi_range(1, 3))
	var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
	tx.set_value(timer, "when", [{"type": "every", "ticks": rng.randi_range(1, 4)}])
	tx.set_value(timer, "actions", open_actions + [signal_event])
	var area := SimulationFixture.node(tx, &"area")
	tx.set_value(area, "cells", _cells(rng, side, 5))
	tx.set_value(area, "collision_mask", 4294967295)
	if seed % 4 == 1:
		var wanderer := actors[1]
		var origin: Vector2i = tx.preview().node(wanderer).props.position
		var cells := {}
		for y in range(maxi(0, origin.y - 2), mini(side, origin.y + 3)):
			for x in range(maxi(0, origin.x - 2), mini(side, origin.x + 3)):
				cells[Vector2i(x, y)] = true
		tx.set_value(area, "cells", cells)
		tx.set_value(wanderer, "wander_area", area)
		tx.set_value(wanderer, "wander_inertia", [0, 65, 100][(seed / 4) % 3])
		var tree := _tree(tx, templates["游走" if seed % 8 == 1 else "游走守卫"])
		tx.set_value(wanderer, "behavior", tree)

static func _fixed(tx: SceneTransaction, scenario: String) -> void:
	var capture := scenario in ["capture_many", "runner_into_catcher", "runner_into_catchers", "drop_pick", "drop_destroy", "jump_capture", "capture_priority", "capture_blocked"]
	tx.set_value("map", "interaction_rule", "capture" if capture else "none" if scenario.begins_with("behavior_") else "fps")
	tx.set_value("map", "fps_health", 1 if scenario in ["mutual_fps", "fps_detection_order", "auto_fraction", "attack_missing", "first_fatal"] else 4)
	tx.set_value("map", "fps_attack_quota", 2 if scenario in ["locked_hidden", "attack_missing"] else 1)
	var a := _actor(tx, Vector2i.ONE, "red")
	var b := _actor(tx, Vector2i(2, 1), "blue")
	match scenario:
		"runner_into_catchers":
			tx.set_value(a, "faction", "blue")
			tx.set_value(b, "faction", "red")
			tx.set_value(b, "controller", "directInput")
			var other := _actor(tx, Vector2i(2, 1), "red", "directInput")
			SceneOps.set_unique_value(tx, other, "action_priority", 1)
		"fps_detection_order":
			for actor: String in [a, b]:
				var item := SimulationFixture.node(tx, &"object")
				tx.set_value(item, "position", tx.preview().node(actor).props.position)
			var event := SimulationFixture.signal_text(tx, "统一退出😀")
			var trigger := SimulationFixture.logic(tx, [], [event])
			var detector := SimulationFixture.node(tx, &"detection")
			# The first eliminated actor must already be inside enemy detection.
			tx.set_value(detector, "faction", "blue")
			tx.set_value(detector, "cells", {Vector2i.ONE: true})
			SimulationFixture.listen(tx, trigger, {"type": "enemy_exit", "detector": detector})
		"capture_many":
			_actor(tx, Vector2i(2, 1), "blue")
			_actor(tx, Vector2i(7, 7), "blue")
		"runner_into_catcher":
			tx.set_value(a, "faction", "blue")
			tx.set_value(b, "faction", "red")
			tx.set_value(b, "controller", "directInput")
			tx.set_value(a, "independent_occupy", true)
			tx.set_value(b, "independent_occupy", true)
		"drop_pick", "drop_destroy":
			tx.set_value(a, "faction", "blue")
			tx.set_value(b, "faction", "red")
			var spare := _actor(tx, Vector2i(0, 1), "blue")
			tx.set_value(spare, "facing", "right")
			var event := SimulationFixture.signal_text(tx, "重拾触发😀")
			var trigger := SimulationFixture.logic(tx, [], [event])
			var item := SimulationFixture.node(tx, &"object")
			tx.set_value(item, "position", Vector2i.ONE)
			tx.set_value(item, "can_be_destroyed", true)
			tx.set_value(item, "destroy_quota_cost", 1)
			SimulationFixture.listen(tx, trigger, {"type": "picked_up", "object": item})
			SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": item})
			var detector := SimulationFixture.node(tx, &"detection")
			tx.set_value(detector, "faction", "red")
			tx.set_value(detector, "cells", {Vector2i.ONE: true})
		"auto_fraction":
			tx.set_value(a, "faction", "blue")
			tx.set_value(a, "quota", 4)
			tx.set_value(b, "faction", "red")
			tx.set_value(b, "quota", 5)
			var tree := _tree(tx, {"type": "act", "action": "attack"})
			tx.set_value(b, "behavior", tree)
			tx.set_value(b, "controller", "behaviorTree")
			_actor(tx, Vector2i(5, 5), "red", "directInput", 5)
		"locked_hidden":
			tx.set_value(a, "facing", "right")
			tx.set_value(a, "vision_angle", 90)
			tx.set_value(b, "quota", 5)
			_actor(tx, Vector2i(7, 7), "red")
		"attack_missing": _actor(tx, Vector2i(3, 1), "red", "formatInput", 5)
		"jump_capture":
			tx.set_value(a, "quota", 3)
			tx.set_value(a, "independent_occupy", true)
			tx.set_value(b, "position", Vector2i(5, 5))
			tx.set_value(b, "independent_occupy", true)
			tx.set_value(b, "controller", "directInput")
			_actor(tx, Vector2i(7, 7), "blue")
			var jump := SimulationFixture.node(tx, &"jump")
			tx.set_value(jump, "start", Vector2i.ONE)
			tx.set_value(jump, "end", Vector2i(5, 5))
			tx.set_value(jump, "quota_cost", 1)
		"equal_target", "first_fatal":
			tx.set_value(a, "position", Vector2i(3, 3))
			tx.set_value(b, "position", Vector2i(4, 3))
			_actor(tx, Vector2i(2, 3), "blue")
			SceneOps.set_unique_value(tx, b, "action_priority", 3)
		"capture_priority": SceneOps.set_unique_value(tx, a, "action_priority", 2)
		"capture_blocked":
			tx.set_value(a, "independent_occupy", true)
			tx.set_value(b, "independent_occupy", true)
		"behavior_memory", "behavior_patrol":
			var tree := _tree(tx, BehaviorTemplates.patrol_guard() if scenario == "behavior_memory" else {"type": "patrol"})
			tx.set_value(b, "behavior", tree)
			tx.set_value(b, "controller", "behaviorTree")
			tx.set_value(b, "route", [{"cell": Vector2i(2, 1), "wait": 1}, {"cell": Vector2i(4, 1), "wait": 0}, {"cell": Vector2i(4, 3), "wait": 2}])
			tx.set_value(b, "route_mode", "pingpong")
			tx.set_value(b, "observation_level", "map")
			tx.set_value(b, "vision_range", 2)
			tx.set_value(b, "facing", "left")
			if scenario == "behavior_memory": tx.set_value(a, "quota", 5)
			SimulationFixture.terrain(tx, "wall_preset", {Vector2i(3, 2): true})
