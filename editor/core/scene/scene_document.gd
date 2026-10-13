class_name SceneDocument extends RefCounted

var uid: String
var _nodes: Dictionary = {}
var _order := PackedStringArray()
var _revision := 0

static func create(name: String, basemap_path: String, image_size: Vector2i, measure_start: Vector2,
		measure_end: Vector2, real_length_m: float, cell_m: float, columns: int, rows: int) -> SceneDocument:
	var document := SceneDocument.new()
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	document.uid = "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20)]
	for fixed in NodeTypes.FIXED_NODES:
		var item := NodeTypes.new_node(fixed.type, fixed.id, fixed.parent)
		item.revision = document.next_revision()
		document.put_node(item)
	document.node("map").props.name = name
	var image := document.node("image")
	image.props.path = basemap_path
	image.props.size = image_size
	image.props.measure_start = measure_start
	image.props.measure_end = measure_end
	image.props.real_length_m = real_length_m
	var grid := document.node("grid")
	grid.props.cell_m = cell_m
	grid.props.columns = columns
	grid.props.rows = rows
	for id in document.ids(): document.node(id).freeze()
	return document

func node(id: String) -> SceneNode:
	return _nodes[id] if _nodes.has(id) else null

func has(id: String) -> bool:
	return _nodes.has(id)

func ids() -> PackedStringArray:
	return _order.duplicate()

func children(id: String) -> PackedStringArray:
	var result := PackedStringArray()
	for key in _order:
		if node(key).parent == id: result.append(key)
	return result

func is_visible(id: String) -> bool:
	while not id.is_empty():
		var item := node(id)
		if supports_visibility(id) and not item.props.visible: return false
		id = item.parent
	return true

func supports_visibility(id: String) -> bool:
	return NodeTypes.has_prop(node(id).type, "visible")

func display_name() -> String:
	return node("map").props.name

func grid_size() -> Vector2i:
	var grid := node("grid")
	return Vector2i(grid.props.columns, grid.props.rows)

func meters_per_pixel() -> float:
	var image := node("image")
	return image.props.real_length_m / image.props.measure_start.distance_to(image.props.measure_end)

func cell_px() -> float:
	return node("grid").props.cell_m / meters_per_pixel()

func next_revision() -> int:
	_revision += 1
	return _revision

func put_node(item: SceneNode, index := -1) -> void:
	if not has(item.id):
		var position := index
		if position == -1:
			var fixed_position := 0
			for fixed in NodeTypes.FIXED_NODES:
				if fixed.id == item.id:
					position = fixed_position
					break
				if has(fixed.id): fixed_position += 1
		if position == -1: _order.append(item.id)
		else: _order.insert(position, item.id)
	_nodes[item.id] = item
	_revision = maxi(_revision, item.revision)

func remove_node(id: String) -> int:
	var index := _order.find(id)
	_order.remove_at(index)
	_nodes.erase(id)
	return index

func overlay(replaced: Dictionary, removed: PackedStringArray) -> SceneDocument:
	var view := SceneDocument.new()
	view.uid = uid
	view._nodes = _nodes.duplicate()
	view._order = _order.duplicate()
	view._revision = _revision
	for id in removed: view.remove_node(id)
	for id in replaced: view.put_node(replaced[id])
	return view
