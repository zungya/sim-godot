## Calibration uses source-image pixels, never screen pixels or preset terrain.
class_name GridCalibration
extends RefCounted

const MAX_CELLS := 10000

static func calculate(image_size: Vector2, measured_px: float, real_m: float, cell_m: float) -> Dictionary:
	if not image_size.is_finite() or image_size.x <= 0 or image_size.y <= 0:
		return {"ok": false, "error": "Invalid basemap dimensions."}
	if not is_finite(measured_px) or measured_px <= 0:
		return {"ok": false, "error": "Measure a line on the basemap first."}
	if not is_finite(real_m) or real_m <= 0 or not is_finite(cell_m) or cell_m <= 0:
		return {"ok": false, "error": "Real length and cell length must both be numbers greater than 0."}
	var meters_per_pixel := real_m / measured_px
	var cell_px := cell_m / meters_per_pixel
	if not is_finite(cell_px) or cell_px <= 0:
		return {"ok": false, "error": "Scale is outside the computable range; adjust the lengths."}
	# Round upwards independently so the final row and column cover the entire image.
	var columns := ceilf(image_size.x / cell_px)
	var rows := ceilf(image_size.y / cell_px)
	var count := columns * rows
	if not is_finite(count) or count > MAX_CELLS:
		var amount := "too many" if not is_finite(count) else "%.0f" % count
		return {"ok": false, "error": "Estimated %s cells exceed the 10,000-cell limit. Increase the cell length or adjust the real length; no grid preview was generated." % amount}
	return {"ok": true, "w": int(columns), "h": int(rows), "cell": cell_px,
		"cell_m": cell_m, "meters_per_pixel": meters_per_pixel, "count": int(count)}
