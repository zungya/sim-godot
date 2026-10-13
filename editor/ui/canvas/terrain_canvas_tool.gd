## Dragging only previews; release commits one transaction, including brush erase.
class_name TerrainCanvasTool extends RefCounted

var active := false
var _view: MapView
var _start := Vector2i.ZERO
var _last := Vector2i(-1, -1)
var _pending := {}

func _init(view: MapView) -> void:
	_view = view

func selected_item() -> SceneNode:
	if _view.context == null: return null
	var item := _view.context.selected_node()
	return item if item != null and item.type == &"terrain" else null

func can_edit() -> bool:
	var item := selected_item()
	return item != null and _view.document.is_visible(item.id) and _view.interaction in ToolbarPanel.TOOL_ORDER.slice(1)

func begin(point: Vector2) -> void:
	var cell := _cell_at(point)
	if not can_edit() or not TerrainRules.contains(_view.document.grid_size(), cell): return
	_view.clear_terrain_notice()
	_pending.clear()
	active = true
	_start = cell
	_last = cell
	update(point)

func update(point: Vector2) -> void:
	if not active: return
	var size := _view.document.grid_size()
	var cell := _cell_at(point).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var erase := _view.interaction in ["terrain_erase", "terrain_erase_rect"]
	var anchored := _view.interaction in ["terrain_line", "terrain_rect", "terrain_rect_outline", "terrain_erase_rect"]
	var cells: Array[Vector2i]
	match _view.interaction:
		"terrain_line": cells = TerrainRules.line_cells(_start, cell, size)
		"terrain_rect", "terrain_erase_rect": cells = TerrainRules.rectangle_cells(_start, cell, size)
		"terrain_rect_outline": cells = TerrainRules.rectangle_outline_cells(_start, cell, size)
		_: cells = TerrainRules.line_cells(_last if _last.x >= 0 else cell, cell, size)
	if anchored: _pending.clear()
	for candidate in cells: _pending[candidate] = true
	if not erase and _reject_conflict(): return
	_view.scene.set_terrain_preview(_pending_cells(), erase)
	_last = cell
	_view.refresh_terrain_count()

func finish(point: Vector2) -> void:
	if not active: return
	if _view.canvas_rect().has_point(point): update(point)
	if not active: return
	var erase := _view.interaction in ["terrain_erase", "terrain_erase_rect"]
	var cells := _pending_cells()
	var id := selected_item().id
	# Capture gesture values before document_edited cancels the tool synchronously.
	var add: Array[Vector2i] = []
	var remove: Array[Vector2i] = []
	if erase: remove = cells
	else: add = cells
	_view.context.edit("绘制地形", SceneOps.edit_cells.bind(id, add, remove))
	cancel()

func cancel() -> void:
	active = false
	_last = Vector2i(-1, -1)
	_pending.clear()
	_view.scene.clear_terrain_preview()
	_view.refresh_terrain_count()

func leave_canvas() -> void:
	_last = Vector2i(-1, -1)

func _cell_at(point: Vector2) -> Vector2i:
	return _view.scene.canvas_pos_to_cell(_view.screen_to_canvas(point))

func _pending_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(_pending.keys())
	return cells

func _reject_conflict() -> bool:
	var item := selected_item()
	var conflict := TerrainRules.occupancy_conflict(_view.document, item.id, _pending, item.props.kind, item.props.collision_layer)
	if conflict.is_empty(): return false
	cancel()
	_view.show_terrain_conflict(conflict)
	return true
