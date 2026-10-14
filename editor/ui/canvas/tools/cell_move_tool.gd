## Only the selected endpoint is previewed; release commits one property edit.
class_name CellMoveTool extends CanvasTool

var _property := ""
var _cell := Vector2i.ZERO

func hint() -> String:
	var node := context.selected_node()
	return "移动 · 拖动 S 或 E 标记 · Esc 取消" if view.document.is_visible(node.id) else "当前对象已隐藏"

func cursor() -> Control.CursorShape:
	return Control.CURSOR_MOVE

func press(cell: Vector2i, _image_point: Vector2) -> void:
	var id := context.selected_id()
	if not view.document.is_visible(id): return
	var marker := view.scene.marker_at(cell, id)
	if marker.is_empty(): return
	_property = marker.property
	_cell = cell
	active = true

func drag(cell: Vector2i, _image_point: Vector2) -> void:
	if active and CellShapes.contains(view.document.grid_size(), cell): _cell = cell

func release(cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	if CellShapes.contains(view.document.grid_size(), cell) and view.canvas_rect().has_point(view.image_to_canvas(image_point) + MapView.ORIGIN):
		var node_id := context.selected_id()
		var property := _property
		context.edit("移动端点", func(tx: SceneTransaction) -> void: tx.set_value(node_id, property, cell))
	cancel()

func preview_markers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not active: return result
	for marker in CellMarkers.for_node(context.selected_node()):
		if marker.property == _property:
			marker.cell = _cell
			result.append(marker)
	return result

func cancel() -> void:
	active = false
	_property = ""
