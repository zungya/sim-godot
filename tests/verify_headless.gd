## 图标与底图比例计算自检；任一失败都会返回非零退出码。
## 运行：godot --headless --path . -s res://tests/verify_headless.gd
extends SceneTree
var checks := 0
var failures := 0

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _init() -> void:
	for key in EIcons.IDS:
		var texture := EIcons.tex(key, 16)
		_check(texture != null and texture.get_size() == Vector2(16, 16), "Icon renders at requested dimensions: %s" % key)
	var calibrated := GridCalibration.calculate(Vector2(640, 480), 100, 10, 1)
	_check(calibrated.ok and calibrated.w == 64 and calibrated.h == 48 and is_equal_approx(calibrated.cell, 10), "Image pixels convert to real-world cell lengths")
	var rounded := GridCalibration.calculate(Vector2(641, 481), 100, 10, 1)
	_check(rounded.ok and rounded.w == 65 and rounded.h == 49, "Both axes round upwards to fully cover the image")
	_check(GridCalibration.calculate(Vector2(100, 100), 10, 10, 1).ok, "Exactly 10,000 cells are accepted")
	_check(not GridCalibration.calculate(Vector2(101, 100), 10, 10, 1).ok, "More than 10,000 cells are rejected before allocating a grid")
	for length in [0.0, -1.0, NAN, INF]:
		_check(not GridCalibration.calculate(Vector2(640, 480), 100, length, 1).ok, "Invalid real-world length is rejected")
	_check(not GridCalibration.calculate(Vector2(640, 480), 0, 10, 1).ok, "A measurement is required")
	print("Data/icon verification: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
