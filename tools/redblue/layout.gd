## Seeded spatial tasks, nearby defenders and statically feasible detector avoidance.
class_name RedblueLayout extends RefCounted

const TIERS := {
	"easy": {"side": 12, "guards": 1, "cameras": 1, "detectors": 0, "density": 0.10, "vision": 3, "limit_ticks": 60, "observation": "map", "path_min": 10, "path_max": 28, "min_separation": 4, "detour_buckets": 2},
	"medium": {"side": 16, "guards": 2, "cameras": 2, "detectors": 1, "density": 0.16, "vision": 4, "limit_ticks": 100, "observation": "map", "path_min": 14, "path_max": 44, "min_separation": 5, "detour_buckets": 4},
	"hard": {"side": 20, "guards": 3, "cameras": 3, "detectors": 2, "density": 0.20, "vision": 5, "limit_ticks": 160, "observation": "map", "path_min": 18, "path_max": 60, "min_separation": 6, "detour_buckets": 6}}
const DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func path(side: int, blocked: Dictionary, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	if start in blocked or goal in blocked: return []
	var previous := _previous(side, blocked, start, goal)
	if goal not in previous: return []
	var result: Array[Vector2i] = [goal]
	while result[-1] != start: result.append(previous[result[-1]])
	result.reverse()
	return result

static func _previous(side: int, blocked: Dictionary, start: Vector2i, goal := Vector2i(-1, -1)) -> Dictionary:
	var previous := {start: start}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size() and goal not in previous:
		var cell := queue[cursor]
		cursor += 1
		for direction: Vector2i in DIRECTIONS:
			var next := cell + direction
			if next.x < 0 or next.y < 0 or next.x >= side or next.y >= side or next in blocked or next in previous: continue
			previous[next] = cell
			queue.append(next)
	return previous

static func choose(rng: RandomNumberGenerator, cells: Array[Vector2i]) -> Vector2i:
	return cells[rng.randi_range(0, cells.size() - 1)]

static func loop_route(layout: Dictionary, center: Vector2i, rng: RandomNumberGenerator) -> Array:
	# All cells returned by the breadth-first search are reachable. Take the closest
	# eight (or fewer), then sample one waypoint from each quarter of the angular order.
	var nearby: Array = _previous(layout.side, layout.walls, center).keys().slice(1, 9)
	assert(nearby.size() >= 4)
	nearby.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var first := Vector2(a - center).angle()
		var second := Vector2(b - center).angle()
		return first < second if first != second else a.distance_squared_to(center) < b.distance_squared_to(center))
	var route: Array = []
	for index in 4:
		var first := index * nearby.size() / 4
		var last := (index + 1) * nearby.size() / 4 - 1
		route.append({"cell": nearby[rng.randi_range(first, last)], "wait": 0})
	return route

static func wander_cells(layout: Dictionary, spawn: Vector2i, center: Vector2i, radius: int, rng: RandomNumberGenerator) -> Dictionary:
	var area := {}
	var discovered := {spawn: true}
	var frontier: Array[Vector2i] = [spawn]
	var limit := rng.randi_range(7, 10)
	while not frontier.is_empty() and area.size() < limit:
		var cell: Vector2i = frontier.pop_at(rng.randi_range(0, frontier.size() - 1))
		area[cell] = true
		for direction: Vector2i in DIRECTIONS:
			var next := cell + direction
			if next in discovered or next in layout.walls or manhattan(next, center) > radius: continue
			discovered[next] = true
			frontier.append(next)
	return area

static func itinerary(side: int, blocked: Dictionary, start: Vector2i, targets: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = [start]
	for target in targets:
		var leg := path(side, blocked, result[-1], target)
		if leg.is_empty(): return []
		result.append_array(leg.slice(1))
	return result

static func _segment(center: Vector2i, direction: Vector2i, free: Dictionary, excluded: Array[Vector2i]) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for offset in range(-1, 2):
		var cell := center + direction * offset
		if cell in free and cell not in excluded: cells[cell] = true
	return cells

static func create(family: String, tier: String, rng: RandomNumberGenerator, require_detour := false) -> Dictionary:
	var spec: Dictionary = TIERS[tier]
	var side: int = spec.side
	var interior: Array[Vector2i] = []
	for y in range(1, side - 1):
		for x in range(1, side - 1): interior.append(Vector2i(x, y))
	var start := choose(rng, interior)
	var has_item := family == "intrusion" and tier != "easy"
	var goals: Array[Vector2i] = []
	for cell in interior:
		if manhattan(start, cell) >= (spec.min_separation if has_item else spec.path_min): goals.append(cell)
	if goals.is_empty(): return {}
	var goal := choose(rng, goals)
	var item := Vector2i(-1, -1)
	if has_item:
		var items: Array[Vector2i] = []
		for cell in interior:
			if manhattan(start, cell) >= spec.min_separation and manhattan(goal, cell) >= spec.min_separation: items.append(cell)
		if items.is_empty(): return {}
		item = choose(rng, items)
	var walls: Dictionary[Vector2i, bool] = {}
	for y in side:
		for x in side:
			var cell := Vector2i(x, y)
			if cell in [start, goal, item]: continue
			if x == 0 or y == 0 or x == side - 1 or y == side - 1 or rng.randf() < spec.density: walls[cell] = true
	var targets: Array[Vector2i] = []
	if has_item: targets.append(item)
	targets.append(goal)
	var shortest := itinerary(side, walls, start, targets)
	if shortest.is_empty(): return {}
	var distance := shortest.size() - 1
	if distance < spec.path_min or distance > spec.path_max: return {}
	var connected := _previous(side, walls, start)
	var free: Array[Vector2i] = []
	var distant: Array[Vector2i] = []
	for cell in interior:
		if cell not in connected: continue
		free.append(cell)
		if cell in [start, goal, item]: continue
		if manhattan(cell, start) <= spec.vision + 2 or cell.distance_squared_to(start) <= (spec.vision + 1) * (spec.vision + 1): continue
		if family == "assault" and manhattan(cell, goal) > 3: continue
		distant.append(cell)
	if distant.size() < spec.guards: return {}
	var cameras: Array = []
	var detections: Array = []
	var detected: Dictionary[Vector2i, bool] = {}
	var excluded: Array[Vector2i] = [start, goal]
	if has_item: excluded.append(item)
	if family == "intrusion":
		for index in spec.cameras:
			var origin: Vector2i = targets[0] if index == 0 and require_detour else choose(rng, free)
			var dx := 1 if start.x >= origin.x else -1
			var dy := 1 if start.y >= origin.y else -1
			var first := _segment(origin + Vector2i(0, dy), Vector2i.RIGHT, connected, excluded)
			var second := _segment(origin + Vector2i(dx, 0), Vector2i.DOWN, connected, excluded)
			if first.size() < 2 or second.size() < 2 or first == second: return {}
			cameras.append({"origin": origin, "frames": [{"ticks": 2, "cells": first}, {"ticks": 3, "cells": second}]})
			detected.merge(first)
			detected.merge(second)
		for index in spec.detectors:
			var origin := choose(rng, free)
			var cells := _segment(origin, DIRECTIONS[rng.randi_range(0, 1)], connected, excluded)
			if cells.size() < 2: return {}
			detections.append(cells)
			detected.merge(cells)
	var avoided := walls.duplicate()
	avoided.merge(detected)
	var witness := itinerary(side, avoided, start, targets)
	if witness.is_empty() or witness.size() - 1 + int(has_item) >= spec.limit_ticks: return {}
	if require_detour and witness.size() <= shortest.size(): return {}
	var guards: Array = []
	for index in spec.guards:
		var spawn := choose(rng, distant)
		distant.erase(spawn)
		guards.append({"spawn": spawn, "route": [{"cell": spawn, "wait": rng.randi_range(0, 2)}, {"cell": choose(rng, free), "wait": 0}]})
	return {"side": side, "walls": walls, "start": start, "goal": goal, "item": item, "has_item": has_item,
		"shortest": shortest, "witness": witness, "guards": guards, "cameras": cameras, "detections": detections}
