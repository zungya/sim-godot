## Deterministic in-memory Analyse cases, exhaustive routes and a real-kernel oracle.
class_name AnalysisFixture extends RefCounted

static func rule(node_type: String, target: String, type: String, pd: float) -> Dictionary:
	return {"node_type": node_type, "target": target, "type": type, "pd": pd}

static func document(columns: int, rows: int, build: Callable = func(_tx: SceneTransaction) -> void: pass) -> SceneDocument:
	var doc := SceneDocument.create("Analysis", SimulationFixture.ASSET, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, columns, rows)
	var tx := SceneTransaction.new(doc, "Analysis fixture")
	var actor := SimulationFixture.node(tx, &"character")
	tx.set_value(actor, "position", Vector2i.ZERO)
	tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
	build.call(tx)
	assert(tx.validate().is_empty(), str(tx.validate().map(func(issue: Diagnostic) -> String: return issue.field + ": " + issue.message)))
	tx.commit().apply(doc)
	return doc

static func labelled(result: Dictionary, label: String) -> Dictionary:
	for path: Dictionary in result.paths:
		if label in path.labels: return path
	return {}

static func random_scene(rng: RandomNumberGenerator, columns: int, rows: int, wall_rate: float) -> Dictionary:
	var start := Vector2i(0, 0)
	var goal := Vector2i(columns - 1, rows - 1)
	var wall_a := {}
	var wall_b := {}
	var door := {}
	var soil := {}
	var open_cells: Array[Vector2i] = []
	for y in rows:
		for x in columns:
			var cell := Vector2i(x, y)
			if rng.randf() < 0.3: soil[cell] = true
			if cell == start or cell == goal: continue
			var roll := rng.randf()
			if roll < wall_rate * 0.6: wall_a[cell] = true
			elif roll < wall_rate * 0.8: wall_b[cell] = true
			elif roll < wall_rate: door[cell] = true
			else: open_cells.append(cell)
	var doc := SceneDocument.create("Probe", SimulationFixture.ASSET, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, columns, rows)
	var tx := SceneTransaction.new(doc, "probe")
	# Destroyable ground listed first: the kernel must remove it before the wall on the same cell.
	if not soil.is_empty():
		var ground := SimulationFixture.terrain(tx, "ground_preset", soil)
		tx.set_value(ground, "can_be_destroyed", rng.randf() < 0.5)
		tx.set_value(ground, "destroy_quota_cost", rng.randi_range(1, 2))
	var first_wall := ""
	if not wall_a.is_empty():
		first_wall = SimulationFixture.terrain(tx, "wall_preset", wall_a)
		tx.set_value(first_wall, "destroy_quota_cost", rng.randi_range(1, 5))
	if not wall_b.is_empty():
		var solid := SimulationFixture.terrain(tx, "wall_preset", wall_b)
		tx.set_value(solid, "can_be_destroyed", false)
	if not door.is_empty():
		var entrance := SimulationFixture.terrain(tx, "entrance_preset", door)
		tx.set_value(entrance, "destroy_quota_cost", rng.randi_range(1, 4))
	var intruder := SimulationFixture.node(tx, &"character")
	tx.set_value(intruder, "position", start)
	tx.set_value(intruder, "quota", rng.randi_range(1, 5))
	tx.set_value(intruder, "facing", AnalysisGraph.NAMES[rng.randi_range(0, 3)])
	var actions: Array = []
	for name in AnalysisGraph.NAMES: actions.append({"name": name, "quota": rng.randi_range(1, 3)})
	actions.append({"name": "wait", "quota": 1})
	if rng.randf() < 0.9: actions.append({"name": "destroy"})
	actions.append({"name": "jump"})
	tx.set_value(intruder, "actions", actions)
	var solid_cells: Array = wall_a.keys() + wall_b.keys() + door.keys()
	for index in range(solid_cells.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held: Variant = solid_cells[index]
		solid_cells[index] = solid_cells[other]
		solid_cells[other] = held
	for index in mini(3, solid_cells.size()):
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "position", solid_cells[index])
		tx.set_value(item, "can_be_destroyed", rng.randf() < 0.6)
		tx.set_value(item, "destroy_quota_cost", rng.randi_range(1, 3))
	for index in range(3, mini(6, solid_cells.size())):
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", solid_cells[index])
		tx.set_value(camera, "can_be_destroyed", rng.randf() < 0.6)
		tx.set_value(camera, "destroy_quota_cost", rng.randi_range(1, 3))
	if not open_cells.is_empty():
		var barrier := SimulationFixture.node(tx, &"camera")
		tx.set_value(barrier, "position", open_cells[rng.randi_range(0, open_cells.size() - 1)])
		tx.set_value(barrier, "collision_layer", 2)
		tx.set_value(barrier, "can_be_destroyed", rng.randf() < 0.7)
		tx.set_value(barrier, "destroy_quota_cost", rng.randi_range(1, 3))
	var areas: Array[String] = []
	for index in rng.randi_range(2, 5):
		var area := SimulationFixture.node(tx, &"area")
		var a := Vector2i(rng.randi_range(0, columns - 1), rng.randi_range(0, rows - 1))
		var b := a + Vector2i(rng.randi_range(0, mini(columns, 6) - 1), rng.randi_range(0, mini(rows, 6) - 1))
		var cells := {}
		for y in range(a.y, mini(rows, b.y + 1)):
			for x in range(a.x, mini(columns, b.x + 1)): cells[Vector2i(x, y)] = true
		tx.set_value(area, "cells", cells)
		areas.append(area)
	for index in rng.randi_range(0, 2):
		var id := SimulationFixture.node(tx, &"jump")
		tx.set_value(id, "start", Vector2i(rng.randi_range(0, columns - 1), rng.randi_range(0, rows - 1)))
		tx.set_value(id, "end", Vector2i(rng.randi_range(0, columns - 1), rng.randi_range(0, rows - 1)))
		tx.set_value(id, "quota_cost", rng.randi_range(1, 3))
	var errors := tx.validate()
	assert(errors.is_empty(), str(errors.map(func(issue: Diagnostic) -> String: return issue.message)))
	tx.commit().apply(doc)
	var values := [0.0, 0.2, 0.5, 0.7, 0.9, 1.0]
	var rules: Array = []
	for kind in ["wall_preset", "entrance_preset", "ground_preset"]:
		rules.append(rule("terrain", "kind:" + kind, "destroy", values[rng.randi_range(0, 5)]))
	for kind in ["wall_preset", "entrance_preset", "ground_preset", "floor_preset"]:
		rules.append(rule("terrain", "kind:" + kind, "pass", values[rng.randi_range(0, 5)]))
	rules.append(rule("object", "all", "destroy", values[rng.randi_range(0, 5)]))
	if not first_wall.is_empty(): rules.append(rule("terrain", "node:" + first_wall, "destroy", values[rng.randi_range(0, 5)]))
	for area in areas:
		rules.append(rule("area", "node:" + area, "enter", values[rng.randi_range(0, 5)]))
		rules.append(rule("area", "node:" + area, "pass", values[rng.randi_range(0, 5)]))
	# Detection shares geometry with areas, but also checks hostile faction.
	var extra := SceneTransaction.new(doc, "Detection fixtures")
	for index in areas.size():
		var detection := SimulationFixture.node(extra, &"detection")
		extra.set_value(detection, "cells", doc.node(areas[index]).props.cells)
		extra.set_value(detection, "faction", "blue" if index % 2 == 0 else "red")
		rules.append(rule("detection", "node:" + detection, "enter", values[rng.randi_range(0, 5)]))
		rules.append(rule("detection", "node:" + detection, "pass", values[rng.randi_range(0, 5)]))
	assert(extra.validate().is_empty())
	extra.commit().apply(doc)
	return {"document": doc, "scene": SceneExport.encode(doc), "intruder": intruder, "start": start, "goal": goal, "rules": rules}

static func all_paths(graph: AnalysisGraph, goal: int, current: int, steps: Array, seen: Dictionary, response: int, truth: Dictionary) -> void:
	if current == goal:
		var path := AnalysisPath.measure(AnalysisPath.execute(graph, 0, steps), response)
		truth.paths += 1
		truth.time = mini(truth.time, path.time)
		truth.pd = minf(truth.pd, path.pd)
		truth.pi = minf(truth.pi, path.pi)
		truth.selected = minf(truth.selected, path.risk + 0.1 * path.ticks)
		return
	var choices: Array = []
	for direction in 4:
		if graph.moves[direction] == 0: continue
		var next := graph.front(current, direction)
		if next < 0 or (graph.blocked.has(next) and not graph.breach.has(next)): continue
		choices.append([next, direction])
	if graph.jumps.has(current) and not graph.blocked.has(graph.jumps[current][0]): choices.append([graph.jumps[current][0], AnalysisGraph.JUMP])
	for choice: Array in choices:
		if seen.has(choice[0]): continue
		seen[choice[0]] = true
		steps.append(choice)
		all_paths(graph, goal, choice[0], steps, seen, response, truth)
		steps.pop_back()
		seen.erase(choice[0])

## Read actual positions, remaining terrain cells and destruction records, without using the action graph.
static func kernel_replay(document: SceneDocument, intruder: String, path: Dictionary, rules: Array) -> Dictionary:
	var kernel := Simulation.new(SceneExport.encode(document), PackedStringArray(["directInput"]))
	var before: Vector2i = kernel.properties(intruder).position
	var observed: Array = []
	var registry := AnalysisRules.new()
	observe_entry(document, kernel, intruder, null, before, rules, registry, observed)
	var successful := true
	var targets: Array = []
	for action: Dictionary in path.actions:
		if not kernel.submit(intruder, action.name): return {"ok": false}
		kernel.advance_to(kernel.time + 100000000)
		var record := kernel.last_action(intruder)
		successful = successful and kernel.time == action.time
		var after: Vector2i = kernel.properties(intruder).position
		successful = successful and after == action.to
		if action.name == "destroy":
			successful = successful and record.success and record.target == action.source
			targets.append(record.target)
			var node := document.node(record.target)
			for index: int in registry.resolve(node, rules):
				if rules[index].type == "destroy": observed.append([index, record.target, kernel.time])
		elif after != before:
			observe_entry(document, kernel, intruder, before, after, rules, registry, observed)
		before = after
	var expected: Array = []
	for event: Dictionary in path.events: expected.append([event.rule, event.source, event.time])
	var order := func(a: Array, b: Array) -> bool:
		return a[2] < b[2] or (a[2] == b[2] and (a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])))
	observed.sort_custom(order)
	expected.sort_custom(order)
	return {"ok": successful and kernel.time == path.time and before == path.cells[-1] and observed == expected,
		"time": kernel.time, "observed": observed, "expected": expected, "targets": targets}

static func observe_entry(document: SceneDocument, kernel: Simulation, intruder: String, before: Variant, after: Vector2i, rules: Array, registry: AnalysisRules, observed: Array) -> void:
	for id in document.ids():
		var node := document.node(id)
		if node.type not in [&"terrain", &"area", &"detection"]: continue
		if node.type == &"terrain" and node.props.kind.is_empty(): continue
		if node.type == &"detection" and node.props.faction == document.node(intruder).props.faction: continue
		var cells: Dictionary = kernel.properties(id).cells
		if not cells.has(after): continue
		for index: int in registry.resolve(node, rules):
			var type: String = rules[index].type
			if type == "pass" or (type == "enter" and (before == null or not cells.has(before))):
				observed.append([index, id, kernel.time])
