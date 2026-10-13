## Dragging only previews; release commits one transaction, including brush erase.
class_name TerrainPaintTool extends CanvasTool

var _mode: StringName
var _start := Vector2i.ZERO
var _last := Vector2i(-1, -1)
var _pending := {}
var _preview := {}

func _init(mode: StringName = &"brush") -> void:
	_mode = mode

func hint() -> String:
	var item := context.selected_node()
	if item == null or item.type != &"terrain": return ""
	if not view.document.is_visible(item.id): return super.hint()
	return CanvasTools.title(id) + ("（未加载地形）" if not _erasing() and item.props.kind.is_empty() else "")

func cursor() -> Control.CursorShape:
	return Control.CURSOR_CROSS

func press(cell: Vector2i, image_point: Vector2) -> void:
	var item := context.selected_node()
	if not view.document.is_visible(item.id) or not TerrainRules.contains(view.document.grid_size(), cell): return
	view.clear_notice()
	_pending.clear()
	active = true
	_start = cell
	_last = cell
	drag(cell, image_point)

func drag(cell: Vector2i, _image_point: Vector2) -> void:
	if not active: return
	var size := view.document.grid_size()
	cell = cell.clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var cells: Array[Vector2i]
	match _mode:
		&"line": cells = TerrainRules.line_cells(_start, cell, size)
		&"rect", &"erase_rect": cells = TerrainRules.rectangle_cells(_start, cell, size)
		&"rect_outline": cells = TerrainRules.rectangle_outline_cells(_start, cell, size)
		_: cells = TerrainRules.line_cells(_last if _last.x >= 0 else cell, cell, size)
	if _mode in [&"line", &"rect", &"rect_outline", &"erase_rect"]: _pending.clear()
	for candidate in cells: _pending[candidate] = true
	if not _erasing() and _reject_conflict(): return
	_preview = context.selected_node().props.cells.duplicate()
	for candidate in _pending:
		if _erasing(): _preview.erase(candidate)
		else: _preview[candidate] = true
	preview_active = true
	_last = cell
	view.refresh_hint()
	view.scene.queue_redraw()

func release(cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	if view.canvas_rect().has_point(view.image_to_canvas(image_point) + MapView.ORIGIN): drag(cell, image_point)
	if not active: return
	var cells: Array[Vector2i] = []
	cells.assign(_pending.keys())
	var node_id := context.selected_id()
	# Capture gesture values before document_edited cancels the tool synchronously.
	var add: Array[Vector2i] = []
	var remove: Array[Vector2i] = []
	if _erasing(): remove = cells
	else: add = cells
	context.edit("绘制地形", SceneOps.edit_cells.bind(node_id, add, remove))
	cancel()

func cancel() -> void:
	active = false
	preview_active = false
	_last = Vector2i(-1, -1)
	_pending.clear()
	_preview.clear()
	view.refresh_hint()
	view.scene.queue_redraw()

func leave_canvas() -> void:
	_last = Vector2i(-1, -1)

func preview_cells() -> Dictionary:
	return _preview

func selection_count() -> int:
	return _preview.size() if preview_active else super.selection_count()

func _erasing() -> bool:
	return _mode in [&"erase", &"erase_rect"]

func _reject_conflict() -> bool:
	var item := context.selected_node()
	var conflict := TerrainRules.occupancy_conflict(view.document, item.id, _pending, item.props.kind, item.props.collision_layer)
	if conflict.is_empty(): return false
	cancel()
	var cell: Vector2i = conflict.cell
	view.show_notice("已拒绝：<%d, %d> 的 Layer %d 已被「%s」占用" % [cell.x, cell.y, conflict.layer, conflict.other_name])
	return true
