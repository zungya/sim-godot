## Pure projections: cursors belong to the requester, never to an observation query.
class_name SimulationObservation extends RefCounted

static func encode(kernel: Simulation, id: String, since := 0) -> Dictionary:
	var props := kernel.properties(id)
	var visible := kernel.vision_cells(id)
	var positions := sorted_cells(visible)
	var terrain_cells := {}
	var is_global: bool = props.observation_level == "global"
	var sharing: bool = props.faction_sharing
	var shared_cells := _faction_cells(kernel, id, props.faction, visible) if sharing else {}
	var faction := {"visible_cells": sorted_cells(shared_cells).map(cell), "characters": [], "objects": [], "cameras": []} if sharing else {}
	var seen := {"characters": [], "objects": [], "cameras": [], "terrain": []}
	var global := {"characters": [], "objects": [], "cameras": [], "terrain": _terrain_changes(kernel) if is_global else {}}
	for node: Dictionary in kernel.nodes.values():
		if not kernel.exists(node.id): continue
		var item: Dictionary = node.properties
		match node.type:
			"terrain":
				if item.kind.is_empty(): continue
				var blocked := _blocked(props, item)
				var candidates: Array = positions if positions.size() < item.cells.size() else item.cells.keys()
				for position: Vector2i in candidates:
					if not visible.has(position) or not item.cells.has(position): continue
					if not terrain_cells.has(position): terrain_cells[position] = []
					terrain_cells[position].append({"terrain": node.id, "kind": item.kind, "cell": cell(position), "blocked": blocked})
			"character":
				if node.id == id: continue
				var in_sight := visible.has(item.position)
				var shared: bool = sharing and (item.faction == props.faction or shared_cells.has(item.position))
				if not (in_sight or shared or is_global): continue
				var entry := {"id": node.id, "faction": item.faction, "position": cell(item.position), "facing": item.facing}
				if in_sight or shared:
					var local := entry.duplicate()
					local.merge(kernel.rule.character_fields(node.id, &"seen"))
					local["blocked"] = _blocked(props, item)
					if in_sight: seen.characters.append(local)
					if shared: faction.characters.append(local.duplicate() if in_sight else local)
				if is_global:
					entry["carried"] = kernel.carried(node.id)
					entry.merge(kernel.rule.character_fields(node.id, &"global"))
					entry["blocked"] = _blocked(props, item)
					global.characters.append(entry)
			"object":
				var entry := {"id": node.id, "position": cell(item.position)}
				if is_global: global.objects.append(entry)
				if visible.has(item.position): seen.objects.append(entry)
				if sharing and shared_cells.has(item.position): faction.objects.append(entry.duplicate())
			"camera":
				var in_sight := visible.has(item.position)
				var shared: bool = sharing and (item.faction == props.faction or shared_cells.has(item.position))
				if not (in_sight or shared or is_global): continue
				var entry := {"id": node.id, "faction": item.faction, "position": cell(item.position), "frame": kernel.camera_frame(node.id), "blocked": _blocked(props, item)}
				if is_global: global.cameras.append(entry)
				if in_sight: seen.cameras.append(entry)
				if shared: faction.cameras.append(entry.duplicate())
	for position: Vector2i in positions:
		if terrain_cells.has(position): seen.terrain.append_array(terrain_cells[position])
	var actions: Array = []
	for action in kernel.available_actions(id):
		var row := {"name": action.name, "cost": action.cost, "enabled": action.enabled}
		if not action.enabled: row.reason = action.reason_code
		actions.append(row)
	var events: Array = []
	for event: Dictionary in kernel.events(id, since):
		if event.kind not in ["action", "enter", "exit"]: continue
		var row := {"time": event.time, "kind": event.kind}
		if event.kind == "action": row.merge(action_result(event))
		else: row.source = event.source_id
		events.append(row)
	var own := {"id": id, "faction": props.faction, "position": cell(props.position), "facing": props.facing, "quota": props.quota}
	own.merge(kernel.rule.character_fields(id, &"self"))
	own["carried"] = kernel.carried(id)
	own["last_action"] = action_result(kernel.last_action(id))
	var result := {"time": kernel.time, "self": own, "visible_cells": positions.map(cell), "seen": seen}
	if is_global: result["global"] = global
	if sharing: result["faction"] = faction
	result["actions"] = actions
	result["events"] = events
	return result

static func _faction_cells(kernel: Simulation, id: String, side: String, visible: Dictionary) -> Dictionary:
	var cells := visible.duplicate()
	for node: Dictionary in kernel.nodes.values():
		if node.id == id or not kernel.exists(node.id): continue
		if node.type not in ["character", "camera", "detection"] or node.properties.faction != side: continue
		cells.merge(kernel.vision_cells(node.id) if node.type == "character" else kernel.display_cells(node.id))
	return cells

static func _blocked(actor: Dictionary, target: Dictionary) -> bool:
	return CellOccupancy.shared_bits(CellOccupancy.occupancy_bits(actor.independent_occupy, actor.collision_layer), CellOccupancy.occupancy_bits(target.independent_occupy, target.collision_layer)) != 0

static func action_result(record: Dictionary) -> Dictionary:
	if record.is_empty(): return {}
	var result := {"action": record.action, "success": record.success}
	if not record.success:
		result.reason = record.reason
		if record.has("by"): result.by = record.by
		if record.reason == "target_missing": result.target = record.target
	return result

static func world_events(kernel: Simulation, since: int) -> Array:
	var events: Array = []
	for record: Dictionary in kernel.world_events.slice(since):
		var row := {"time": record.time, "kind": record.kind}
		if record.kind == "action":
			row.actor = record.actor_id
			row.merge(action_result(record))
			if record.has("target") and not row.has("target"): row.target = record.target
			if record.has("cell"): row.cell = cell(record.cell)
		elif record.has("rule_fields"):
			row.merge(record.rule_fields)
		else:
			row.actor = record.actor_id
			row.source = record.source_id
		events.append(row)
	return events

static func world_state(kernel: Simulation) -> Dictionary:
	var state := {"characters": [], "objects": [], "cameras": [], "terrain": _terrain_changes(kernel)}
	for node: Dictionary in kernel.nodes.values():
		var props: Dictionary = node.properties
		match node.type:
			"character":
				var entry := {"id": node.id, "exists": kernel.exists(node.id), "position": cell(props.position), "facing": props.facing, "carried": kernel.carried(node.id)}
				entry.merge(kernel.rule.character_fields(node.id, &"world"))
				state.characters.append(entry)
			"object": state.objects.append({"id": node.id, "exists": kernel.exists(node.id), "position": cell(props.position)})
			"camera": state.cameras.append({"id": node.id, "exists": kernel.exists(node.id), "frame": kernel.camera_frame(node.id)})
	return state

static func _terrain_changes(kernel: Simulation) -> Dictionary:
	var result := {"destroyed": [], "open": []}
	for node: Dictionary in kernel.nodes.values():
		if node.type != "terrain" or node.properties.kind.is_empty(): continue
		for position: Vector2i in sorted_cells(kernel.initial_cells(node.id)):
			var entry := {"terrain": node.id, "cell": cell(position)}
			if not node.properties.cells.has(position): result.destroyed.append(entry)
			elif kernel.terrain_is_opened(node.id): result.open.append(entry)
	return result

static func sorted_cells(cells: Dictionary) -> Array:
	var positions: Array = cells.keys()
	positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return positions

static func cell(position: Vector2i) -> Array:
	return [position.x, position.y]
