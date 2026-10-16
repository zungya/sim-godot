class_name BehaviorTemplates extends RefCounted

static func patrol_guard() -> Dictionary:
	return {"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "chase"}]},
		{"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "move_to", "target": "last_enemy"}, {"type": "forget", "key": "last_enemy"}]},
		{"type": "patrol"}]}

static func all() -> Dictionary:
	var stationary := patrol_guard()
	stationary.children[2] = {"type": "sequence", "children": [{"type": "move_to", "target": "home"}, {"type": "wait", "ticks": 1}]}
	return {"巡逻": {"type": "patrol"}, "巡逻守卫": patrol_guard(), "定点守卫": stationary,
		"逃跑者": {"type": "selector", "children": [{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "flee"}]}, {"type": "patrol"}]}}
