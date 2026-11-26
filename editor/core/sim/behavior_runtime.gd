## One actor's tree, persistent memory and transient execution state. No kernel access.
class_name BehaviorRuntime extends RefCounted

enum Result { FAILURE, SUCCESS, RUNNING }

class NodeState extends RefCounted:
	var cursor := 0
	var started := -1
	var deadline := -1
	var pending := false
	var route_index := 0
	var direction := 1
	var cooldown_until := -1

var memory: Dictionary = {}
var running_path: Array[int] = []
var _size: Vector2i
var _props: Dictionary
var _home: Vector2i
var _tree: Array[Dictionary] = []
var _children: Array[Array] = []
var _states: Array[NodeState] = []
var _initial: Dictionary = {}
var _map: Dictionary = {}
var _map_version := 0
var _global_removed := {}
var _known_counts := PackedInt32Array()
var _route: Array[Dictionary] = []
var _observation: Dictionary
var _position: Vector2i
var _enemies: Array[Dictionary] = []
var _navigation: BehaviorNavigation
var _action := ""
var _next_path: Array[int] = []

func _init(size: Vector2i, properties: Dictionary, tree: Dictionary, terrain: Array[Dictionary]) -> void:
	_size = size
	_props = properties.duplicate(true)
	_home = _cell(properties.position)
	_compile(tree.duplicate(true))
	for point: Dictionary in properties.route: _route.append({"cell": _cell(point.cell), "wait": point.wait})
	if properties.observation_level == "global": _known_counts.resize(size.x * size.y)
	if properties.observation_level != "local":
		for node in terrain:
			var cells := {}
			if _blocks(node.properties):
				for cell: Array in node.properties.cells: cells[_cell(cell)] = true
			_initial[node.id] = cells
			_map.merge(cells, true)
			if properties.observation_level == "global":
				for cell: Vector2i in cells: _known_counts[cell.y * _size.x + cell.x] += 1
	_navigation = BehaviorNavigation.new(_size, _home, _props.actions, _map, {})

func _compile(node: Dictionary) -> int:
	var index := _tree.size()
	_tree.append(node)
	_children.append([])
	_states.append(NodeState.new())
	if node.type in BehaviorTreeData.BRANCHES:
		for child: Dictionary in node.children: _children[index].append(_compile(child))
	return index

func choose(observation: Dictionary) -> String:
	_observation = observation
	_position = _cell(observation.self.position)
	var sensed: Dictionary = observation.global if _props.observation_level == "global" else observation.seen
	_enemies.clear()
	var occupants := {}
	for actor: Dictionary in sensed.characters:
		if actor.faction != _props.faction: _enemies.append(actor)
		if actor.blocked: occupants[_cell(actor.position)] = true
	for camera: Dictionary in sensed.cameras:
		if camera.blocked: occupants[_cell(camera.position)] = true
	_update_map(observation)
	if not _enemies.is_empty():
		var nearest: Dictionary = _enemies[0]
		for enemy in _enemies:
			if _manhattan(_cell(enemy.position)) < _manhattan(_cell(nearest.position)): nearest = enemy
		memory["last_enemy"] = _cell(nearest.position)
	_navigation.update(_position, _map_version, occupants)
	_action = ""
	_next_path = []
	for attempt in 2:
		if _evaluate(0) == Result.RUNNING: break
	for index in running_path:
		if index not in _next_path: _reset(index)
	running_path = _next_path
	return "wait" if _action.is_empty() else _action

## Presentation snapshot; callers cannot mutate execution state through it.
func snapshot() -> Dictionary:
	var types: Array[String] = []
	for index in running_path: types.append(_tree[index].type)
	return {"path": types, "memory": memory.duplicate(true)}

func _update_map(observation: Dictionary) -> void:
	var changed := false
	if _props.observation_level == "global":
		var changes: Dictionary = observation.global.terrain
		var removed := {}
		for entry: Dictionary in changes.destroyed + changes.open:
			if not removed.has(entry.terrain): removed[entry.terrain] = {}
			removed[entry.terrain][_cell(entry.cell)] = true
		var ids := _global_removed.keys()
		for id: String in removed:
			if id not in ids: ids.append(id)
		var deltas := {}
		for id: String in ids:
			if not _initial.has(id): continue
			var previous: Dictionary = _global_removed.get(id, {})
			var current: Dictionary = removed.get(id, {})
			for cell: Vector2i in previous:
				if not current.has(cell) and _initial[id].has(cell): deltas[cell] = deltas.get(cell, 0) + 1
			for cell: Vector2i in current:
				if not previous.has(cell) and _initial[id].has(cell): deltas[cell] = deltas.get(cell, 0) - 1
		for cell: Vector2i in deltas:
			var index := cell.y * _size.x + cell.x
			var before := _known_counts[index]
			_known_counts[index] += deltas[cell]
			if (before > 0) == (_known_counts[index] > 0): continue
			changed = true
			if _known_counts[index] > 0: _map[cell] = true
			else: _map.erase(cell)
		_global_removed = removed
	else:
		var blocked := {}
		for entry: Dictionary in observation.seen.terrain:
			if entry.blocked: blocked[_cell(entry.cell)] = true
		for point: Array in observation.visible_cells:
			var cell := _cell(point)
			if not blocked.has(cell) and _map.erase(cell): changed = true
		for cell: Vector2i in blocked:
			if not _map.has(cell):
				_map[cell] = true
				changed = true
	if changed: _map_version += 1

func _evaluate(index: int) -> Result:
	var result := _visit(index)
	if result == Result.RUNNING: _next_path.push_front(index)
	else: _reset_branch(index)
	return result

func _visit(index: int) -> Result:
	var node: Dictionary = _tree[index]
	var state := _states[index]
	var children: Array = _children[index]
	match node.type:
		"selector":
			for child: int in children:
				var result := _evaluate(child)
				if result != Result.FAILURE: return result
			return Result.FAILURE
		"sequence":
			while state.cursor < children.size():
				var result := _evaluate(children[state.cursor])
				if result != Result.SUCCESS: return result
				state.cursor += 1
			return Result.SUCCESS
		"invert", "force_success", "timeout", "cooldown":
			if children.is_empty(): return Result.FAILURE
			if node.type == "timeout" and state.started >= 0 and _observation.time - state.started >= node.ticks * 60: return Result.FAILURE
			if node.type == "cooldown" and _observation.time < state.cooldown_until: return Result.FAILURE
			var result := _evaluate(children[0])
			if result == Result.RUNNING:
				if node.type == "timeout" and state.started < 0: state.started = _observation.time
				return result
			if node.type == "invert": return Result.SUCCESS if result == Result.FAILURE else Result.FAILURE
			if node.type == "force_success": return Result.SUCCESS
			if node.type == "cooldown" and result == Result.SUCCESS: state.cooldown_until = _observation.time + node.ticks * 60
			return result
		"see_enemy":
			for enemy in _enemies:
				if node.max_distance == 0 or _manhattan(_cell(enemy.position)) <= node.max_distance: return Result.SUCCESS
		"has_memory":
			if memory.has(node.key): return Result.SUCCESS
		"at", "move_to":
			if node.target == "last_enemy" and not memory.has("last_enemy"): return Result.FAILURE
			var target: Vector2i = _cell(node.cell) if node.target == "cell" else (_home if node.target == "home" else memory.last_enemy)
			if _position == target: return Result.SUCCESS
			if node.type == "move_to": return _move(target)
		"carrying":
			if not _observation.self.carried.is_empty(): return Result.SUCCESS
		"patrol": return _patrol(state)
		"chase":
			var best := {"distance": -1, "action": ""}
			for enemy in _enemies:
				var path := _navigation.path(_cell(enemy.position))
				if path.distance >= 0 and (best.distance < 0 or path.distance < best.distance): best = path
			if best.distance >= 0: return _select(best.action)
		"flee":
			if not _enemies.is_empty():
				var positions: Array[Vector2i] = []
				for enemy in _enemies: positions.append(_cell(enemy.position))
				return _select(_navigation.flee(positions))
		"wait":
			if state.deadline < 0: state.deadline = _observation.time + node.ticks * 60
			if _observation.time < state.deadline: return _select("wait")
			return Result.SUCCESS
		"act":
			if state.pending: return Result.SUCCESS if _observation.self.last_action.success else Result.FAILURE
			for action: Dictionary in _observation.actions:
				if action.name == node.action and action.enabled:
					state.pending = true
					return _select(node.action)
		"forget":
			memory.erase(node.key)
			return Result.SUCCESS
	return Result.FAILURE

func _move(target: Vector2i) -> Result:
	var path := _navigation.path(target)
	return Result.FAILURE if path.distance < 0 else _select(path.action)

func _patrol(state: NodeState) -> Result:
	var reached := false
	for attempt in _route.size():
		var point: Dictionary = _route[state.route_index]
		if _position == point.cell:
			reached = true
			if point.wait > 0:
				if state.deadline < 0: state.deadline = _observation.time + point.wait * 60
				if _observation.time < state.deadline: return _select("wait")
		else:
			var path := _navigation.path(point.cell)
			if path.distance >= 0: return _select(path.action)
		state.deadline = -1
		if _route.size() > 1:
			if _props.route_mode == "pingpong":
				if state.route_index + state.direction < 0 or state.route_index + state.direction >= _route.size(): state.direction *= -1
				state.route_index += state.direction
			else: state.route_index = (state.route_index + 1) % _route.size()
	return _select("wait") if reached else Result.FAILURE

func _select(action: String) -> Result:
	_action = action
	return Result.RUNNING

func _reset_branch(index: int) -> void:
	_reset(index)
	for child: int in _children[index]: _reset_branch(child)

func _reset(index: int) -> void:
	var state := _states[index]
	state.cursor = 0
	state.started = -1
	state.deadline = -1
	state.pending = false

func _blocks(terrain: Dictionary) -> bool:
	return CellOccupancy.shared_bits(CellOccupancy.occupancy_bits(_props.independent_occupy, _props.collision_layer), CellOccupancy.occupancy_bits(terrain.independent_occupy, terrain.collision_layer)) != 0

func _manhattan(cell: Vector2i) -> int:
	return absi(cell.x - _position.x) + absi(cell.y - _position.y)

static func _cell(value: Array) -> Vector2i:
	return Vector2i(value[0], value[1])
