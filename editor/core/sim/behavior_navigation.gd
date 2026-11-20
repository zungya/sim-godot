## Deterministic unweighted paths over one actor's knowledge and sensed occupants.
class_name BehaviorNavigation extends RefCounted

const MOVES := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}
var _size: Vector2i
var _origin: Vector2i
var _directions: Array[String] = []
var _terrain: Dictionary
var _blocked: Dictionary

func _init(size: Vector2i, origin: Vector2i, actions: Array, terrain: Dictionary, occupants: Dictionary) -> void:
	_size = size
	_origin = origin
	_terrain = terrain
	_blocked = terrain.duplicate()
	_blocked.merge(occupants, true)
	for name: String in MOVES:
		if actions.any(func(action: Dictionary) -> bool: return action.name == name): _directions.append(name)

func path(target: Vector2i) -> Dictionary:
	var targets := {target: true}
	var result := _search(targets, _blocked, true)
	return _search(targets, _terrain, true) if result.distance < 0 else result

func first_into(area: Dictionary) -> String:
	if area.is_empty(): return "wait"
	var result := _search(area, _blocked, false)
	return "wait" if result.distance < 0 else result.action

func legal_moves_in(area: Dictionary) -> Array[String]:
	var moves: Array[String] = []
	for direction in _directions:
		var cell: Vector2i = _origin + MOVES[direction]
		if area.has(cell) and not _blocked.has(cell): moves.append(direction)
	return moves

func _search(targets: Dictionary, blocked: Dictionary, allow_blocked_target: bool) -> Dictionary:
	if targets.has(_origin): return {"distance": 0, "action": "wait"}
	var count := _size.x * _size.y
	var distances := PackedInt32Array()
	var first := PackedInt32Array()
	distances.resize(count)
	distances.fill(-1)
	first.resize(count)
	var queue := PackedInt32Array([_index(_origin)])
	distances[queue[0]] = 0
	var cursor := 0
	while cursor < queue.size():
		var current := queue[cursor]
		cursor += 1
		var cell := Vector2i(current % _size.x, current / _size.x)
		for direction in _directions.size():
			var next: Vector2i = cell + MOVES[_directions[direction]]
			if not _inside(next): continue
			var index := _index(next)
			var goal := targets.has(next)
			if distances[index] >= 0 or (blocked.has(next) and not (goal and allow_blocked_target)): continue
			distances[index] = distances[current] + 1
			first[index] = direction if current == queue[0] else first[current]
			if goal: return {"distance": distances[index], "action": _directions[first[index]]}
			queue.append(index)
	return {"distance": -1, "action": ""}

## Reverse multi-source BFS gives distance to the nearest enemy for all five candidates.
func flee(enemies: Array[Vector2i]) -> String:
	var count := _size.x * _size.y
	var distances := PackedInt32Array()
	distances.resize(count)
	distances.fill(-1)
	var queue := PackedInt32Array()
	for enemy in enemies:
		var index := _index(enemy)
		if distances[index] >= 0: continue
		distances[index] = 0
		queue.append(index)
	var cursor := 0
	while cursor < queue.size():
		var current := queue[cursor]
		cursor += 1
		var cell := Vector2i(current % _size.x, current / _size.x)
		for name in _directions:
			var previous: Vector2i = cell - MOVES[name]
			if not _inside(previous) or _terrain.has(previous): continue
			var index := _index(previous)
			if distances[index] >= 0: continue
			distances[index] = distances[current] + 1
			queue.append(index)
	var best := -1
	var action := "wait"
	var candidates: Array[String] = _directions.duplicate()
	candidates.append("wait")
	for name in candidates:
		var cell: Vector2i = _origin if name == "wait" else _origin + MOVES[name]
		if not _inside(cell) or (name != "wait" and _blocked.has(cell)): continue
		var distance := distances[_index(cell)]
		var score := count + 1 if distance < 0 else distance
		if score > best:
			best = score
			action = name
	return action

func _inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _size.x and cell.y < _size.y

func _index(cell: Vector2i) -> int:
	return cell.y * _size.x + cell.x
