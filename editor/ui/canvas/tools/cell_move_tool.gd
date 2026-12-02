## Preview a single position or a hit endpoint; release commits one property edit.
class_name CellMoveTool extends CanvasTool

var _property := ""
var _cell := Vector2i.ZERO

func hint() -> String:
	var node := context.selected_node()
	if not view.document.is_visible(node.id): return UiText.t("This object is hidden")
	return UiText.t("Move - Click or drag to a destination cell - Esc cancels") if _single_point() else UiText.t("Move - Drag the S or E marker - Esc cancels")

func cursor() -> Control.CursorShape:
	return Control.CURSOR_MOVE

func press(cell: Vector2i, image_point: Vector2) -> void:
	var id := context.selected_id()
	if not view.document.is_visible(id): return
	if _single_point(): _property = context.cell_target().property
	else:
		var marker := view.scene.marker_at_point(view.image_to_canvas(image_point), id)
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
		context.edit(UiText.t("Move position") if _single_point() else UiText.t("Move endpoint"), func(tx: SceneTransaction) -> void: tx.set_value(node_id, property, cell))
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

func _single_point() -> bool:
	return CellTarget.all_for_node(context.selected_node(), false).size() == 1
