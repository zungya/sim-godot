## Discrete cell-index rulers use the same camera and calibrated cell spacing.
class_name MapRuler
extends Control

var view: MapView
@export var horizontal := true

func _draw() -> void:
	if view == null or not view.has_grid():
		return
	draw_rect(Rect2(Vector2.ZERO, size), EditorStyle.PANEL_DK)
	var cell_screen := view.document.cell_px() * view.zoom
	var stride := 1
	while cell_screen * stride < 14:
		stride *= 2
	var camera := view.cam.x if horizontal else view.cam.y
	var origin := MapView.ORIGIN.x if horizontal else MapView.ORIGIN.y
	var length := size.x if horizontal else size.y
	var start := floori(-camera / cell_screen / stride) * stride
	var end := ceili((length - origin - camera) / cell_screen)
	for index in range(start, end + 1, stride):
		var position_px := view.grid_axis_position(index, horizontal)
		if position_px < origin:
			continue
		var major := posmod(index, stride * 5) == 0
		var color := Color("697388") if major else Color("495164")
		if horizontal:
			draw_line(Vector2(position_px, 8 if major else 13), Vector2(position_px, 19), color)
			if major:
				draw_string(get_theme_default_font(), Vector2(position_px + 3, 10), str(index), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, EditorStyle.TEXT_DIM)
		else:
			draw_line(Vector2(8 if major else 13, position_px), Vector2(19, position_px), color)
			if major:
				draw_set_transform(Vector2(12, position_px - 3), -PI / 2)
				draw_string(get_theme_default_font(), Vector2.ZERO, str(index), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, EditorStyle.TEXT_DIM)
				draw_set_transform(Vector2.ZERO)
