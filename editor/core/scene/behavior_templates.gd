class_name BehaviorTemplates extends RefCounted

static func patrol_guard() -> Dictionary:
	return {"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "chase"}]},
		{"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "move_to", "target": "last_enemy"}, {"type": "forget", "key": "last_enemy"}]},
		{"type": "patrol"}]}

static func all() -> Dictionary:
	var stationary := patrol_guard()
	stationary.children[2] = {"type": "sequence", "children": [{"type": "move_to", "target": "home"}, {"type": "wait", "ticks": 1}]}
	return {"Patrol": {"type": "patrol"}, "Patrol guard": patrol_guard(), "Stationary guard": stationary,
		"Fleeing actor": {"type": "selector", "children": [{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "flee"}]}, {"type": "patrol"}]}}
