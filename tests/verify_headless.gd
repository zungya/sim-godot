## 图标与底图比例计算自检；任一失败都会返回非零退出码。
## 运行：godot --headless --path . -s res://tests/verify_headless.gd
extends VerifySuite

func _init() -> void:
	for key in EIcons.IDS:
		var texture := EIcons.tex(key, 16)
		check(texture != null and texture.get_size() == Vector2(16, 16), "Icon renders at requested dimensions: %s" % key)
	var calibrated := GridCalibration.calculate(Vector2(640, 480), 100, 10, 1)
	check(calibrated.ok and calibrated.w == 64 and calibrated.h == 48 and is_equal_approx(calibrated.cell, 10), "Image pixels convert to real-world cell lengths")
	var rounded := GridCalibration.calculate(Vector2(641, 481), 100, 10, 1)
	check(rounded.ok and rounded.w == 65 and rounded.h == 49, "Both axes round upwards to fully cover the image")
	check(GridCalibration.calculate(Vector2(100, 100), 10, 10, 1).ok, "Exactly 10,000 cells are accepted")
	check(not GridCalibration.calculate(Vector2(101, 100), 10, 10, 1).ok, "More than 10,000 cells are rejected before allocating a grid")
	for length in [0.0, -1.0, NAN, INF]:
		check(not GridCalibration.calculate(Vector2(640, 480), 100, length, 1).ok, "Invalid real-world length is rejected")
	check(not GridCalibration.calculate(Vector2(640, 480), 0, 10, 1).ok, "A measurement is required")
	finish("Data/icon")
