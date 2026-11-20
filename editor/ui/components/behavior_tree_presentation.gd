## Shared Chinese presentation for the editor tree and runtime path.
class_name BehaviorTreePresentation extends RefCounted

const NAMES := {"selector": "选择", "sequence": "顺序", "invert": "取反", "force_success": "强制成功",
	"timeout": "超时", "cooldown": "冷却", "see_enemy": "发现敌人", "has_memory": "有记忆",
	"at": "已到达", "carrying": "携带物品", "move_to": "前往", "patrol": "巡逻", "wander": "游走", "chase": "追击",
	"flee": "逃跑", "wait": "等待", "act": "执行动作", "forget": "忘记"}
const GROUPS := {"组合": ["selector", "sequence"], "装饰": ["invert", "force_success", "timeout", "cooldown"],
	"条件": ["see_enemy", "has_memory", "at", "carrying"], "动作": ["move_to", "patrol", "wander", "chase", "flee", "wait", "act", "forget"]}
const TARGET_NAMES := ["指定格子", "初始位置", "最后敌人位置"]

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
			"max_distance": values.append("不限距离" if node.max_distance == 0 else "距离 ≤ %d" % node.max_distance)
			"target": values.append("(%d, %d)" % [node.cell.x, node.cell.y] if node.target == "cell" else TARGET_NAMES[BehaviorTreeData.TARGETS.find(node.target)])
			_: values.append(node[field])
	return NAMES[node.type] + (" · " + " · ".join(values) if not values.is_empty() else "")
