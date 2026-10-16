class_name SelectTool extends CanvasTool

func press(_cell: Vector2i, image_point: Vector2) -> void:
	if context == null: return
	var marker := view.scene.marker_at_point(view.image_to_canvas(image_point))
	if not marker.is_empty(): context.select(marker.node_id)
	else:
		var target := context.cell_target()
		if target == null or target.kind != &"cells": context.select("grid")
