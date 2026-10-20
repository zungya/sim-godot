## Exercise stateful nodes against Godot's actual BehaviorRuntime, using valid observations.
class_name PysimBehaviorOracles extends RefCounted

static func cases() -> Array:
	var result: Array = []
	for kind: String in BehaviorTreeData.PARAMETERS:
		for level: String in ["local", "map", "global"]:
			for mode: String in ["loop", "pingpong"]:
				var root := _node(kind)
				result.append(_trace(kind + "/" + level + "/" + mode, root, level, mode))
	for level: String in ["local", "map", "global"]:
		result.append(_trace("timeout_boundary/" + level, {"type": "selector", "children": [
			{"type": "timeout", "ticks": 2, "children": [{"type": "wait", "ticks": 4}]},
			{"type": "act", "action": "right"}]}, level, "loop"))
		result.append(_trace("interruption/" + level, {"type": "selector", "children": [
			{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 1}, {"type": "act", "action": "up"}]},
			{"type": "sequence", "children": [{"type": "wait", "ticks": 2}, {"type": "act", "action": "right"}]}]}, level, "pingpong"))
		result.append(_trace("forget_retry/" + level, {"type": "selector", "children": [
			{"type": "sequence", "children": [{"type": "cooldown", "ticks": 5, "children": [{"type": "forget", "key": "last_enemy"}]}, {"type": "act", "action": "pick"}]},
			{"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "act", "action": "up"}]}]}, level, "loop"))
	for template: String in BehaviorTemplates.all():
		result.append(_trace(template, BehaviorTemplates.all()[template], "global", "pingpong"))
	return result

static func _node(kind: String) -> Dictionary:
	var node := {"type": kind}
	for field: String in BehaviorTreeData.PARAMETERS[kind]:
		match field:
			"ticks": node[field] = 2
			"max_distance": node[field] = 1
			"key": node[field] = "last_enemy"
			"action": node[field] = "pick"
			"target": node[field] = "last_enemy"
	if kind in BehaviorTreeData.BRANCHES:
		node["children"] = [{"type": "act", "action": "right"}]
		if kind == "selector": node.children.push_front({"type": "at", "target": "cell", "cell": Vector2i.ZERO})
		if kind == "sequence": node.children.push_front({"type": "wait", "ticks": 1})
		if kind == "timeout": node.children = [{"type": "wait", "ticks": 4}]
	return node

static func _trace(name: String, root: Dictionary, level: String, mode: String) -> Dictionary:
	root = BehaviorTreeData.ordered(root, true)
	var props: Dictionary = NodeCodec.encode(NodeTypes.new_node(&"character", "actor", "dynamicEntity")).properties
	props.position = [2, 2]
	props.actions = SimulationFixture.ACTIONS.duplicate(true)
	props.observation_level = level
	props.route_mode = mode
	props.route = [{"cell": [2, 2], "wait": 0}, {"cell": [3, 2], "wait": 2}, {"cell": [4, 2], "wait": 0}]
	var terrain: Array[Dictionary] = [{"id": "wall", "properties": {"independent_occupy": true, "collision_layer": 2, "cells": [[3, 2], [3, 3]]}}]
	var runtime := BehaviorRuntime.new(Vector2i(7, 7), props, root, terrain)
	var observation := {"time": 0, "self": {"position": [2, 2], "carried": [], "last_action": {}},
		"visible_cells": [], "seen": {"characters": [], "cameras": [], "terrain": []}, "actions": []}
	for action: Dictionary in props.actions: observation.actions.append({"name": action.name, "enabled": true})
	if level == "global": observation["global"] = {"characters": [], "cameras": [], "terrain": {"destroyed": [], "open": []}}
	var steps: Array = []
	for index in 20:
		observation.time = [0, 12, 59, 60, 119, 120, 180, 240, 299, 300, 360, 420, 480, 540, 600, 660, 720, 780, 840, 900][index]
		observation.self.position = [[2, 2], [3, 2], [4, 2], [2, 3]][(index / 3) % 4]
		observation.self.carried = ["item"] if index % 4 == 2 else []
		var enemies: Array = [{"id": "enemy", "faction": "blue", "position": [3, 2], "blocked": true}, {"id": "enemy_2", "faction": "blue", "position": [1, 2], "blocked": true}] if index % 6 in [1, 2, 3] or name.begins_with("forget_retry") else []
		var sensed: Dictionary = observation.global if level == "global" else observation.seen
		sensed.characters = enemies
		sensed.cameras = [{"id": "camera", "position": [2, 1], "blocked": true}] if index % 4 == 1 else []
		observation.visible_cells = [[3, 2]] if index % 4 in [1, 2] else []
		observation.seen.terrain = [{"terrain": "wall", "cell": [3, 2], "blocked": true}] if index % 4 == 1 else []
		if level == "global":
			observation.global.terrain.open = [{"terrain": "wall", "cell": [3, 2]}] if index >= 5 else []
			observation.global.terrain.destroyed = [{"terrain": "wall", "cell": [3, 3]}] if index >= 8 else []
		for action: Dictionary in observation.actions: action.enabled = action.name != "pick" or index % 4 == 0
		if name.begins_with("forget_retry"):
			for action: Dictionary in observation.actions:
				if action.name == "pick": action.enabled = false
		var input := observation.duplicate(true)
		var action := runtime.choose(observation)
		var snapshot := runtime.snapshot()
		var memory := {}
		for key: String in snapshot.memory:
			var cell: Vector2i = snapshot.memory[key]
			memory[key] = [cell.x, cell.y]
		steps.append({"observation": input, "expected": {"action": action, "state": {"path": snapshot.path, "memory": memory}}})
		observation.self.last_action = {"action": action, "success": index % 5 != 2}
	return {"name": name, "size": [7, 7], "properties": props, "tree": root, "terrain": terrain, "steps": steps}
