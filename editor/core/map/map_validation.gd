class_name MapValidation
extends RefCounted

static func check(m: Dictionary) -> PackedStringArray:
	var issues := PackedStringArray()
	if not m.get("image_texture") is Texture2D:
		issues.append("缺少底图。")
	var cell := float(m.get("cell", 0))
	var w := int(m.get("w", 0))
	var h := int(m.get("h", 0))
	if not is_finite(cell) or cell <= 0 or w <= 0 or h <= 0:
		issues.append("网格尚未完成初始化。")
	elif float(w) * h > GridCalibration.MAX_CELLS:
		issues.append("单元格数量超过 10,000。")
	if float(m.get("cell_m", 0)) <= 0 or float(m.get("meters_per_pixel", 0)) <= 0:
		issues.append("缺少有效的实际长度比例。")
	return issues
