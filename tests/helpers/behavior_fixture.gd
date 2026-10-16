class_name BehaviorFixture extends RefCounted

static func assign(tx: SceneTransaction, actor: String) -> void:
	if not tx.preview().has("behaviorTree"): tx.add_node("behavior", &"behaviorTree")
	tx.set_value(actor, "behavior", "behaviorTree")
	tx.set_value(actor, "controller", "behaviorTree")

static func all_nodes() -> Dictionary:
	return {"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 12}, {"type": "has_memory", "key": "last_enemy"}, {"type": "at", "target": "cell", "cell": Vector2i(3, 2)}, {"type": "carrying"}]},
		{"type": "invert", "children": [{"type": "move_to", "target": "home"}]},
		{"type": "force_success", "children": [{"type": "patrol"}]},
		{"type": "timeout", "ticks": 7, "children": [{"type": "chase"}]},
		{"type": "cooldown", "ticks": 9, "children": [{"type": "flee"}]},
		{"type": "wait", "ticks": 3}, {"type": "act", "action": "pick"}, {"type": "forget", "key": "last_enemy"}]}

static func populate(tx: SceneTransaction) -> void:
	assign(tx, "character")
	tx.set_value("behaviorTree", "root", all_nodes())
	tx.set_value("character", "observation_level", "global")
	tx.set_value("character", "route", [{"cell": Vector2i(3, 4), "wait": 2}, {"cell": Vector2i(6, 5), "wait": 0}])
	tx.set_value("character", "route_mode", "pingpong")
