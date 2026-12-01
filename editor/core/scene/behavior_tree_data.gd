## Behavior-tree text/runtime boundary and canonical field order; no execution state.
class_name BehaviorTreeData extends RefCounted

const PARAMETERS := {"selector": [], "sequence": [], "invert": [], "force_success": [],
	"timeout": ["ticks"], "cooldown": ["ticks"], "see_enemy": ["max_distance"],
	"has_memory": ["key"], "at": ["target"], "carrying": [], "move_to": ["target"],
	"patrol": [], "chase": [], "flee": [], "wait": ["ticks"], "act": ["action"], "forget": ["key"]}
const BRANCHES := ["selector", "sequence", "invert", "force_success", "timeout", "cooldown"]
const TARGETS := ["cell", "home", "last_enemy"]

static func check(value: Variant, json := false) -> Dictionary:
	return _check(value, json, "", 1, [0])

static func _check(value: Variant, json: bool, path: String, depth: int, count: Array) -> Dictionary:
	count[0] += 1
	if count[0] > 200: return _issue("PROPERTY_RANGE", "A behavior tree can contain at most 200 nodes", path)
	if depth > 16: return _issue("PROPERTY_RANGE", "Behavior tree depth must not exceed 16 levels", path)
	if not value is Dictionary: return _issue("PROPERTY_TYPE", "Behavior tree node must be an object", path)
	if not value.has("type"): return _issue("MISSING_PROPERTY", "Behavior tree node is missing type", path + ".type")
	if typeof(value.type) != TYPE_STRING or not PARAMETERS.has(value.type): return _issue("PROPERTY_RANGE", "Unknown behavior tree node type", path + ".type")
	var fields: Array = ["type"] + PARAMETERS[value.type]
	if value.type in ["at", "move_to"] and value.has("target"):
		if typeof(value.target) != TYPE_STRING or value.target not in TARGETS: return _issue("PROPERTY_RANGE", "Target must be cell, home or last_enemy", path + ".target")
		if value.target == "cell": fields.append("cell")
	if value.type in BRANCHES: fields.append("children")
	for field in fields:
		if not value.has(field): return _issue("MISSING_PROPERTY", "Behavior tree node is missing " + field, path + "." + field)
	for field in value:
		if field not in fields: return _issue("UNKNOWN_PROPERTY", "Behavior tree node contains an unknown field: " + str(field), path + "." + str(field))
	for field in PARAMETERS[value.type]:
		var param: Variant = value[field]
		var here: String = path + "." + field
		match field:
			"ticks", "max_distance":
				if typeof(param) != TYPE_INT: return _issue("PROPERTY_TYPE", "Parameter must be an integer", here)
				if param < (1 if field == "ticks" else 0) or param > 10000: return _issue("PROPERTY_RANGE", "Parameter is outside the allowed range", here)
			"key":
				if typeof(param) != TYPE_STRING or param != "last_enemy": return _issue("PROPERTY_RANGE", "Memory key must be last_enemy", here)
			"action":
				if typeof(param) != TYPE_STRING or param not in PropertySpec.ACTION_NAMES + InteractionRules.action_names(): return _issue("PROPERTY_RANGE", "Unknown action", here)
	if "cell" in fields:
		var cell: Variant = value.cell
		if json:
			if not cell is Array or cell.size() != 2: return _issue("PROPERTY_TYPE", "Cell must contain two integers", path + ".cell")
			for index in 2:
				if typeof(cell[index]) != TYPE_INT: return _issue("PROPERTY_TYPE", "Cell components must be integers", path + ".cell[%d]" % index)
				if cell[index] < 0 or cell[index] > 2147483647: return _issue("PROPERTY_RANGE", "Cell component is outside the allowed range", path + ".cell[%d]" % index)
		else:
			if typeof(cell) != TYPE_VECTOR2I: return _issue("PROPERTY_TYPE", "Cell must use integer coordinates", path + ".cell")
			if cell.x < 0 or cell.y < 0: return _issue("PROPERTY_RANGE", "Cell coordinates must be nonnegative", path + ".cell")
	if "children" in fields:
		if not value.children is Array: return _issue("PROPERTY_TYPE", "children must be an array", path + ".children")
		if value.type not in ["selector", "sequence"] and value.children.size() > 1: return _issue("PROPERTY_RANGE", "A decorator can have at most one child", path + ".children")
		for index in value.children.size():
			var issue := _check(value.children[index], json, path + ".children[%d]" % index, depth + 1, count)
			if not issue.is_empty(): return issue
	return {}

static func ordered(tree: Dictionary, to_json: bool, from_json := false) -> Dictionary:
	var result := {"type": tree.type}
	for field in PARAMETERS[tree.type]: result[field] = tree[field]
	if tree.type in ["at", "move_to"] and tree.target == "cell": result["cell"] = [tree.cell.x, tree.cell.y] if to_json else (Vector2i(tree.cell[0], tree.cell[1]) if from_json else tree.cell)
	if tree.type in BRANCHES:
		result["children"] = []
		for child in tree.children: result.children.append(ordered(child, to_json, from_json))
	return result

static func cells(tree: Dictionary, path := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if tree.type in ["at", "move_to"] and tree.target == "cell": result.append({"cell": tree.cell, "path": path + ".cell"})
	if tree.type in BRANCHES:
		for index in tree.children.size(): result.append_array(cells(tree.children[index], path + ".children[%d]" % index))
	return result

static func freeze(tree: Dictionary) -> void:
	if tree.type in BRANCHES:
		for child in tree.children: freeze(child)
		tree.children.make_read_only()
	tree.make_read_only()

static func _issue(code: String, message: String, path: String) -> Dictionary:
	return {"code": code, "message": message, "path": path}
