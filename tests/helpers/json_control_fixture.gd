## Godot String cannot contain U+0000; cover every representable ASCII control.
class_name JsonControlFixture extends RefCounted

static func text(line_breaks := false) -> String:
	var result := "中文😀\\v\\u0001\"\\/"
	for code in range(1, 32):
		if not line_breaks and code in [10, 13]: continue
		result += "a" + String.chr(code) + "b"
	return result

static func document() -> SceneDocument:
	return SimulationFixture.create([Vector2i.ONE], func(tx: SceneTransaction) -> void:
		tx.set_value("map", "name", "地图" + text())
		tx.set_value("character", "name", "角色" + text())
		var event := SimulationFixture.signal_text(tx, text())
		var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
		tx.set_value(timer, "actions", [event]), [], ["formatInput"])
