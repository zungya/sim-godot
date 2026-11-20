class_name SceneExport extends RefCounted

const FORMAT := "sim-scene"
const VERSION := 8

static func encode(doc: SceneDocument) -> Dictionary:
	var nodes: Array = []
	for id in doc.ids():
		var node := doc.node(id)
		if NodeTypes.is_item_type(node.type):
			nodes.append({"id": node.id, "type": String(node.type), "parent": node.parent, "properties": _properties(node)})
	return {"format": FORMAT, "version": VERSION, "uid": doc.uid, "name": doc.display_name(),
		"grid": _properties(doc.node("grid")), "rule": InteractionRules.export_rule(doc.node("map").props), "nodes": nodes}

static func text(doc: SceneDocument) -> String:
	return NodeCodec.write(encode(doc))

static func save(doc: SceneDocument, path: String) -> String:
	var temporary := path.get_base_dir().path_join(".%s.%d-%d.tmp" % [path.get_file(), OS.get_process_id(), Time.get_ticks_usec()])
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		var error := FileAccess.get_open_error()
		DirAccess.remove_absolute(temporary)
		return "无法写入导出文件：%s（%s）" % [path, error_string(error)]
	file.store_string(text(doc))
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK: error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return "导出失败：%s（%s）" % [path, error_string(error)]
	return ""

static func schema() -> Dictionary:
	var fixed_nodes: Array = []
	for fixed in NodeTypes.FIXED_NODES:
		fixed_nodes.append({"id": fixed.id, "type": String(fixed.type), "parent": fixed.parent})
	var types := {}
	for type in NodeTypes.types():
		types[String(type)] = {"parent": NodeTypes.item_parent(type) if NodeTypes.is_item_type(type) else "", "properties": _schema_properties(NodeTypes.props(type))}
		if NodeTypes.max_count(type) > 0: types[String(type)]["max_count"] = NodeTypes.max_count(type)
		if type in NodeTypes.signal_types(): types[String(type)]["signal_payload"] = _schema_properties(NodeTypes.signal_payload(type))
	return {"format": "sim-schema", "node_version": NodeCodec.VERSION, "export_version": VERSION,
		"fixed_nodes": fixed_nodes, "types": types, "logic": _logic_schema()}

static func _properties(node: SceneNode) -> Dictionary:
	var properties := {}
	for spec in NodeTypes.props(node.type):
		if spec.sim and (spec.requires.is_empty() or node.props[spec.requires] != "") and (not spec.omit_default or node.props[spec.name] != spec.default):
			properties[spec.name] = spec.encode(node.props[spec.name])
	return properties

static func _schema_properties(specs: Array[PropertySpec]) -> Array:
	var properties: Array = []
	for spec in specs:
		var property := {"name": spec.name, "kind": String(spec.kind), "default": spec.encode(spec.default), "sim": spec.sim}
		if not spec.label.is_empty(): property["label"] = spec.label
		if not spec.keys_from.is_empty(): property["keys_from"] = spec.keys_from
		if not spec.category.is_empty(): property["category"] = spec.category
		if spec.required: property["required"] = true
		if spec.loaded: property["loaded"] = true
		if is_finite(spec.min_value): property["min"] = int(spec.min_value) if spec.kind == &"int" else spec.min_value
		if is_finite(spec.max_value): property["max"] = int(spec.max_value) if spec.kind == &"int" else spec.max_value
		if spec.unique: property["unique"] = true
		if spec.exclusive_min: property["exclusive_min"] = true
		if not spec.options.is_empty(): property["options"] = Array(spec.options)
		if not spec.targets.is_empty(): property["targets"] = Array(spec.targets)
		if not spec.requires.is_empty(): property["requires"] = spec.requires
		if spec.omit_default: property["omit_default"] = true
		if not spec.rule.is_empty(): property["rule"] = spec.rule
		properties.append(property)
	return properties

static func _logic_schema() -> Dictionary:
	var result := {}
	for category in ["when", "conditions", "actions"]:
		var entries: Array = []
		for entry in LogicTypes.entries(category):
			entries.append({"type": entry.id, "label": entry.label, "parameters": _schema_properties(entry.parameters())})
		result[category] = entries
	return result
