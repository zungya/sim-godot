## Deterministic runtime built only from a validated SceneExport.encode result.
## 60 is lcm(1..5): every supported quota opportunity is an exact integer here.
class_name Simulation extends RefCounted

const UNITS_PER_TICK := 60
const MOVES := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}
var time := 0
var size: Vector2i
var nodes: Dictionary = {}
var actors: Array[String] = []
var waiting: PackedStringArray = []
var _turns: Dictionary = {}
var _vision_cache: Dictionary = {}

func _init(scene: Dictionary) -> void:
	size = Vector2i(scene.grid.columns, scene.grid.rows)
	for source: Dictionary in scene.nodes:
		var node: Dictionary = source.duplicate(true)
		var props: Dictionary = node.properties
		if node.type in ["character", "camera", "object"]: props.position = Vector2i(props.position[0], props.position[1])
		if node.type == "terrain":
			var cells: Dictionary[Vector2i, bool] = {}
			for cell: Array in props.cells: cells[Vector2i(cell[0], cell[1])] = true
			props.cells = cells
		nodes[node.id] = node
		if node.type == "character":
			actors.append(node.id)
			_turns[node.id] = {"due": 0, "action": "", "events": [], "carried": []}
	actors.sort_custom(func(a: String, b: String) -> bool: return properties(a).action_priority < properties(b).action_priority)
	_request_actions()

func properties(id: String) -> Dictionary:
	return nodes[id].properties

func events(id: String) -> Array:
	return _turns[id].events.duplicate(true)

func last_event(id: String) -> Dictionary:
	return {} if _turns[id].events.is_empty() else _turns[id].events.back().duplicate()

func carried(id: String) -> Array:
	return _turns[id].carried.duplicate()

func available_actions(id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for action: Dictionary in properties(id).actions:
		var deferred: bool = action.name in ["pick", "destroy", "jump"]
		result.append({"name": action.name, "cost": 0 if action.name in ["destroy", "jump"] else action.quota,
			"enabled": not deferred, "reason": "阶段 2 实现" if deferred else ""})
	return result

## Submitting an intention never changes world state, including for simultaneous requests.
func submit(id: String, action_name: String) -> bool:
	if id not in waiting: return false
	for action in available_actions(id):
		if action.name != action_name or not action.enabled: continue
		_schedule(id, action.name, action.cost)
		waiting.erase(id)
		return true
	return false

func next_time() -> int:
	var next := (time / UNITS_PER_TICK + 1) * UNITS_PER_TICK
	for id in actors: next = mini(next, _turns[id].due)
	return next

## Stop exactly at the first decision boundary, even if the caller supplied a later deadline.
func advance_to(deadline: int) -> void:
	if not waiting.is_empty(): return
	while next_time() <= deadline:
		time = next_time()
		# Integer camera/timer hooks belong before completions (phase 2).
		for id in actors:
			if _turns[id].due == time: _complete(id)
		_request_actions()
		if not waiting.is_empty(): return
	time = deadline

func _request_actions() -> void:
	for id in actors:
		if _turns[id].due != time: continue
		if properties(id).controller == "directInput": waiting.append(id)
		else:
			for action: Dictionary in properties(id).actions:
				if action.name == "wait": _schedule(id, "wait", action.quota)

func _schedule(id: String, action_name: String, cost: int) -> void:
	_turns[id].action = action_name
	_turns[id].due = time + cost * (UNITS_PER_TICK / properties(id).quota)

func _complete(id: String) -> void:
	var action: String = _turns[id].action
	var props := properties(id)
	var success := true
	var message := "等待完成"
	if MOVES.has(action):
		props.facing = action
		var target: Vector2i = props.position + MOVES[action]
		if not CellShapes.contains(size, target):
			success = false
			message = "越出网格"
		else:
			var blocker := occupant(id, target)
			if not blocker.is_empty():
				success = false
				message = "被「%s」挡住" % properties(blocker).name
			else:
				props.position = target
				message = "移动完成"
	_turns[id].events.append({"time": time, "action": action, "success": success, "message": message})
	_turns[id].action = ""

func occupant(actor_id: String, cell: Vector2i) -> String:
	var actor := properties(actor_id)
	var bits := CellOccupancy.occupancy_bits(actor.independent_occupy, actor.collision_layer)
	if bits == 0: return ""
	for id: String in nodes:
		if id == actor_id: continue
		var node: Dictionary = nodes[id]
		var props: Dictionary = node.properties
		if node.type == "terrain":
			if props.kind.is_empty() or not props.cells.has(cell): continue
		elif node.type in ["character", "camera"]:
			if props.position != cell: continue
		else: continue
		if CellOccupancy.shared_bits(bits, CellOccupancy.occupancy_bits(props.independent_occupy, props.collision_layer)) != 0: return id
	return ""

func vision_cells(id: String) -> Dictionary[Vector2i, bool]:
	var props := properties(id)
	var blocked: Dictionary[Vector2i, bool] = {}
	for node: Dictionary in nodes.values():
		if node.type != "terrain": continue
		var terrain: Dictionary = node.properties
		if terrain.kind.is_empty(): continue
		if CellOccupancy.shared_bits(props.collision_layer, CellOccupancy.occupancy_bits(terrain.independent_occupy, terrain.collision_layer)) == 0: continue
		for cell: Vector2i in terrain.cells: blocked[cell] = true
	var inputs: Array = [props.position, props.facing, props.vision_range, props.vision_angle, props.awareness_range, props.collision_layer, blocked]
	if not _vision_cache.has(id) or _vision_cache[id].inputs != inputs:
		_vision_cache[id] = {"inputs": inputs, "cells": CharacterVision.compute(size, props.position, props.facing, props.vision_range, props.vision_angle, props.awareness_range, blocked)}
	return _vision_cache[id].cells

static func format_time(units: int) -> String:
	var whole := units / UNITS_PER_TICK
	var remainder := units % UNITS_PER_TICK
	if remainder == 0: return str(whole)
	var divisor := UNITS_PER_TICK
	var numerator := remainder
	while numerator != 0:
		var saved := numerator
		numerator = divisor % numerator
		divisor = saved
	var fraction := "%d/%d" % [remainder / divisor, UNITS_PER_TICK / divisor]
	return fraction if whole == 0 else "%d + %s" % [whole, fraction]
