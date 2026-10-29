class_name LogicFixture extends RefCounted

static func populate(tx: SceneTransaction) -> void:
	tx.set_value("signalFormatOut", "fields", [{"key": "text", "value": "默认"}, {"key": "empty", "value": ""}])
	tx.set_value("rule_1", "max_runs", 3)
	tx.set_value("rule_1", "when", [
		{"type": "picked_up", "object": "object"}, {"type": "destroyed", "target": "terrain"},
		{"type": "enemy_enter", "detector": "camera"}, {"type": "enemy_exit", "detector": "detection"},
		{"type": "area_enter", "area": "area"}, {"type": "area_exit", "area": "area"},
		{"type": "eliminated", "character": "character"}, {"type": "every", "ticks": 7}])
	tx.set_value("rule_1", "conditions", [{"type": "actor_faction", "faction": "blue"}, {"type": "actor_is", "character": "character"}, {"type": "actor_carries", "object": "object"}])
	tx.set_value("rule_1", "actions", [{"type": "open", "terrain": "terrain"}, {"type": "close", "terrain": "terrain"},
		{"type": "signal", "target": "signalFormatOut", "payload": {"fields": [{"key": "text", "value": "警报测试"}, {"key": "empty", "value": ""}]}},
		{"type": "signal", "target": "signalFormatOut", "payload": {"fields": [{"key": "text", "value": "任务😀"}, {"key": "empty", "value": ""}]}}])
