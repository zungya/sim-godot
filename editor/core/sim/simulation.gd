## Deterministic runtime built only from a validated SceneExport.encode result.
## 60 is lcm(1..5): every supported quota opportunity is an exact integer here.
class_name Simulation extends RefCounted

const UNITS_PER_TICK := 60
const MOVES := BehaviorNavigation.MOVES
var rule: InteractionRule
var time := 0
var size: Vector2i
var nodes: Dictionary = {}
var actors: Array[String] = []
var waiting: PackedStringArray = []
var world_events: Array[Dictionary] = []
var _turns: Dictionary = {}
var _input_controllers: PackedStringArray
var _initial_terrain: Dictionary = {}
var _vision_cache: Dictionary = {}
var _vision_obstacles := {}
var _terrain_version := 0
var _removed: Dictionary = {}
var _opened: Dictionary = {}
var _logic_runs: Dictionary = {}
var _camera_frames: Dictionary = {}
var _detected: Dictionary = {}
var _pending_logs: Array[Dictionary] = []
var _behaviors: Dictionary = {}
var _behavior_cursors: Dictionary = {}

func _init(scene: Dictionary, input_controllers: PackedStringArray = ["directInput"]) -> void:
	_input_controllers = input_controllers
	size = Vector2i(scene.grid.columns, scene.grid.rows)
	var terrain: Array[Dictionary] = []
	var actor_props := {}
	for source: Dictionary in scene.nodes:
		var node: Dictionary = source.duplicate(true)
		var props: Dictionary = node.properties
		if node.type in ["character", "camera", "object"]: props.position = Vector2i(props.position[0], props.position[1])
		if node.type in ["terrain", "detection", "area"]: props.cells = _decode_cells(props.cells)
		if node.type == "terrain":
			_initial_terrain[node.id] = props.cells.duplicate()
			if not props.kind.is_empty(): terrain.append(source)
		if node.type == "camera":
			for frame: Dictionary in props.detection_action: frame.cells = _decode_cells(frame.cells)
			_camera_frames[node.id] = 0
		if node.type in ["camera", "detection", "area"]: _detected[node.id] = {}
		if node.type == "rule": _logic_runs[node.id] = 0
		if node.type == "jump":
			props.start = Vector2i(props.start[0], props.start[1])
			props.end = Vector2i(props.end[0], props.end[1])
		nodes[node.id] = node
		if node.type == "character":
			actor_props[node.id] = source.properties
			actors.append(node.id)
			_turns[node.id] = {"due": 0, "action": "", "events": [], "carried": [], "target": {}, "last_action": {}, "elimination": {}}
	actors.sort_custom(func(a: String, b: String) -> bool: return properties(a).action_priority < properties(b).action_priority)
	for id in actors:
		if properties(id).controller == "behaviorTree":
			_behaviors[id] = BehaviorRuntime.new(size, actor_props[id], properties(properties(id).behavior).root, terrain)
			_behavior_cursors[id] = 0
	rule = InteractionRules.create(scene.rule)
	rule.setup(self)
	_update_detection()
	_request_actions()

static func _decode_cells(source: Array) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for cell: Array in source: cells[Vector2i(cell[0], cell[1])] = true
	return cells

func properties(id: String) -> Dictionary:
	return nodes[id].properties

func behavior_state(id: String) -> Dictionary:
	return _behaviors[id].snapshot()

func initial_cells(id: String) -> Dictionary:
	return _initial_terrain[id]

func events(id: String, since := 0) -> Array:
	return _turns[id].events.slice(since).duplicate(true)

func event_count(id: String) -> int:
	return _turns[id].events.size()

func last_action(id: String) -> Dictionary:
	return _turns[id].last_action.duplicate()

## Empty while present; retained after elimination without searching the event history.
func elimination(id: String) -> Dictionary:
	return _turns[id].elimination.duplicate()

func carried(id: String) -> Array:
	return _turns[id].carried.duplicate()

## Removed entities retain identity/name for locked intentions and carried-item records.
func exists(id: String) -> bool:
	return nodes.has(id) and not _removed.has(id)

## All originally external roles must be gone; a scene without them never ends here.
func external_eliminated() -> bool:
	var external := false
	for actor in actors:
		if properties(actor).controller != "formatInput": continue
		external = true
		if exists(actor): return false
	return external

## Rule events are projected verbatim in insertion order; actor observations stay action/enter/exit only.
func record_rule_event(kind: String, actor: String, fields: Dictionary, message: String) -> void:
	var record := {"time": time, "kind": kind, "actor_id": actor, "rule_fields": fields.duplicate(true), "message": message}
	world_events.append(record)
	_pending_logs.append(record.duplicate(true))

func eliminate(actor: String, by: String, cause: String, message: String, detect := true) -> void:
	_removed[actor] = true
	_turns[actor].elimination = {"time": time, "by": by, "cause": cause, "message": message}
	waiting.erase(actor)
	_turns[actor].action = ""
	if _behaviors.has(actor): _behaviors[actor].running_path.clear()
	record_rule_event("eliminated", actor, {"actor": actor, "by": by, "cause": cause}, message)
	_dispatch_logic("eliminated", actor, actor)
	for item: String in _turns[actor].carried:
		_removed.erase(item)
		properties(item).position = properties(actor).position
		record_rule_event("drop", actor, {"actor": actor, "source": item}, "\"%s\" dropped \"%s\"" % [properties(actor).name, properties(item).name])
	_turns[actor].carried.clear()
	if detect: _update_detection()

func camera_frame(id: String) -> int:
	return _camera_frames[id]

func display_cells(id: String) -> Dictionary:
	var node: Dictionary = nodes[id]
	return node.properties.detection_action[camera_frame(id)].cells if node.type == "camera" else node.properties.cells

func is_open_terrain(id: String) -> bool:
	var props := properties(id)
	return _opened.has(id) or (props.kind == "entrance_preset" and not props.independent_occupy)

func terrain_is_opened(id: String) -> bool:
	return _opened.has(id)

func drain_logs() -> Array[Dictionary]:
	var result: Array[Dictionary] = _pending_logs
	_pending_logs = []
	return result

func available_actions(id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not exists(id): return result
	for action: Dictionary in properties(id).actions:
		var target := {}
		var reason := ""
		var reason_code := ""
		var cost: int = action.quota if action.name not in ["destroy", "jump"] else 0
		match action.name:
			"pick":
				target = _pick_target(id)
				if target.is_empty():
					reason = "No pickable object at this cell"
					reason_code = "no_target"
			"destroy":
				target = _destroy_target(id)
				if target.is_empty():
					reason = "No destroyable object ahead"
					reason_code = "no_target"
				else: cost = properties(target.id).destroy_quota_cost
			"jump":
				target = _jump_target(id)
				if target.is_empty():
					reason = "No jump start at this cell"
					reason_code = "not_on_jump"
				else: cost = properties(target.id).quota_cost
		result.append({"name": action.name, "cost": cost, "enabled": reason.is_empty(), "reason": reason, "reason_code": reason_code, "target": target})
	result.append_array(rule.actions(self, id))
	return result

func _pick_target(id: String) -> Dictionary:
	for node: Dictionary in nodes.values():
		if node.type == "object" and exists(node.id) and node.properties.can_be_picked and node.properties.position == properties(id).position: return {"id": node.id}
	return {}

func _destroy_target(id: String) -> Dictionary:
	var props := properties(id)
	var cell: Vector2i = props.position + MOVES[props.facing]
	for type in ["camera", "object", "terrain"]:
		for node: Dictionary in nodes.values():
			if node.type != type or not exists(node.id): continue
			var target: Dictionary = node.properties
			if type == "terrain":
				if target.kind.is_empty() or not target.cells.has(cell): continue
			elif target.position != cell: continue
			if target.can_be_destroyed: return {"id": node.id, "cell": cell}
	return {}

func _jump_target(id: String) -> Dictionary:
	for node: Dictionary in nodes.values():
		if node.type == "jump" and node.properties.start == properties(id).position: return {"id": node.id, "end": node.properties.end}
	return {}

## Submitting an intention never changes world state, including for simultaneous requests.
func submit(id: String, action_name: String) -> bool:
	if id not in waiting: return false
	for action in available_actions(id):
		if action.name != action_name or not action.enabled: continue
		_schedule(id, action.name, action.cost, action.target)
		waiting.erase(id)
		return true
	return false

func next_time() -> int:
	var next := (time / UNITS_PER_TICK + 1) * UNITS_PER_TICK
	for id in actors:
		if exists(id): next = mini(next, _turns[id].due)
	return next

## Stop exactly at the first decision boundary, even if the caller supplied a later deadline.
func advance_to(deadline: int) -> void:
	if not waiting.is_empty() or external_eliminated(): return
	while next_time() <= deadline:
		time = next_time()
		if time % UNITS_PER_TICK == 0:
			_switch_camera_frames()
			_update_detection()
			_dispatch_logic("every")
		for id in actors:
			if exists(id) and _turns[id].due == time:
				_complete(id)
				_update_detection()
		rule.after_time(self)
		_update_detection()
		if external_eliminated(): return
		_request_actions()
		if not waiting.is_empty(): return
	time = deadline

func _request_actions() -> void:
	var automatic := {}
	for id in actors:
		if not exists(id) or _turns[id].due != time: continue
		waiting.append(id)
		if properties(id).controller == "behaviorTree":
			automatic[id] = _behaviors[id].choose(SimulationObservation.encode(self, id, _behavior_cursors[id]))
			_behavior_cursors[id] = event_count(id)
		elif properties(id).controller not in _input_controllers: automatic[id] = "wait"
	# Every automatic decision reads the same completed world before any intention is submitted.
	for id: String in automatic:
		var accepted := submit(id, automatic[id])
		assert(accepted, "Automatic controller selected an unavailable action")

func _schedule(id: String, action_name: String, cost: int, target: Dictionary = {}) -> void:
	_turns[id].target = target.duplicate()
	_turns[id].action = action_name
	_turns[id].due = time + cost * (UNITS_PER_TICK / properties(id).quota)

func _complete(id: String) -> void:
	var action: String = _turns[id].action
	var props := properties(id)
	var success := true
	var message := "Wait complete"
	var timing := ""
	var details := {}
	var target: Dictionary = _turns[id].target
	var destination: Vector2i = props.position
	if MOVES.has(action):
		props.facing = action
		destination = props.position + MOVES[action]
		if not CellShapes.contains(size, destination):
			success = false
			details.reason = "out_of_grid"
			message = "Outside the grid"
		else:
			var blocker := occupant(id, destination)
			if not blocker.is_empty():
				success = false
				details = {"reason": "blocked", "by": blocker}
				message = "Blocked by \"%s\"" % properties(blocker).name
			else:
				props.position = destination
				message = "Move complete"
	elif action == "jump":
		destination = target.end
		var blocker := occupant(id, target.end)
		if not blocker.is_empty():
			success = false
			details = {"reason": "destination_blocked", "by": blocker}
			message = "Jump destination blocked by \"%s\"" % properties(blocker).name
		else:
			props.position = target.end
			message = "Jump via \"%s\" complete" % properties(target.id).name
	elif action in ["pick", "destroy"]:
		var present := exists(target.id)
		if action == "destroy" and nodes[target.id].type == "terrain": present = properties(target.id).cells.has(target.cell)
		if not present:
			success = false
			details.reason = "target_missing"
			message = "Target \"%s\" no longer exists" % properties(target.id).name
		else:
			var object := properties(target.id)
			if action == "pick":
				_removed[target.id] = true
				_turns[id].carried.append(target.id)
				timing = "picked_up"
				message = "Picked up \"%s\"" % object.name
			else:
				if nodes[target.id].type == "terrain":
					object.cells.erase(target.cell)
					_terrain_changed()
				else:
					_removed[target.id] = true
					_detected.erase(target.id)
				timing = "destroyed"
				message = "Destroyed \"%s\"%s" % [object.name, " at cell (%d,%d)" % [target.cell.x, target.cell.y] if nodes[target.id].type == "terrain" else ""]
	elif action != "wait":
		var result := rule.complete_action(self, id, action, target)
		success = result.success
		message = result.message
		details = result.duplicate()
		details.erase("success")
		details.erase("message")
	var record := {"time": time, "kind": "action", "actor_id": id, "action": action, "success": success, "message": message}
	record.merge(details)
	if not target.is_empty():
		record.target = target.id
		if action == "destroy" and nodes[target.id].type == "terrain": record.cell = target.cell
	_turns[id].events.append(record)
	_turns[id].last_action = record
	world_events.append(record.duplicate())
	_turns[id].action = ""
	if action not in PropertySpec.ACTION_NAMES:
		_pending_logs.append(record.duplicate())
	if action in ["pick", "destroy", "jump"]:
		_log(action, "\"%s\"%s%s" % [props.name, "" if success else action + " failed: ", message], id, target.id)
	if not timing.is_empty(): _dispatch_logic(timing, target.id, id)
	rule.after_action(self, id, action, destination)

func _switch_camera_frames() -> void:
	var tick := time / UNITS_PER_TICK
	for id: String in _camera_frames:
		if not exists(id): continue
		var frames: Array = properties(id).detection_action
		var duration := 0
		for frame: Dictionary in frames: duration += frame.ticks
		var elapsed := tick % duration
		for index in frames.size():
			if elapsed < frames[index].ticks:
				_camera_frames[id] = index
				break
			elapsed -= frames[index].ticks

func _update_detection() -> void:
	for node: Dictionary in nodes.values():
		if node.type not in ["camera", "detection", "area"] or not exists(node.id): continue
		var cells := display_cells(node.id)
		for actor in actors:
			if node.type != "area" and properties(actor).faction == node.properties.faction: continue
			var inside := exists(actor) and cells.has(properties(actor).position)
			if inside == _detected[node.id].has(actor): continue
			if inside: _detected[node.id][actor] = true
			else: _detected[node.id].erase(actor)
			var kind := "area_enter" if inside else "area_exit"
			if node.type == "area":
				record_rule_event(kind, actor, {"actor": actor, "source": node.id}, "\"%s\" %s area \"%s\"" % [properties(actor).name, "entered" if inside else "exited", node.properties.name])
			else:
				kind = "enemy_enter" if inside else "enemy_exit"
				_log("enter" if inside else "exit", "\"%s\" %s the detection area of \"%s\"" % [properties(actor).name, "entered" if inside else "exited", node.properties.name], actor, node.id)
			_dispatch_logic(kind, node.id, actor)

func _dispatch_logic(type: String, source := "", actor := "") -> void:
	var occurrence := {"type": type, "source": source, "time": time}
	for node: Dictionary in nodes.values():
		if node.type != "rule": continue
		var props: Dictionary = node.properties
		if props.max_runs > 0 and _logic_runs[node.id] >= props.max_runs: continue
		var matched := false
		for row: Dictionary in props.when:
			if LogicTypes.find("when", row.type).matches(row, occurrence):
				matched = true
				break
		if not matched: continue
		var accepted := true
		for condition: Dictionary in props.conditions:
			if not LogicTypes.find("conditions", condition.type).accepts(self, condition, actor):
				accepted = false
				break
		if not accepted: continue
		_logic_runs[node.id] += 1
		record_rule_event("rule", actor, {"actor": actor, "source": node.id, "cause": type}, "Executed rule \"%s\" (%s)" % [props.name, LogicTypes.find("when", type).label])
		for action: Dictionary in props.actions: LogicTypes.find("actions", action.type).execute(self, action, actor, node.id)

func open_terrain(id: String, actor: String, rule_id: String) -> void:
	var props := properties(id)
	if not props.independent_occupy: return
	props.independent_occupy = false
	_terrain_changed()
	_opened[id] = true
	record_rule_event("open", actor, {"actor": actor, "source": id, "rule": rule_id}, "Rule \"%s\" opened \"%s\"" % [properties(rule_id).name, props.name])

func close_terrain(id: String, actor: String, rule_id: String) -> void:
	if not _opened.has(id): return
	var props := properties(id)
	for node: Dictionary in nodes.values():
		if node.type not in ["character", "camera"] or not exists(node.id) or not props.cells.has(node.properties.position): continue
		if CellOccupancy.shared_bits(props.collision_layer, CellOccupancy.occupancy_bits(node.properties.independent_occupy, node.properties.collision_layer)) == 0: continue
		record_rule_event("close", actor, {"actor": actor, "source": id, "rule": rule_id, "success": false, "by": node.id}, "Rule \"%s\" failed to close \"%s\": blocked by \"%s\"" % [properties(rule_id).name, props.name, node.properties.name])
		return
	props.independent_occupy = true
	_terrain_changed()
	_opened.erase(id)
	record_rule_event("close", actor, {"actor": actor, "source": id, "rule": rule_id, "success": true}, "Rule \"%s\" closed \"%s\"" % [properties(rule_id).name, props.name])

func send_signal(target: String, payload: Dictionary, actor: String, rule_id: String) -> void:
	var pairs := PackedStringArray()
	for field in payload.fields: pairs.append(field.key + "=" + field.value)
	var message := "Rule \"%s\" -> \"%s\"" % [properties(rule_id).name, properties(target).name]
	if not pairs.is_empty(): message += ": " + ", ".join(pairs)
	record_rule_event("signal", actor, {"actor": actor, "source": target, "rule": rule_id, "name": properties(target).name, "fields": payload.fields}, message)

func _log(kind: String, message: String, actor := "", source := "", fields: Dictionary = {}) -> void:
	var record := {"time": time, "kind": kind, "message": message, "actor_id": actor, "source_id": source}
	record.merge(fields)
	_pending_logs.append(record)
	if kind not in ["pick", "destroy", "jump"]: world_events.append(record.duplicate())
	if not actor.is_empty() and kind not in ["pick", "destroy", "jump"]: _turns[actor].events.append(record.duplicate())

func occupant(actor_id: String, cell: Vector2i) -> String:
	var actor := properties(actor_id)
	var bits := CellOccupancy.occupancy_bits(actor.independent_occupy, actor.collision_layer)
	if bits == 0: return ""
	for id: String in nodes:
		if id == actor_id or not exists(id): continue
		var node: Dictionary = nodes[id]
		var props: Dictionary = node.properties
		if node.type == "terrain":
			if props.kind.is_empty() or not props.cells.has(cell): continue
		elif node.type in ["character", "camera"]:
			if props.position != cell: continue
		else: continue
		if CellOccupancy.shared_bits(bits, CellOccupancy.occupancy_bits(props.independent_occupy, props.collision_layer)) != 0: return id
	return ""

func _terrain_changed() -> void:
	_terrain_version += 1
	_vision_obstacles.clear()

func vision_cells(id: String) -> Dictionary[Vector2i, bool]:
	if not exists(id): return {}
	var props := properties(id)
	var layer: int = props.collision_layer
	if not _vision_obstacles.has(layer):
		var blocked: Dictionary[Vector2i, bool] = {}
		for node: Dictionary in nodes.values():
			if node.type != "terrain": continue
			var terrain: Dictionary = node.properties
			if terrain.kind.is_empty(): continue
			if CellOccupancy.shared_bits(layer, CellOccupancy.occupancy_bits(terrain.independent_occupy, terrain.collision_layer)) == 0: continue
			for cell: Vector2i in terrain.cells: blocked[cell] = true
		_vision_obstacles[layer] = blocked
	var inputs: Array = [props.position, props.facing, props.vision_range, props.vision_angle, props.awareness_range, layer, _terrain_version]
	if not _vision_cache.has(id) or _vision_cache[id].inputs != inputs:
		_vision_cache[id] = {"inputs": inputs, "cells": CharacterVision.compute(size, props.position, props.facing, props.vision_range, props.vision_angle, props.awareness_range, _vision_obstacles[layer])}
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
