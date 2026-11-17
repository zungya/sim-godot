## Seeded static geometry and a checked route through the task's required targets.
class_name RedblueLayout extends RefCounted

const TIERS := {
	"easy": {"side": 12, "guards": 1, "cameras": 1, "detectors": 0, "density": 0.10, "vision": 3, "limit_ticks": 60, "observation": "map", "path_min": 18, "path_max": 36},
	"medium": {"side": 16, "guards": 2, "cameras": 2, "detectors": 1, "density": 0.16, "vision": 4, "limit_ticks": 100, "observation": "map", "path_min": 26, "path_max": 64},
	"hard": {"side": 20, "guards": 3, "cameras": 3, "detectors": 2, "density": 0.20, "vision": 5, "limit_ticks": 160, "observation": "local", "path_min": 34, "path_max": 80}}
const DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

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

static func create(family: String, tier: String, rng: RandomNumberGenerator) -> Dictionary:
	var spec: Dictionary = TIERS[tier]
	var side: int = spec.side
	var start := Vector2i(1, side - 2)
	var goal := Vector2i(side - 2, 1)
	var item := Vector2i(side - 2, side - 2)
	var has_item := family == "intrusion" and tier != "easy"
	var walls: Dictionary[Vector2i, bool] = {}
	for y in side:
		for x in side:
			var cell := Vector2i(x, y)
			if cell in [start, goal, item]: continue
			if x == 0 or y == 0 or x == side - 1 or y == side - 1 or rng.randf() < spec.density: walls[cell] = true
	var targets: Array[Vector2i] = []
	if has_item: targets.append(item)
	targets.append(goal)
	var witness: Array[Vector2i] = [start]
	for target in targets:
		var leg := path(side, walls, witness[-1], target)
		if leg.is_empty(): return {}
		witness.append_array(leg.slice(1))
	var distance := witness.size() - 1
	if distance < spec.path_min or distance > spec.path_max: return {}
	var connected := _previous(side, walls, start)
	var free: Array[Vector2i] = []
	var distant: Array[Vector2i] = []
	var off_path: Array[Vector2i] = []
	for y in range(1, side - 1):
		for x in range(1, side - 1):
			var cell := Vector2i(x, y)
			if cell not in connected: continue
			free.append(cell)
			if cell not in [start, goal, item] and absi(x - start.x) + absi(y - start.y) > spec.vision + 2:
				distant.append(cell)
			if cell not in witness: off_path.append(cell)
	if distant.size() < spec.guards or off_path.size() < 3: return {}
	var camera_spots: Array[Vector2i] = []
	if family == "intrusion":
		for origin in off_path:
			for cell in off_path:
				if cell != origin and absi(cell.x - origin.x) + absi(cell.y - origin.y) <= 3:
					camera_spots.append(origin)
					break
		if camera_spots.is_empty(): return {}
	var guards: Array = []
	for index in spec.guards:
		var spawn := choose(rng, distant)
		distant.erase(spawn)
		var route_end := choose(rng, free)
		guards.append({"spawn": spawn, "route": [{"cell": spawn, "wait": rng.randi_range(0, 2)}, {"cell": route_end, "wait": 0}]})
	return {"side": side, "walls": walls, "start": start, "goal": goal, "item": item, "has_item": has_item,
		"witness": witness, "guards": guards, "off_path": off_path, "camera_spots": camera_spots, "free": free}
