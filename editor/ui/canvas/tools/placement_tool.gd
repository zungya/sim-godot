## Pending placement belongs to EditorContext, including the first jump endpoint.
class_name PlacementTool extends CanvasTool

func hint() -> String:
	var pending := context.placement
	return "点击单元格放置 %s 的%s · Esc 取消" % [pending.type, pending.properties[pending.points.size()].label]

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
		result.append({"node_id": "", "property": pending.properties[index].name, "cell": pending.points[index], "label": pending.properties[index].label.split(" ")[-1]})
	if view.scene.hover.x >= 0:
		result.append({"node_id": "", "property": pending.properties[pending.points.size()].name, "cell": view.scene.hover, "label": "camera" if pending.type == &"camera" else pending.properties[pending.points.size()].label.split(" ")[-1]})
	return result
