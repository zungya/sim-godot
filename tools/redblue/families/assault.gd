class_name RedblueAssault extends RefCounted

static func build(tx: SceneTransaction, layout: Dictionary, spec: Dictionary, _rng: RandomNumberGenerator) -> Dictionary:
	tx.set_value("map", "interaction_rule", "fps")
	tx.set_value("map", "fps_health", 4)
	var root := {"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0},
			{"type": "selector", "children": [{"type": "act", "action": "attack"}, {"type": "chase"}]}]},
		{"type": "sequence", "children": [{"type": "move_to", "target": "home"}, {"type": "wait", "ticks": 1}]}]}
	var roles := RedblueBuild.goal(tx, layout, "红方占领", [{"type": "actor_faction", "faction": "red"}])
	roles["blue"] = RedblueBuild.guards(tx, layout, spec, root)
	return roles
