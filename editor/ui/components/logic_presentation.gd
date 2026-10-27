## Shared, read-only wording for registered rule rows.
class_name LogicPresentation extends RefCounted

static func summary(rows: Array, category: String, doc: SceneDocument) -> String:
	var parts := PackedStringArray()
	for row in rows:
		var entry := LogicTypes.find(category, row.type)
		var parameters := PackedStringArray()
		for parameter in entry.parameters():
			var value: Variant = row[parameter.name]
			if parameter.kind == &"node_ref": parameters.append("任意角色" if value.is_empty() else "「%s」" % doc.node(value).props.name)
			elif parameter.kind == &"enum": parameters.append("红方" if value == "red" else "蓝方")
			elif parameter.kind == &"signal_payload": parameters.append(StrictJson.stringify(value))
			else: parameters.append(str(value))
		parts.append(entry.label + " " + " · ".join(parameters))
	var empty := {"when": "没有触发时机，规则不会执行。", "conditions": "无条件", "actions": "无动作"}
	return (empty[category] if parts.is_empty() else "；".join(parts)) + "\n在 Script 中编辑。"
