## Grid bounds and selection shapes, independent of object type.
class_name CellShapes extends RefCounted

static func contains(size: Vector2i, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y

static func line_cells(a: Vector2i, b: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var point := a
	var delta := Vector2i(absi(b.x - a.x), -absi(b.y - a.y))
	var direction := Vector2i(1 if a.x < b.x else -1, 1 if a.y < b.y else -1)
	var error := delta.x + delta.y
	while true:
		if contains(size, point): result.append(point)
		if point == b: break
		var twice := 2 * error
		if twice >= delta.y:
			error += delta.y
			point.x += direction.x
		if twice <= delta.x:
			error += delta.x
			point.y += direction.y
	return result

static func rectangle_cells(a: Vector2i, b: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(maxi(0, mini(a.y, b.y)), mini(size.y - 1, maxi(a.y, b.y)) + 1):
		for x in range(maxi(0, mini(a.x, b.x)), mini(size.x - 1, maxi(a.x, b.x)) + 1):
			result.append(Vector2i(x, y))
	return result

static func rectangle_outline_cells(a: Vector2i, b: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var first := Vector2i(maxi(0, mini(a.x, b.x)), maxi(0, mini(a.y, b.y)))
	var last := Vector2i(mini(size.x - 1, maxi(a.x, b.x)), mini(size.y - 1, maxi(a.y, b.y)))
	if first.x > last.x or first.y > last.y: return result
	for x in range(first.x, last.x + 1):
		result.append(Vector2i(x, first.y))
		if last.y != first.y: result.append(Vector2i(x, last.y))
	for y in range(first.y + 1, last.y):
		result.append(Vector2i(first.x, y))
		if last.x != first.x: result.append(Vector2i(last.x, y))
	return result
