## Registry, boundary validation and node-over-class resolution for temporary PD rules.
class_name AnalysisRules extends RefCounted

const MODULES := [preload("res://editor/core/analysis/types/pass.gd"),
	preload("res://editor/core/analysis/types/enter.gd"), preload("res://editor/core/analysis/types/destroy.gd"),
	preload("res://editor/core/analysis/types/vision_enter.gd"), preload("res://editor/core/analysis/types/camera_enter.gd")]
const TERRAIN_TARGETS := {"wall_preset": "All wall_preset", "entrance_preset": "All entrance_preset", "ground_preset": "All ground_preset", "floor_preset": "All floor_preset"}
var _types := {}

func _init(modules: Array = MODULES) -> void:
	for module in modules:
		var entry: AnalysisRuleType = module.new()
		assert(not _types.has(entry.id))
		_types[entry.id] = entry

func entries(node_type: String, include_dynamic := false) -> Array:
	return _types.values().filter(func(entry: AnalysisRuleType) -> bool: return node_type in entry.node_types and (include_dynamic or not entry.dynamic))

func find(id: String) -> AnalysisRuleType:
	return _types.get(id)

func validate(document: SceneDocument, rules: Variant) -> Array[Diagnostic]:
	var issues: Array[Diagnostic] = []
	if not rules is Array:
		issues.append(issue("rules", "PD 规则必须为数组"))
		return issues
	var identities := {}
	for index in rules.size():
		var path := "rules[%d]" % index
		var row: Variant = rules[index]
		if not row is Dictionary:
			issues.append(issue(path, "规则必须为对象"))
			continue
		var fields := ["type", "node_type", "target", "pd"]
		for key in row:
			if key not in fields: issues.append(issue(path + "." + str(key), "未知规则字段"))
		var valid := true
		for key in fields:
			if not row.has(key):
				issues.append(issue(path + "." + key, "缺少规则字段"))
				valid = false
		if not valid: continue
		if not row.type is String or not _types.has(row.type):
			issues.append(issue(path + ".type", "未知 PD 规则种类"))
			continue
		var entry: AnalysisRuleType = _types[row.type]
		if not row.node_type is String or row.node_type not in entry.node_types:
			issues.append(issue(path + ".node_type", "节点类型不允许使用该规则"))
			continue
		if not row.pd is float and not row.pd is int:
			issues.append(issue(path + ".pd", "PD 必须为 0–1 的数值"))
		elif not is_finite(float(row.pd)) or row.pd < 0 or row.pd > 1:
			issues.append(issue(path + ".pd", "PD 必须为 0–1 的有限数值"))
		if not row.target is String:
			issues.append(issue(path + ".target", "目标必须为 all、kind:地形种类或 node:稳定 ID"))
			continue
		if row.target.begins_with("node:"):
			var id: String = row.target.substr(5)
			if not document.has(id) or String(document.node(id).type) != row.node_type:
				issues.append(issue(path + ".target", "规则目标不存在或节点类型不符"))
		elif row.target.begins_with("kind:"):
			if row.node_type != "terrain" or row.target.substr(5) not in TERRAIN_TARGETS:
				issues.append(issue(path + ".target", "地形分类目标必须是墙、门、地面或地板"))
		elif row.target != "all" or row.node_type == "terrain":
			issues.append(issue(path + ".target", "地形须选择分类或节点；其他类型可选择全部或节点"))
		var identity := str([row.type, row.node_type, row.target])
		if identities.has(identity): issues.append(issue(path, "同一目标的同一种规则只能有一条"))
		identities[identity] = true
	return issues

func resolve(node: SceneNode, rules: Array) -> Array:
	var selected := {}
	for index in rules.size():
		var row: Dictionary = rules[index]
		if row.node_type != String(node.type): continue
		var exact: bool = row.target == "node:" + node.id
		var matches: bool = exact or row.target == "all" or (node.type == &"terrain" and row.target == "kind:" + node.props.kind)
		if not matches: continue
		# Specific terrain classes refine all-terrain targets. Node targets win over both.
		var priority := 2 if exact else (1 if row.target.begins_with("kind:") else 0)
		if not selected.has(row.type) or priority > selected[row.type].priority:
			selected[row.type] = {"index": index, "priority": priority}
	var indices: Array = selected.values().map(func(value: Dictionary) -> int: return value.index)
	indices.sort()
	return indices

static func issue(field: String, message: String) -> Diagnostic:
	return Diagnostic.create("ANALYSIS_INPUT", message, "", field)

func node_types(include_dynamic := false) -> Array[String]:
	var result: Array[String] = []
	for entry: AnalysisRuleType in _types.values():
		if entry.dynamic and not include_dynamic: continue
		for type in entry.node_types:
			if type not in result: result.append(type)
	return result

func targets(document: SceneDocument, node_type: String) -> Array:
	var result: Array = []
	if node_type == "terrain":
		for kind in TERRAIN_TARGETS: result.append({"id": "kind:" + kind, "label": TERRAIN_TARGETS[kind]})
	else: result.append({"id": "all", "label": "All"})
	for id in document.ids():
		var node := document.node(id)
		if String(node.type) == node_type: result.append({"id": "node:" + id, "label": node.props.name + " · " + id})
	return result

func new_rule(document: SceneDocument, rules: Array, only_type := "", exclude_index := -1, include_dynamic := false) -> Dictionary:
	var occupied := {}
	for index in rules.size():
		if index == exclude_index: continue
		var row: Dictionary = rules[index]
		occupied[str([row.node_type, row.type, row.target])] = true
	for node_type in node_types(include_dynamic):
		if not only_type.is_empty() and node_type != only_type: continue
		for type: AnalysisRuleType in entries(node_type, include_dynamic):
			for target: Dictionary in targets(document, node_type):
				var exists := occupied.has(str([node_type, type.id, target.id]))
				if not exists: return {"node_type": node_type, "type": type.id, "target": target.id, "pd": 0.5}
	return {}
