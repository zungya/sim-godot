class_name RedbluePursuit extends RefCounted

static func build(tx: SceneTransaction, layout: Dictionary, spec: Dictionary, _rng: RandomNumberGenerator) -> Dictionary:
	tx.set_value("map", "interaction_rule", "capture")
	tx.set_value("map", "capture_catcher", "blue")
	var roles := RedblueBuild.goal(tx, layout, "红方逃脱", [{"type": "actor_faction", "faction": "red"}])
	roles["blue"] = RedblueBuild.guards(tx, layout, spec, BehaviorTemplates.patrol_guard())
	return roles
