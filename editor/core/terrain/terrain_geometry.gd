## Builds connected cell fills and boundary contours without editor or rendering state.
class_name TerrainGeometry
extends RefCounted

static func build(cells: Dictionary) -> Dictionary:
	# Fill disjoint horizontal runs: holes stay empty and connected cells have no seams.
	var ordered := cells.keys()
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var runs: Array[Rect2i] = []
	for cell: Vector2i in ordered:
		if not runs.is_empty() and runs.back().position.y == cell.y and runs.back().end.x == cell.x:
			runs[-1].size.x += 1
		else:
			runs.append(Rect2i(cell, Vector2i.ONE))
	# Only exposed edges enter the directed boundary graph; shared edges disappear.
	var edges := {}
	for cell: Vector2i in ordered:
		if not cells.has(cell + Vector2i.UP): _edge(edges, cell, cell + Vector2i.RIGHT)
		if not cells.has(cell + Vector2i.RIGHT): _edge(edges, cell + Vector2i.RIGHT, cell + Vector2i.ONE)
		if not cells.has(cell + Vector2i.DOWN): _edge(edges, cell + Vector2i.ONE, cell + Vector2i.DOWN)
		if not cells.has(cell + Vector2i.LEFT): _edge(edges, cell + Vector2i.DOWN, cell)
	var contours: Array[PackedVector2Array] = []
	while not edges.is_empty():
		var start: Vector2i = edges.keys()[0]
		var p := start
		var incoming := -1
		var vertices: Array[Vector2i] = []
		while true:
			vertices.append(p)
			var choices: Array = edges[p]
			var choice := 0
			var best := 5
			for index in choices.size():
				var heading := _heading(choices[index] - p)
				# At a corner shared by diagonally touching cells, turn right to keep
				# separate loops instead of a crossing/self-intersecting polygon.
				var turn := posmod(heading - incoming, 4)
				var rank: int = [1, 0, 3, 2][turn] if incoming >= 0 else index
				if rank < best:
					best = rank
					choice = index
			var next: Vector2i = choices[choice]
			incoming = _heading(next - p)
			choices.remove_at(choice)
			if choices.is_empty(): edges.erase(p)
			p = next
			if p == start: break
		var contour := PackedVector2Array()
		for index in vertices.size():
			var before := vertices[posmod(index - 1, vertices.size())]
			var current := vertices[index]
			var after := vertices[(index + 1) % vertices.size()]
			if _heading(current - before) != _heading(after - current):
				contour.append(Vector2(current))
		contour.append(contour[0])
		contours.append(contour)
	return {"runs": runs, "contours": contours}

static func _edge(edges: Dictionary, a: Vector2i, b: Vector2i) -> void:
	if not edges.has(a): edges[a] = []
	edges[a].append(b)

static func _heading(delta: Vector2i) -> int:
	if delta.x > 0: return 0
	if delta.y > 0: return 1
	if delta.x < 0: return 2
	return 3
