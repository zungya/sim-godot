## Validated private documents used only by kernel projections.
class_name AnalysisSceneCopy extends RefCounted

static func preplay(document: SceneDocument, intruder: String) -> Dictionary:
	var copy := document.overlay({}, PackedStringArray())
	var tx := SceneTransaction.new(copy, "Analyse preplay")
	for id in copy.ids():
		var node := copy.node(id)
		if node.type == &"character" and id != intruder and node.props.controller != "behaviorTree": tx.set_value(id, "controller", "directInput")
		if node.type != &"rule": continue
		var discard := false
		for row: Dictionary in node.props.conditions:
			if _references("conditions", row, intruder): discard = true
		var when: Array = []
		for row: Dictionary in node.props.when:
			if not _references("when", row, intruder): when.append(row)
		if discard or when.is_empty(): tx.remove_node(id)
		elif when != node.props.when: tx.set_value(id, "when", when)
	tx.remove_node(intruder)
	var errors := tx.validate()
	if not errors.is_empty(): return {"ok": false, "diagnostics": errors}
	return {"ok": true, "diagnostics": [], "document": tx.preview()}

static func review(document: SceneDocument, intruder: String, start: Vector2i) -> Dictionary:
	var copy := document.overlay({}, PackedStringArray())
	var tx := SceneTransaction.new(copy, "Analyse kernel review")
	for id in copy.ids():
		var node := copy.node(id)
		if node.type != &"character": continue
		if id == intruder:
			tx.set_value(id, "controller", "formatInput")
			tx.set_value(id, "position", start)
		elif node.props.controller != "behaviorTree": tx.set_value(id, "controller", "directInput")
	var errors := tx.validate()
	if not errors.is_empty(): return {"ok": false, "diagnostics": errors}
	return {"ok": true, "diagnostics": [], "document": tx.preview()}

static func _references(category: String, row: Dictionary, intruder: String) -> bool:
	for spec in LogicTypes.find(category, row.type).parameters():
		if spec.kind == &"node_ref" and row[spec.name] == intruder: return true
	return false
