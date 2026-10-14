class_name SelectTool extends CanvasTool

func press(_cell: Vector2i, _image_point: Vector2) -> void:
	if context != null and context.cell_target() == null: context.select("grid")
