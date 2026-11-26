## K1–K4: frozen pre-optimization algorithms are independent behavioral oracles.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _cell(rng: RandomNumberGenerator, size: Vector2i) -> Vector2i:
	return Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))

func _random_queries() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261126
	var differences: Array[String] = []
	var paths := 0
	var escapes := 0
	for map_index in 1000:
		var size := Vector2i(rng.randi_range(3, 12), rng.randi_range(3, 12))
		var terrain := {}
		var occupants := {}
		for y in size.y:
			for x in size.x:
				if rng.randf() < 0.13: terrain[Vector2i(x, y)] = true
		for index in rng.randi_range(0, 4): occupants[_cell(rng, size)] = true
		var actions: Array = []
		for direction in 4:
			if (map_index % 16) & (1 << direction): actions.append({"name": BehaviorNavigation.MOVES.keys()[direction], "quota": rng.randi_range(1, 10)})
		var nav := BehaviorNavigation.new(size, Vector2i.ZERO, actions, terrain, occupants)
		var version := 0
		var targets: Array[Vector2i] = []
		for index in 24: targets.append(_cell(rng, size))
		for query in 100:
			if query % 17 == 0:
				var cell := _cell(rng, size)
				if terrain.has(cell): terrain.erase(cell)
				else: terrain[cell] = true
				version += 1
			if query % 13 == 0:
				occupants.clear()
				for index in rng.randi_range(0, 4): occupants[_cell(rng, size)] = true
			if query % 7 == 0:
				var reversed := {}
				var keys := occupants.keys()
				keys.reverse()
				for cell: Vector2i in keys: reversed[cell] = true
				occupants = reversed
			var origin := _cell(rng, size)
			nav.update(origin, version, occupants)
			var reference := NavigationReference.new(size, origin, actions, terrain, occupants)
			var target := targets[(query / 8) % targets.size()]
			var actual := nav.path(target)
			var expected := reference.path(target)
			paths += 1
			if actual != expected and differences.size() < 8: differences.append("map=%d query=%d path=%s expected=%s" % [map_index, query, actual, expected])
			if query % 10 == 0:
				var enemies: Array[Vector2i] = [_cell(rng, size), _cell(rng, size)]
				var escape := nav.flee(enemies)
				var old_escape := reference.flee(enemies)
				escapes += 1
				if escape != old_escape and differences.size() < 8: differences.append("map=%d query=%d flee=%s expected=%s" % [map_index, query, escape, old_escape])
		if map_index % 20 == 0: await frames(1)
	check(paths == 100000 and escapes == 10000 and differences.is_empty(), "110000 old/new queries (seed 20261126): " + str(differences))
	print("navigation random queries: paths=", paths, " flee=", escapes, " seed=20261126")

func _runtime_maps() -> void:
	var terrain: Array[Dictionary] = [
		{"id": "a", "properties": {"independent_occupy": true, "collision_layer": 2, "cells": [[3, 2], [3, 3]]}},
		{"id": "b", "properties": {"independent_occupy": true, "collision_layer": 2, "cells": [[3, 2], [3, 4]]}}]
	var differences: Array[String] = []
	for level in ["local", "map", "global"]:
		var props: Dictionary = NodeCodec.encode(NodeTypes.new_node(&"character", "actor", "dynamicEntity")).properties
		props.merge({"position": [2, 2], "actions": SimulationFixture.ACTIONS.duplicate(true), "observation_level": level}, true)
		var tree := BehaviorTemplates.patrol_guard()
		props.route = [{"cell": [5, 2], "wait": 0}, {"cell": [1, 5], "wait": 0}]
		var runtime := BehaviorRuntime.new(Vector2i(7, 7), props, tree, terrain)
		var reference := BehaviorReference.new(Vector2i(7, 7), props, tree, terrain)
		for tick in 60:
			var seen := {"characters": [], "cameras": [], "terrain": []}
			var observation := {"time": tick * 60, "self": {"position": [2 + tick % 3, 2], "carried": [], "last_action": {"action": "wait", "success": tick % 4 != 0}}, "visible_cells": [], "seen": seen, "actions": []}
			for action: Dictionary in props.actions: observation.actions.append({"name": action.name, "enabled": true})
			if tick % 4 != 3:
				observation.visible_cells = [[3, 2], [3, 3], [3, 4]]
				if tick % 4 != 1: seen.terrain.append({"terrain": "a", "cell": [3, 2], "blocked": true})
			if tick % 5 < 3: seen.characters.append({"id": "enemy", "faction": "blue", "position": [5, 2], "blocked": true})
			if level == "global":
				# Overlapping terrain swaps keep the union; only actual union changes invalidate.
				var removed: Array = []
				if tick % 4 == 0: removed = [{"terrain": "a", "cell": [3, 2]}]
				if tick % 4 == 1: removed = [{"terrain": "b", "cell": [3, 2]}]
				if tick % 4 == 2: removed = [{"terrain": "a", "cell": [3, 2]}, {"terrain": "b", "cell": [3, 2]}]
				observation["global"] = {"characters": seen.characters, "cameras": [], "terrain": {"destroyed": [], "open": removed}}
			var actual := runtime.choose(observation)
			var expected := reference.choose(observation)
			if actual != expected or runtime.snapshot() != reference.snapshot(): differences.append("%s tick=%d" % [level, tick])
	check(differences.is_empty(), "Local/map/global persistent runtime matches frozen reference including overlapping terrain: " + str(differences))

func _cache_boundaries() -> void:
	var nav := BehaviorNavigation.new(Vector2i(10, 10), Vector2i.ONE, SimulationFixture.ACTIONS, {}, {})
	var differences: Array = []
	for round_index in 2:
		for index in BehaviorNavigation.MAX_TARGETS + 8:
			var target := Vector2i(index % 10, index / 10)
			var origin := Vector2i((index + round_index) % 10, 9)
			nav.update(origin, 0, {})
			var expected := NavigationReference.new(Vector2i(10, 10), origin, SimulationFixture.ACTIONS, {}, {}).path(target)
			if nav.path(target) != expected: differences.append([round_index, index])
	check(differences.is_empty(), "Target eviction and resuming a table from other origins preserve first shortest moves")

func _fresh_vision(kernel: Simulation, id: String) -> Dictionary:
	var props := kernel.properties(id)
	var blocked: Dictionary[Vector2i, bool] = {}
	for node: Dictionary in kernel.nodes.values():
		if node.type != "terrain" or node.properties.kind.is_empty(): continue
		if CellOccupancy.shared_bits(props.collision_layer, CellOccupancy.occupancy_bits(node.properties.independent_occupy, node.properties.collision_layer)) == 0: continue
		for cell: Vector2i in node.properties.cells: blocked[cell] = true
	return CharacterVision.compute(kernel.size, props.position, props.facing, props.vision_range, props.vision_angle, props.awareness_range, blocked)

func _vision_caches() -> void:
	var doc := SimulationFixture.create([Vector2i.ONE, Vector2i(2, 3)], func(tx: SceneTransaction) -> void:
		for id in ["character", "character_2"]:
			tx.set_value(id, "facing", "right")
			tx.set_value(id, "vision_angle", 360)
			tx.set_value(id, "vision_range", 12)
			tx.set_value(id, "awareness_range", 0)
		tx.set_value("character_2", "collision_layer", 1)
		var wall := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(2, 1): true, Vector2i(3, 1): true})
		tx.set_value(wall, "destroy_quota_cost", 1)
		tx.set_value(wall, "collision_layer", 3)
		var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(4, 1): true})
		tx.set_value(door, "collision_layer", 3)
		SimulationFixture.logic(tx, [], [{"type": "open", "terrain": door}]))
	var kernel := Simulation.new(SceneExport.encode(doc))
	var differences: Array = []
	for stage in 9:
		match stage:
			1: kernel.open_terrain("terrain_2", "", "rule_1")
			2:
				kernel.properties("character_2").position = Vector2i(4, 1)
				kernel.close_terrain("terrain_2", "", "rule_1") # Occupied: no geometry change.
			3:
				kernel.properties("character_2").position = Vector2i(2, 3)
				kernel.close_terrain("terrain_2", "", "rule_1")
			4: SimulationFixture.act(kernel, {"character": "destroy"})
			5:
				kernel.properties("character").position = Vector2i(2, 1)
				SimulationFixture.act(kernel, {"character": "destroy"})
			6: kernel.properties("character_2").collision_layer = 1 << 31
			7: kernel.open_terrain("terrain_2", "", "rule_1")
			8: kernel.open_terrain("terrain_2", "", "rule_1") # Already open.
		for id in kernel.actors:
			for repeat in 2:
				if kernel.vision_cells(id) != _fresh_vision(kernel, id): differences.append([stage, id, repeat])
	check(differences.is_empty(), "Layer-cached vision matches fresh blockers after partial destroy, open, successful/blocked close and layer changes: " + str(differences))
	check(not kernel.properties("terrain").cells.has(Vector2i(2, 1)) and not kernel.properties("terrain").cells.has(Vector2i(3, 1)), "Vision comparison traverses actual terrain destruction")

func _run() -> void:
	await _random_queries()
	_runtime_maps()
	_cache_boundaries()
	_vision_caches()
	finish("Navigation")
