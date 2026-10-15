## Pure visibility rules on validated scene data; no editor or rendering dependencies.
class_name CharacterVision extends RefCounted

const DIRECTIONS := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}
const ANGLE_EPSILON_DEGREES := 1e-9

static func blocking_cells(document: SceneDocument, layer: int) -> Dictionary[Vector2i, bool]:
	var blocked: Dictionary[Vector2i, bool] = {}
	for id in document.ids():
		var node := document.node(id)
		if node.type != &"terrain": continue
		if node.props.kind.is_empty() or not node.props.independent_occupy or (node.props.collision_layer & layer) == 0: continue
		for cell in node.props.cells: blocked[cell] = true
	return blocked

static func cells(document: SceneDocument, character_id: String) -> Dictionary[Vector2i, bool]:
	var character := document.node(character_id)
	return compute(document.grid_size(), character, blocking_cells(document, character.props.collision_layer))

static func compute(size: Vector2i, character: SceneNode, blocked: Dictionary) -> Dictionary[Vector2i, bool]:
	var origin: Vector2i = character.props.position
	var distance: int = character.props.vision_range
	var awareness: int = character.props.awareness_range
	var angle: int = character.props.vision_angle
	var direction: Vector2i = DIRECTIONS[character.props.facing]
	var cosine := cos(deg_to_rad(angle * 0.5 + ANGLE_EPSILON_DEGREES))
	var extent := maxi(distance, awareness)
	var result: Dictionary[Vector2i, bool] = {}
	for y in range(maxi(0, origin.y - extent), mini(size.y, origin.y + extent + 1)):
		for x in range(maxi(0, origin.x - extent), mini(size.x, origin.x + extent + 1)):
			var target := Vector2i(x, y)
			var delta := target - origin
			var squared := delta.x * delta.x + delta.y * delta.y
			var near := maxi(absi(delta.x), absi(delta.y)) <= awareness
			if not near:
				if squared > distance * distance: continue
				var dot := delta.x * direction.x + delta.y * direction.y
				if angle != 360 and dot < sqrt(squared) * cosine: continue
			if line_visible(origin, target, blocked): result[target] = true
	result.make_read_only()
	return result

## Compare the next x/y boundary times as integer cross products, including exact ties.
static func line_visible(origin: Vector2i, target: Vector2i, blocked: Dictionary) -> bool:
	var delta := target - origin
	var dx := absi(delta.x)
	var dy := absi(delta.y)
	var step_x := Vector2i(signi(delta.x), 0)
	var step_y := Vector2i(0, signi(delta.y))
	var cell := origin
	var crossed_x := 0
	var crossed_y := 0
	while cell != target:
		var next_x := (2 * crossed_x + 1) * dy
		var next_y := (2 * crossed_y + 1) * dx
		if dy == 0 or (dx != 0 and next_x < next_y):
			cell += step_x
			crossed_x += 1
		elif dx == 0 or next_y < next_x:
			cell += step_y
			crossed_y += 1
		else:
			# The two off-line cells close a diagonal gap only when both are blocking.
			if blocked.has(cell + step_x) and blocked.has(cell + step_y): return false
			cell += step_x + step_y
			crossed_x += 1
			crossed_y += 1
		if cell != target and blocked.has(cell): return false
	return true
