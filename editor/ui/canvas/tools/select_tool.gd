class_name SelectTool extends CanvasTool

func press(_cell: Vector2i, _image_point: Vector2) -> void:
	if context != null and context.selected_node().type != &"terrain": context.select("grid")
