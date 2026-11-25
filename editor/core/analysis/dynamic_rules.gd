## Resolved trusted hooks. Rule indices always refer to the caller's complete rule array.
class_name AnalysisDynamicRules extends RefCounted
var sources: Array = []
var ignored: Array = []

func _init(document: SceneDocument, intruder: String, rules: Array, registry: AnalysisRules) -> void:
	if not rules.any(func(row: Dictionary) -> bool: return registry.find(row.type).dynamic): return
	var faction: String = document.node(intruder).props.faction
	var ids: Array
	ids = Array(document.ids()).filter(func(id: String) -> bool: return document.node(id).type == &"character")
	ids.sort_custom(func(a: String, b: String) -> bool: return document.node(a).props.action_priority < document.node(b).props.action_priority)
	for id in document.ids():
		if document.node(id).type != &"character": ids.append(id)
	for id: String in ids:
		var node := document.node(id)
		for index: int in registry.resolve(node, rules):
			var type := registry.find(rules[index].type)
			if not type.dynamic: continue
			var reason := ""
			if id == intruder: reason = "intruder"
			elif node.type in [&"character", &"camera"] and node.props.faction == faction: reason = "same_faction"
			if not reason.is_empty():
				ignored.append({"rule": index, "source": id, "reason": reason})
				continue
			sources.append({"rule": index, "source": id, "node": node, "type": type, "pd": float(rules[index].pd),
				"risk": AnalysisGraph.risk_units([{"pd": float(rules[index].pd)}])})
