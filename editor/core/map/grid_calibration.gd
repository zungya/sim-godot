## Calibration uses source-image pixels, never screen pixels or preset terrain.
class_name GridCalibration
extends RefCounted

const MAX_CELLS := 10000

static func calculate(image_size: Vector2, measured_px: float, real_m: float, cell_m: float) -> Dictionary:
	if not image_size.is_finite() or image_size.x <= 0 or image_size.y <= 0:
		return {"ok": false, "error": "底图尺寸无效。"}
	if not is_finite(measured_px) or measured_px <= 0:
		return {"ok": false, "error": "请先在底图上测量一条直线。"}
	if not is_finite(real_m) or real_m <= 0 or not is_finite(cell_m) or cell_m <= 0:
		return {"ok": false, "error": "真实长度和单元格长度都必须是大于 0 的数值。"}
	var meters_per_pixel := real_m / measured_px
	var cell_px := cell_m / meters_per_pixel
	if not is_finite(cell_px) or cell_px <= 0:
		return {"ok": false, "error": "比例超出可计算范围，请调整长度。"}
	# Round upwards independently so the final row and column cover the entire image.
	var columns := ceilf(image_size.x / cell_px)
	var rows := ceilf(image_size.y / cell_px)
	var count := columns * rows
	if not is_finite(count) or count > MAX_CELLS:
		var amount := "过多" if not is_finite(count) else "%.0f" % count
		return {"ok": false, "error": "预计 %s 个单元格，超过 10,000 上限。请增大单元格长度或调整真实长度；不生成网格预览。" % amount}
	return {"ok": true, "w": int(columns), "h": int(rows), "cell": cell_px,
		"cell_m": cell_m, "meters_per_pixel": meters_per_pixel, "count": int(count)}

static func make_draft(path: String, texture: Texture2D) -> Dictionary:
	return {"name": path.get_file().get_basename(), "image_path": path, "image_texture": texture,
		"image_size": Vector2(texture.get_width(), texture.get_height()), "image_offset": Vector2.ZERO,
		"w": 0, "h": 0, "cell": 0.0, "cell_m": 1.0, "meters_per_pixel": 0.0,
		"grid_visible": false, "visibility": {}, "scene_items": []}
