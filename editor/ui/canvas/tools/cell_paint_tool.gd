## Dragging only previews; release commits one transaction, including brush erase.
class_name CellPaintTool extends CanvasTool

var _mode: StringName
var _start := Vector2i.ZERO
var _last := Vector2i(-1, -1)
var _pending := {}
var _preview := {}
var _target: CellTarget

func _init(mode: StringName = &"brush") -> void:
	_mode = mode

func hint() -> String:
	var target := context.cell_target()
	if target == null: return ""
	return CellRenderers.hint(context.selected_node(), view.document.is_visible(target.node_id), CanvasTools.title(id), _erasing())

func cursor() -> Control.CursorShape:
	return Control.CURSOR_CROSS

func press(cell: Vector2i, image_point: Vector2) -> void:
	var target := context.cell_target()
	if target == null or not view.document.is_visible(target.node_id) or not CellShapes.contains(view.document.grid_size(), cell): return
	view.clear_notice()
	_target = target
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
		&"line": cells = CellShapes.line_cells(_start, cell, size)
		&"rect", &"erase_rect": cells = CellShapes.rectangle_cells(_start, cell, size)
		&"rect_outline": cells = CellShapes.rectangle_outline_cells(_start, cell, size)
		_: cells = CellShapes.line_cells(_last if _last.x >= 0 else cell, cell, size)
	if _mode in [&"line", &"rect", &"rect_outline", &"erase_rect"]: _pending.clear()
	for candidate in cells: _pending[candidate] = true
	if not _erasing() and _reject_conflict(): return
	_preview = _target.cells(view.document).duplicate()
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
	var target := _target
	# Capture gesture values before document_edited cancels the tool synchronously.
	var add: Array[Vector2i] = []
	var remove: Array[Vector2i] = []
	if _erasing(): remove = cells
	else: add = cells
	context.edit(CellRenderers.edit_label(context.selected_node()), SceneOps.edit_cell_target.bind(target, add, remove))
	cancel()

func cancel() -> void:
	active = false
	preview_active = false
	_last = Vector2i(-1, -1)
	_pending.clear()
	_preview.clear()
	_target = null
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
	var conflict := CellOccupancy.conflict(view.document, _target, _pending)
	if conflict.is_empty(): return false
	cancel()
	var cell: Vector2i = conflict.cell
	view.show_notice(UiText.t("Rejected: <%d, %d> on Layer %d is occupied by \"%s\"") % [cell.x, cell.y, conflict.layer, conflict.other_name])
	return true
