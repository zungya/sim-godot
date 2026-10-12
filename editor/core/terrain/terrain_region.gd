## Cell sets belong to a node and its kind, never to the kind library itself.
class_name TerrainRegion
extends RefCounted

static func is_terrain(item: Dictionary) -> bool:
	return item.get("layer") == "staticEntity" and item.get("type") == "terrain"

static func identity(item: Dictionary) -> PackedStringArray:
	return PackedStringArray([str(item.get("id", "")), str(item.get("terrain_preset", ""))])

static func set_preset(item: Dictionary, id: String, m: Dictionary) -> bool:
	if not is_terrain(item) or (not id.is_empty() and not TerrainPresets.KINDS.has(id)) or item.get("terrain_preset", "") == id:
		return false
	if not occupancy_conflict(item, m, item.get("terrain_cells", {}), id).is_empty():
		return false
	item.terrain_preset = id
	attributes(item)
	return true

static func preset_attributes(item: Dictionary, id: String) -> Dictionary:
	# Checking a proposed kind must not create or modify its saved template copy.
	return item.get("terrain_attributes", {}).get(id, TerrainPresets.attributes(id))

static func occupancy_conflict(item: Dictionary, m: Dictionary, cells: Dictionary, preset: String, layer_bits := -1) -> Dictionary:
	if not is_terrain(item) or not TerrainPresets.KINDS.has(preset) or cells.is_empty():
		return {}
	var layers := (layer_bits if layer_bits >= 0 else int(preset_attributes(item, preset).collision_layer)) & 0xFFFFFFFF
	if layers == 0: return {}
	for other in m.get("scene_items", []):
		if not other is Dictionary or not is_terrain(other) or other.get("id") == item.get("id"):
			continue
		var other_kind := str(other.get("terrain_preset", ""))
		if not TerrainPresets.KINDS.has(other_kind): continue
		var shared := layers & int(preset_attributes(other, other_kind).collision_layer)
		if shared == 0: continue
		for cell in cells:
			# Include retained coordinates outside a shrunken grid, so expansion
			# cannot reintroduce an overlap after a kind or Layer change.
			if cell is Vector2i and cell.x >= 0 and cell.y >= 0 and other.get("terrain_cells", {}).has(cell):
				var first_layer := 1
				while not (shared & (1 << (first_layer - 1))): first_layer += 1
				return {"cell": cell, "layer": first_layer, "shared_layers": shared,
					"other_id": str(other.id), "other_name": str(other.get("name", other.id))}
	return {}

static func attributes(item: Dictionary) -> Dictionary:
	var preset := str(item.get("terrain_preset", ""))
	if not is_terrain(item) or not TerrainPresets.KINDS.has(preset):
		return {}
	if not item.has("terrain_attributes"):
		item.terrain_attributes = {}
	if not item.terrain_attributes.has(preset):
		item.terrain_attributes[preset] = TerrainPresets.attributes(preset)
	return item.terrain_attributes[preset]

static func set_attribute(item: Dictionary, property: String, value: Variant, m: Dictionary) -> bool:
	var target := attributes(item)
	if target.is_empty() or not target.has(property):
		return false
	match property:
		"visible", "can_be_destroyed": value = bool(value)
		"opacity": value = clampf(float(value), 0.0, 1.0)
		"color":
			if not value is Color: return false
			value = Color(clampf(value.r, 0, 1), clampf(value.g, 0, 1), clampf(value.b, 0, 1), 1)
		"collision_layer", "collision_mask": value = int(value) & 0xFFFFFFFF
		"priority": value = maxf(0.0, float(value))
		"destroy_timecost": value = maxi(0, int(value))
		"destroy_event_trigger":
			value = str(value)
			if not value.is_empty():
				var trigger := MapLayers.find_item(m, "item:" + value)
				if trigger.get("layer") != "trigger" or trigger.get("type") != "eventTrigger":
					return false
	if target[property] == value:
		return false
	if property == "collision_layer" and not occupancy_conflict(item, m, item.get("terrain_cells", {}), str(item.terrain_preset), int(value)).is_empty():
		return false
	target[property] = value
	return true

static func render_color(item: Dictionary) -> Color:
	var target := attributes(item)
	if target.is_empty():
		return Color.TRANSPARENT
	var color: Color = target.color
	color.a *= float(target.opacity)
	return color

static func contains(m: Dictionary, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < int(m.get("w", 0)) and cell.y < int(m.get("h", 0))

static func apply_cells(item: Dictionary, m: Dictionary, cells: Array[Vector2i], erase := false) -> bool:
	if not is_terrain(item):
		return false
	if not erase:
		var additions := {}
		for cell in cells:
			if contains(m, cell): additions[cell] = true
		if not occupancy_conflict(item, m, additions, str(item.get("terrain_preset", ""))).is_empty():
			return false
	if not item.has("terrain_cells"):
		item.terrain_cells = {}
	var changed := false
	for cell in cells:
		if not contains(m, cell):
			continue
		if erase:
			changed = item.terrain_cells.erase(cell) or changed
		elif not item.terrain_cells.has(cell):
			item.terrain_cells[cell] = true
			changed = true
	if changed:
		item.terrain_revision = int(item.get("terrain_revision", 0)) + 1
	return changed

static func visible_cells(item: Dictionary, m: Dictionary) -> Dictionary:
	var result := {}
	for cell in item.get("terrain_cells", {}):
		if cell is Vector2i and contains(m, cell):
			result[cell] = true
	return result

static func rectangle_cells(a: Vector2i, b: Vector2i, m: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(maxi(0, mini(a.y, b.y)), mini(int(m.h) - 1, maxi(a.y, b.y)) + 1):
		for x in range(maxi(0, mini(a.x, b.x)), mini(int(m.w) - 1, maxi(a.x, b.x)) + 1):
			result.append(Vector2i(x, y))
	return result

static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	# Bresenham interpolation keeps quick brush drags continuous between input events.
	var result: Array[Vector2i] = []
	var p := a
	var delta := Vector2i(absi(b.x - a.x), -absi(b.y - a.y))
	var direction := Vector2i(1 if a.x < b.x else -1, 1 if a.y < b.y else -1)
	var error := delta.x + delta.y
	while true:
		result.append(p)
		if p == b:
			break
		var twice := 2 * error
		if twice >= delta.y:
			error += delta.y
			p.x += direction.x
		if twice <= delta.x:
			error += delta.x
			p.y += direction.y
	return result

static func rectangle_outline_cells(a: Vector2i, b: Vector2i, m: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var first := Vector2i(maxi(0, mini(a.x, b.x)), maxi(0, mini(a.y, b.y)))
	var last := Vector2i(mini(int(m.w) - 1, maxi(a.x, b.x)), mini(int(m.h) - 1, maxi(a.y, b.y)))
	if first.x > last.x or first.y > last.y: return result
	for x in range(first.x, last.x + 1):
		result.append(Vector2i(x, first.y))
		if last.y != first.y: result.append(Vector2i(x, last.y))
	for y in range(first.y + 1, last.y):
		result.append(Vector2i(first.x, y))
		if last.x != first.x: result.append(Vector2i(last.x, y))
	return result
