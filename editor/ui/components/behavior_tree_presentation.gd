## Shared registered presentation for the editor tree and runtime path.
class_name BehaviorTreePresentation extends RefCounted

const NAMES := {"selector": "Selector", "sequence": "Sequence", "invert": "Invert", "force_success": "Force success",
	"timeout": "Timeout", "cooldown": "Cooldown", "see_enemy": "See enemy", "has_memory": "Has memory",
	"at": "At", "carrying": "Carrying", "move_to": "Move to", "patrol": "Patrol", "chase": "Chase",
	"flee": "Flee", "wait": "Wait", "act": "Act", "forget": "Forget"}
const GROUPS := {"Composites": ["selector", "sequence"], "Decorators": ["invert", "force_success", "timeout", "cooldown"],
	"Conditions": ["see_enemy", "has_memory", "at", "carrying"], "Actions": ["move_to", "patrol", "chase", "flee", "wait", "act", "forget"]}
const TARGET_NAMES := ["Cell", "Home", "Last enemy"]

static func create(type: String) -> Dictionary:
	var node := {"type": type}
	for parameter in BehaviorTreeData.PARAMETERS[type]:
		match parameter:
			"ticks": node[parameter] = 1 if type == "wait" else 10
			"max_distance": node[parameter] = 0
			"key": node[parameter] = "last_enemy"
			"target": node[parameter] = "home"
			"action": node[parameter] = "wait"
	if type in BehaviorTreeData.BRANCHES: node["children"] = []
	return node

static func summary(node: Dictionary) -> String:
	var values := PackedStringArray()
	for field in BehaviorTreeData.PARAMETERS[node.type]:
		match field:
			"ticks": values.append("%d tick" % node.ticks)
			"max_distance": values.append(UiText.t("unlimited distance") if node.max_distance == 0 else UiText.t("distance <= %d") % node.max_distance)
			"target": values.append("(%d, %d)" % [node.cell.x, node.cell.y] if node.target == "cell" else TARGET_NAMES[BehaviorTreeData.TARGETS.find(node.target)])
			_: values.append(node[field])
	return NAMES[node.type] + (" · " + " · ".join(values) if not values.is_empty() else "")
