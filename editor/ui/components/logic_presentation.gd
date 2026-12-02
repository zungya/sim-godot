## Editor defaults, templates and wording all follow the trusted registrations.
class_name LogicPresentation extends RefCounted

static func row_summary(row: Dictionary, category: String, doc: SceneDocument) -> String:
	var entry := LogicTypes.find(category, row.type)
	var parameters := PackedStringArray()
	for parameter in entry.parameters():
		var value: Variant = row[parameter.name]
		if parameter.kind == &"node_ref": parameters.append(UiText.t("any character") if value.is_empty() else "\"%s\"" % doc.node(value).props.name)
		elif parameter.kind == &"enum": parameters.append(parameter.option_labels.get(value, value))
		elif parameter.kind == &"signal_payload":
			for field in NodeTypes.signal_payload(doc.node(row.target).type):
				if field.kind == &"key_values":
					var pairs := PackedStringArray()
					for pair in value[field.name]: pairs.append(pair.key + "=" + pair.value)
					parameters.append(field.label + ": " + ", ".join(pairs))
				else: parameters.append(field.label + ": " + value[field.name])
		else: parameters.append(str(value))
	return entry.label + " " + " · ".join(parameters)

static func summary(rows: Array, category: String, doc: SceneDocument) -> String:
	var parts := PackedStringArray()
	for row in rows: parts.append(row_summary(row, category, doc))
	var empty := {"when": UiText.t("Without a timing condition, this rule will not run."), "conditions": UiText.t("No conditions"), "actions": UiText.t("No actions")}
	return empty[category] if parts.is_empty() else "; ".join(parts)

static func create(entry: LogicType, doc: SceneDocument, overrides := {}) -> Dictionary:
	var result := {"type": entry.id}
	for parameter in entry.parameters():
		var value: Variant = overrides.get(parameter.name, parameter.default)
		if parameter.kind == &"node_ref" and parameter.required and value.is_empty():
			var targets := NodeReferenceEditor.targets(doc, parameter)
			if targets.is_empty(): return {}
			value = targets[0]
		elif parameter.kind == &"signal_payload":
			value = {}
			var channel := doc.node(result.target)
			for field in NodeTypes.signal_payload(channel.type):
				value.merge(SignalFields.payload(field.name, channel.props[field.keys_from]))
		result[parameter.name] = parameter.canonical(value)
	return result

static func templates(node: SceneNode) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if node.type == &"terrain" and node.props.kind.is_empty(): return result
	for category in ["when", "actions"]:
		for entry in LogicTypes.entries(category):
			if entry.template_label.is_empty(): continue
			for parameter in entry.parameters():
				if parameter.kind == &"node_ref" and node.type in parameter.targets:
					result.append({"category": category, "type": entry.id, "parameter": parameter.name, "label": entry.template_label})
	return result

static func references(doc: SceneDocument, target: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in doc.ids():
		var node := doc.node(id)
		if node.type != &"rule": continue
		for property in NodeTypes.props(node.type):
			if property.kind != &"logic_rows": continue
			for index in node.props[property.name].size():
				var row: Dictionary = node.props[property.name][index]
				var entry := LogicTypes.find(property.category, row.type)
				for parameter in entry.parameters():
					if parameter.kind == &"node_ref" and row[parameter.name] == target:
						result.append({"id": id, "label": "%s · %s: %s" % [node.props.name, property.label, entry.template_label if not entry.template_label.is_empty() else entry.label], "path": "%s[%d].%s" % [property.name, index, parameter.name]})
	return result
