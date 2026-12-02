## Pending placement belongs to EditorContext, including the first jump endpoint.
class_name PlacementTool extends CanvasTool

func hint() -> String:
	var pending := context.placement
	return UiText.t("Click a cell to place %s %s - Esc cancels") % [pending.type, pending.properties[pending.points.size()].label]

func cursor() -> Control.CursorShape:
	return Control.CURSOR_CROSS

func press(_cell: Vector2i, _image_point: Vector2) -> void:
	active = true

func release(cell: Vector2i, image_point: Vector2) -> void:
	active = false
	if view.canvas_rect().has_point(view.image_to_canvas(image_point) + MapView.ORIGIN): context.place_cell(cell)

func preview_markers() -> Array[Dictionary]:
	var pending := context.placement
	var result: Array[Dictionary] = []
	for index in pending.points.size():
		result.append(CellMarkers.at(pending.type, pending.properties[index].name, pending.points[index]))
	if view.scene.hover.x >= 0:
		result.append(CellMarkers.at(pending.type, pending.properties[pending.points.size()].name, view.scene.hover))
	return result
