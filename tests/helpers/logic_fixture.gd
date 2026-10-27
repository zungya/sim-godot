class_name LogicFixture extends RefCounted

static func populate(tx: SceneTransaction) -> void:
	tx.set_value("rule_1", "max_runs", 3)
	tx.set_value("rule_1", "when", [
		{"type": "picked_up", "object": "object"}, {"type": "destroyed", "target": "terrain"},
		{"type": "enemy_enter", "detector": "camera"}, {"type": "enemy_exit", "detector": "detection"},
		{"type": "area_enter", "area": "area"}, {"type": "area_exit", "area": "area"},
		{"type": "eliminated", "character": "character"}, {"type": "every", "ticks": 7}])
	tx.set_value("rule_1", "conditions", [{"type": "actor_faction", "faction": "blue"}, {"type": "actor_is", "character": "character"}, {"type": "actor_carries", "object": "object"}])
	tx.set_value("rule_1", "actions", [{"type": "open", "terrain": "terrain"}, {"type": "close", "terrain": "terrain"},
		{"type": "signal", "target": "noticeCli", "payload": {"message": "警报测试"}},
		{"type": "signal", "target": "signalCli", "payload": {"name": "任务😀", "fields": [{"key": "队伍", "value": "蓝方"}, {"key": "empty", "value": ""}]}}])
