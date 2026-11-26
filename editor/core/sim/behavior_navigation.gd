## Resumable reverse BFS per actor; unchanged first shortest move and blocked-origin fallback.
class_name BehaviorNavigation extends RefCounted

const MOVES := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}
const MAX_TARGETS := 16
class RouteTable extends RefCounted:
	var distances := PackedInt32Array()
	var queue := PackedInt32Array()
	var cursor := 0
	func _init(count: int, target: int) -> void:
		distances.resize(count)
		distances.fill(-1)
		distances[target] = 0
		queue.append(target)

var _size: Vector2i
var _origin: Vector2i
var _directions: Array[String] = []
var _steps: Array[Vector2i] = []
var _terrain: Dictionary
var _occupants: Dictionary = {}
var _version := -1
var _routes := {}

func _init(size: Vector2i, origin: Vector2i, actions: Array, terrain: Dictionary, occupants: Dictionary) -> void:
	_size = size
	_terrain = terrain
	for name: String in MOVES:
		if actions.any(func(action: Dictionary) -> bool: return action.name == name):
			_directions.append(name)
			_steps.append(MOVES[name])
	update(origin, 0, occupants)

## The caller increments version only after changing the contents of the shared knowledge map.
func update(origin: Vector2i, version: int, occupants: Dictionary) -> void:
	_origin = origin
	if version != _version or occupants != _occupants:
		_version = version
		_occupants = occupants.duplicate()
		_routes.clear()

func path(target: Vector2i) -> Dictionary:
	if target == _origin: return {"distance": 0, "action": "wait"}
	if not _inside(target): return {"distance": -1, "action": ""}
	if _is_blocked(_origin, true):
		var original := _search(target, true)
		return _search(target, false) if original.distance < 0 else original
	if not _routes.has(target):
		if _routes.size() >= MAX_TARGETS: _routes.clear()
		_routes[target] = {}
	var result := _cached(target, true)
	return _cached(target, false) if result.distance < 0 else result

func _cached(target: Vector2i, occupants: bool) -> Dictionary:
	var routes: Dictionary = _routes[target]
	if not routes.has(occupants): routes[occupants] = RouteTable.new(_size.x * _size.y, _index(target))
	var table: RouteTable = routes[occupants]
	var start := _index(_origin)
	if table.distances[start] < 0:
		# Keep the hot expansion loop on local packed arrays; publish continuation once.
		var distances := table.distances
		var queue := table.queue
		var cursor := table.cursor
		var width := _size.x
		var height := _size.y
		while distances[start] < 0 and cursor < queue.size():
			var current := queue[cursor]
			cursor += 1
			var cell := Vector2i(current % width, current / width)
			for step in _steps:
				var previous := cell - step
				if previous.x < 0 or previous.y < 0 or previous.x >= width or previous.y >= height: continue
				if _terrain.has(previous) or (occupants and _occupants.has(previous)): continue
				var index := previous.y * width + previous.x
				if distances[index] >= 0: continue
				distances[index] = distances[current] + 1
				queue.append(index)
		table.distances = distances
		table.queue = queue
		table.cursor = cursor
	var distance := table.distances[start]
	if distance > 0:
		for name: String in _directions:
			var next: Vector2i = _origin + MOVES[name]
			if _inside(next) and not (next != target and _is_blocked(next, occupants)) and table.distances[_index(next)] == distance - 1:
				return {"distance": distance, "action": name}
	return {"distance": -1, "action": ""}

func _is_blocked(cell: Vector2i, occupants: bool) -> bool:
	return _terrain.has(cell) or (occupants and _occupants.has(cell))

func _search(target: Vector2i, occupants: bool) -> Dictionary:
	if target == _origin: return {"distance": 0, "action": "wait"}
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
			if distances[index] >= 0 or (next != target and _is_blocked(next, occupants)): continue
			distances[index] = distances[current] + 1
			first[index] = direction if current == queue[0] else first[current]
			if next == target: return {"distance": distances[index], "action": _directions[first[index]]}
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
		if not _inside(cell) or (name != "wait" and _is_blocked(cell, true)): continue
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
