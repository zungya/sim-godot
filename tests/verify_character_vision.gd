extends VerifySuite

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"

func _init() -> void: call_deferred("_run")

func _character(position := Vector2i(5, 5), facing := "up", distance := 5, angle := 90, awareness := 0) -> SceneNode:
	var node := NodeTypes.new_node(&"character", "character", "dynamicEntity")
	node.props.position = position
	node.props.facing = facing
	node.props.vision_range = distance
	node.props.vision_angle = angle
	node.props.awareness_range = awareness
	return node

func _candidates() -> void:
	var size := Vector2i(11, 11)
	var node := _character(Vector2i(5, 5), "up", 5, 90)
	var cells := CharacterVision.compute(size, node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {})
	check(cells.has(Vector2i(5, 5)) and cells.has(Vector2i(5, 0)) and cells.has(Vector2i(2, 2)) and cells.has(Vector2i(8, 2)) and not cells.has(Vector2i(1, 1)) and not cells.has(Vector2i(9, 2)) and not cells.has(Vector2i(5, 6)), "Cone includes origin, range and angle edges but rejects distant/outside/behind cells")
	for facing in CharacterVision.DIRECTIONS:
		node = _character(Vector2i(5, 5), facing, 3, 1)
		var direction: Vector2i = CharacterVision.DIRECTIONS[facing]
		cells = CharacterVision.compute(size, node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {})
		check(cells.size() == 4 and cells.has(node.props.position + direction * 3), "Narrow cone follows cardinal facing: " + facing)
	for angle in [89, 90, 91, 179, 180, 181, 269, 270, 271, 359, 360]:
		node = _character(Vector2i(5, 5), "up", 5, angle)
		cells = CharacterVision.compute(size, node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {})
		check(cells.has(Vector2i(6, 4)) == (angle >= 90) and cells.has(Vector2i(6, 5)) == (angle >= 180) and cells.has(Vector2i(6, 6)) == (angle >= 270) and cells.has(Vector2i(5, 6)) == (angle == 360), "Angle boundaries include exact diagonal, side and rear: %d" % angle)
	node = _character(Vector2i(5, 5), "up", 1, 1, 2)
	cells = CharacterVision.compute(size, node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {})
	check(cells.size() == 25 and cells.has(Vector2i(3, 7)) and not cells.has(Vector2i(5, 2)), "Awareness uses Chebyshev rings, includes diagonals/behind, and may exceed cone distance")
	node.props.awareness_range = 0
	check(CharacterVision.compute(size, node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {}).size() == 2, "Zero awareness leaves only origin and narrow cone")
	node = _character(Vector2i.ZERO, "down", 30, 360, 5)
	cells = CharacterVision.compute(Vector2i(4, 3), node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {})
	check(cells.size() == 12 and cells.is_read_only(), "Vision clips to the grid and returns a read-only result")
	node = _character(Vector2i(5, 5), "up", 5, 360)
	cells = CharacterVision.compute(size, node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {})
	check(cells.has(Vector2i(8, 9)) and not cells.has(Vector2i(9, 9)), "Full vision uses center-to-center Euclidean radius rather than a square")

func _lines() -> void:
	var wall := {Vector2i(2, 1): true}
	check(CharacterVision.line_visible(Vector2i(1, 1), Vector2i(2, 1), wall) and not CharacterVision.line_visible(Vector2i(1, 1), Vector2i(3, 1), wall), "A wall is visible but blocks cells directly behind it")
	check(CharacterVision.line_visible(Vector2i(2, 1), Vector2i(4, 1), wall) and CharacterVision.line_visible(Vector2i(2, 1), Vector2i(2, 1), wall), "Source and target blockers do not occlude their own endpoint")
	var corner := {Vector2i(1, 0): true, Vector2i(0, 1): true}
	check(not CharacterVision.line_visible(Vector2i.ZERO, Vector2i.ONE, corner) and not CharacterVision.line_visible(Vector2i.ONE, Vector2i.ZERO, corner), "Two touching diagonal blockers close the gap in both directions")
	corner.erase(Vector2i(0, 1))
	check(CharacterVision.line_visible(Vector2i.ZERO, Vector2i(4, 4), corner), "Touching one corner does not occlude the ray")
	check(not CharacterVision.line_visible(Vector2i.ZERO, Vector2i(4, 4), {Vector2i(2, 2): true}), "A diagonal blocker interior occludes a longer ray")
	check(not CharacterVision.line_visible(Vector2i.ZERO, Vector2i(3, 1), {Vector2i(2, 0): true, Vector2i(1, 1): true}), "Non-45-degree rays also detect exact corner ties")
	var node := _character(Vector2i.ZERO, "right", 5, 90, 2)
	var cells := CharacterVision.compute(Vector2i(6, 6), node.props.position, node.props.facing, node.props.vision_range, node.props.vision_angle, node.props.awareness_range, {Vector2i(1, 0): true, Vector2i(0, 1): true})
	check(cells.has(Vector2i(1, 0)) and cells.has(Vector2i(0, 1)) and not cells.has(Vector2i.ONE), "Awareness candidates obey the same corner occlusion")

# Independent oracle: clip the segment against open blocker rectangles, then inspect grid vertices.
func _reference(origin: Vector2i, target: Vector2i, blocked: Dictionary) -> bool:
	if origin == target: return true
	var start := Vector2(origin) + Vector2(0.5, 0.5)
	var delta := target - origin
	for cell: Vector2i in blocked:
		if cell == origin or cell == target: continue
		var lower := 0.0
		var upper := 1.0
		for axis in 2:
			if delta[axis] == 0:
				if start[axis] <= cell[axis] or start[axis] >= cell[axis] + 1: upper = -1
			else:
				var first := (cell[axis] - start[axis]) / delta[axis]
				var last := (cell[axis] + 1 - start[axis]) / delta[axis]
				lower = maxf(lower, minf(first, last))
				upper = minf(upper, maxf(first, last))
		if lower < upper - 1e-12: return false
	if delta.x == 0 or delta.y == 0: return true
	for y in range(mini(origin.y, target.y), maxi(origin.y, target.y) + 2):
		for x in range(mini(origin.x, target.x), maxi(origin.x, target.x) + 2):
			var vertex := Vector2i(2 * x, 2 * y) - (2 * origin + Vector2i.ONE)
			if vertex.x * delta.y != vertex.y * delta.x: continue
			var dot := vertex.x * delta.x + vertex.y * delta.y
			if dot <= 0 or dot >= 2 * (delta.x * delta.x + delta.y * delta.y): continue
			var a := Vector2i(x, y - 1) if delta.x * delta.y > 0 else Vector2i(x - 1, y - 1)
			var b := Vector2i(x - 1, y) if delta.x * delta.y > 0 else Vector2i(x, y)
			if blocked.has(a) and blocked.has(b): return false
	return true

func _oracle() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 4611951
	var failed: Array = []
	for index in 3000:
		var origin := Vector2i(random.randi_range(0, 8), random.randi_range(0, 8))
		var target := Vector2i(random.randi_range(0, 8), random.randi_range(0, 8))
		var blocked := {}
		for item in 9: blocked[Vector2i(random.randi_range(0, 8), random.randi_range(0, 8))] = true
		var actual := CharacterVision.line_visible(origin, target, blocked)
		if actual != _reference(origin, target, blocked) or actual != CharacterVision.line_visible(target, origin, blocked): failed.append([origin, target])
	check(failed.is_empty(), "3000 deterministic rays agree with independent segment clipping and reverse-direction symmetry: " + str(failed))

func _blockers() -> void:
	var doc := SceneDocument.create("Vision", ASSET, Vector2i(100, 100), Vector2.ZERO, Vector2(50, 0), 50, 1, 10, 10)
	var tx := SceneTransaction.new(doc, "Blocker fixture")
	var character := tx.add_node("dynamicEntity", &"character")
	tx.set_value(character.id, "position", Vector2i(1, 1))
	for type in [&"camera", &"object"]:
		var item := tx.add_node(NodeTypes.item_parent(type), type)
		tx.set_value(item.id, "position", Vector2i(2, 1))
		if type == &"camera": tx.set_value(item.id, "collision_layer", 2)
	var other := tx.add_node("dynamicEntity", &"character")
	tx.set_value(other.id, "position", Vector2i(3, 1))
	for kind in ["wall_preset", "entrance_preset", "ground_preset", ""]:
		var terrain := tx.add_node("staticEntity", &"terrain")
		if not kind.is_empty(): SceneOps.set_terrain_kind(tx, terrain.id, kind)
		tx.set_value(terrain.id, "cells", {Vector2i(5, tx.preview().children("staticEntity").size()): true})
	var errors := tx.validate()
	check(errors.is_empty(), "Vision blocker fixture is valid")
	tx.commit().apply(doc)
	var expected := {}
	for id in ["terrain", "terrain_2"]:
		for cell in doc.node(id).props.cells: expected[cell] = true
	check(CharacterVision.blocking_cells(doc, 2) == expected and CharacterVision.blocking_cells(doc, 0).is_empty(), "Only loaded independent terrain with matching layer blocks, never other entities")
	tx = SceneTransaction.new(doc, "Hidden blocker")
	tx.set_value("terrain", "visible", false)
	tx.set_value("terrain", "opacity", 0.0)
	check(tx.validate().is_empty(), "Hidden blocker edits preserve a valid scene")
	tx.commit().apply(doc)
	check(CharacterVision.blocking_cells(doc, 2) == expected, "Editor visibility and opacity do not alter terrain occlusion")
	tx = SceneTransaction.new(doc, "Open door and change layer")
	tx.set_value("terrain_2", "independent_occupy", false)
	tx.set_value("terrain", "collision_layer", 1 << 31)
	check(tx.validate().is_empty(), "Door/layer edits preserve a valid scene")
	tx.commit().apply(doc)
	check(CharacterVision.blocking_cells(doc, 2).is_empty() and CharacterVision.blocking_cells(doc, 1 << 31) == doc.node("terrain").props.cells, "Open doors stop blocking and the full 32nd layer bit works")
	var before := NodeCodec.text(doc.node("character"))
	check(CharacterVision.cells(doc, "character").has(Vector2i(1, 1)) and NodeCodec.text(doc.node("character")) == before, "Document visibility computation does not mutate the source model")

func _benchmark() -> void:
	var doc := SceneDocument.create("Vision benchmark", ASSET, Vector2i(1000, 1000), Vector2.ZERO, Vector2(500, 0), 500, 10, 100, 100)
	var tx := SceneTransaction.new(doc, "Benchmark fixture")
	tx.add_node("dynamicEntity", &"character")
	tx.set_value("character", "position", Vector2i(50, 50))
	tx.set_value("character", "vision_range", 30)
	tx.set_value("character", "vision_angle", 360)
	check(tx.validate().is_empty(), "Benchmark document is valid")
	tx.commit().apply(doc)
	for blocker_count in [0, 52]:
		if blocker_count > 0:
			tx = SceneTransaction.new(doc, "Benchmark wall")
			var terrain := tx.add_node("staticEntity", &"terrain")
			SceneOps.set_terrain_kind(tx, terrain.id, "wall_preset")
			var cells := {}
			for y in range(20, 81):
				if y % 7 != 0: cells[Vector2i(55, y)] = true
			tx.set_value(terrain.id, "cells", cells)
			check(tx.validate().is_empty(), "Benchmark wall is valid")
			tx.commit().apply(doc)
		var elapsed: Array = []
		var result: Dictionary
		for index in 7:
			var started := Time.get_ticks_usec()
			result = CharacterVision.cells(doc, "character")
			elapsed.append(Time.get_ticks_usec() - started)
		elapsed.sort()
		check(result.has(Vector2i(50, 50)), "Benchmark computes a valid result")
		print("Vision benchmark: 100x100, range 30, angle 360, ", blocker_count, " blockers; median ", elapsed[3], " us, min ", elapsed[0], " us, max ", elapsed[-1], " us (7 full computations, ", result.size(), " visible cells)")

func _run() -> void:
	_candidates()
	_lines()
	_oracle()
	_blockers()
	_benchmark()
	finish("Character vision")
