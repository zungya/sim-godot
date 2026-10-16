## One layout for rendering, previews and pointer hit testing.
class_name CellMarkerLayout extends RefCounted
const ORDER := {&"person": 0, &"camera": 1, &"item": 2, &"circle": 3}
const CORNERS := [Vector2(0.26, 0.26), Vector2(0.74, 0.74), Vector2(0.74, 0.26), Vector2(0.26, 0.74)]

static func arrange(markers: Array[Dictionary], cam: Vector2, step: float, selected: String) -> Array[Dictionary]:
	var cells := {}
	for index in markers.size():
		var marker := markers[index].duplicate()
		marker.order = index
		if not cells.has(marker.cell): cells[marker.cell] = []
		cells[marker.cell].append(marker)
	var result: Array[Dictionary] = []
	for group: Array in cells.values():
		group.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ORDER[a.shape] < ORDER[b.shape] if a.shape != b.shape else a.order < b.order)
		var count := group.size()
		for index in mini(count, 4):
			var entry: Dictionary = group[index]
			var offset: Vector2 = Vector2(0.5, 0.5) if count == 1 else CORNERS[index]
			entry.center = cam + (Vector2(entry.cell) + offset) * step
			entry.radius = clampf(step * 0.35, 4, 16) if count == 1 else minf(clampf(step * 0.35, 4, 16) * 0.55, step * 0.17)
			entry.hit_rect = Rect2(entry.center - Vector2.ONE * entry.radius * 1.4, Vector2.ONE * entry.radius * 2.8)
			entry.selected = entry.node_id == selected or entry.node_id.is_empty()
			if count > 4 and index == 3:
				entry.shape = &"count"
				entry.label = "+%d" % (count - 3)
				entry.node_id = ""
				entry.selected = false
			result.append(entry)
	return result
