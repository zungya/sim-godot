class_name NodeCodec extends RefCounted

const FORMAT := "sim-node"
const VERSION := 9
const FIELDS := ["format", "version", "id", "type", "parent", "properties"]

class NodeParseResult extends RefCounted:
	var node: SceneNode
	var diagnostics: Array[Diagnostic] = []
	var warnings: Array[Diagnostic] = []
	var lines: Dictionary = {}

class SceneDecodeResult extends RefCounted:
	var document: SceneDocument
	var diagnostics: Array[Diagnostic] = []
	var warnings: Array[Diagnostic] = []

static func encode(node: SceneNode) -> Dictionary:
	var properties := {}
	for spec in NodeTypes.props(node.type): properties[spec.name] = spec.encode(node.props[spec.name])
	return {"format": FORMAT, "version": VERSION, "id": node.id, "type": String(node.type), "parent": node.parent, "properties": properties}

static func text(node: SceneNode) -> String:
	return write(encode(node))

static func write(value: Variant) -> String:
	return _write(value, 0) + "\n"

static func _write(value: Variant, depth: int) -> String:
	var indent := "\t".repeat(depth)
	var child_indent := indent + "\t"
	var parts := PackedStringArray()
	match typeof(value):
		TYPE_DICTIONARY:
			if value.is_empty(): return "{}"
			for key in value:
				parts.append(child_indent + StrictJson.stringify(key) + ": " + _write(value[key], depth + 1))
			return "{\n" + ",\n".join(parts) + "\n" + indent + "}"
		TYPE_ARRAY:
			if value.is_empty(): return "[]"
			var numeric := true
			for item in value:
				if typeof(item) not in [TYPE_INT, TYPE_FLOAT]:
					numeric = false
					break
			for item in value: parts.append(_write(item, depth + 1))
			if numeric: return "[" + ", ".join(parts) + "]"
			return "[\n" + child_indent + (",\n" + child_indent).join(parts) + "\n" + indent + "]"
	return StrictJson.stringify(value)

static func parse_node(source: String, file := "", fill_missing := false) -> NodeParseResult:
	var result := NodeParseResult.new()
	var parsed := StrictJson.parse(source)
	result.lines = parsed.lines
	if not parsed.ok:
		var diagnostic := Diagnostic.create("JSON_SYNTAX", parsed.message)
		diagnostic.line = parsed.line
		diagnostic.file = file
		result.diagnostics.append(diagnostic)
		return result
	var value: Variant = parsed.value
	if not value is Dictionary:
		_issue(result, "NODE_SCHEMA", "Node text must be a JSON object", "", file)
		return result
	for field in value:
		if not field in FIELDS: _issue(result, "NODE_SCHEMA", "Unknown field: " + field, field, file)
	for field in FIELDS:
		if not value.has(field): _issue(result, "NODE_SCHEMA", "Missing field: " + field, field, file)
	if not result.diagnostics.is_empty(): return result
	if typeof(value.format) != TYPE_STRING or value.format != FORMAT: _issue(result, "FORMAT", "Node format must be sim-node", "format", file)
	if typeof(value.version) != TYPE_INT or value.version != VERSION: _issue(result, "VERSION", "Only sim-node version %d is supported" % VERSION, "version", file)
	for field in ["id", "type", "parent"]:
		if typeof(value[field]) != TYPE_STRING: _issue(result, "NODE_SCHEMA", "Field must be a string: " + field, field, file)
	if not value.properties is Dictionary: _issue(result, "PROPERTY_TYPE", "properties must be a JSON object", "properties", file)
	if not result.diagnostics.is_empty(): return result
	var type := StringName(value.type)
	if not NodeTypes.is_registered_type(type):
		_issue(result, "NODE_TYPE", "Unknown node type: " + value.type, "type", file)
		return result
	var node := SceneNode.new()
	node.id = value.id
	node.type = type
	node.parent = value.parent
	node.props = {}
	for field in value.properties:
		if not NodeTypes.has_prop(type, field): _issue(result, "UNKNOWN_PROPERTY", "Unknown property: " + field, "properties." + field, file, node.id)
	for spec in NodeTypes.props(type):
		var path := "properties." + spec.name
		if not value.properties.has(spec.name):
			if fill_missing:
				node.props[spec.name] = spec.canonical(spec.default)
				var warning := Diagnostic.create("PROPERTY_DEFAULTED", "Property %s was missing on load; its default value has been added." % spec.name, node.id, path)
				warning.severity = &"warning"
				warning.file = file
				warning.line = field_line(result.lines, path)
				result.warnings.append(warning)
			else: _issue(result, "MISSING_PROPERTY", "Missing property: " + spec.name, path, file, node.id)
			continue
		var decoded: Variant = spec.decode(value.properties[spec.name])
		if decoded is PropertySpec.DecodeError: _issue(result, decoded.code, decoded.message, path + decoded.path, file, node.id)
		else: node.props[spec.name] = decoded
	if not result.diagnostics.is_empty(): return result
	result.diagnostics = SceneRules.check_node(node)
	for diagnostic in result.diagnostics:
		diagnostic.file = file
		diagnostic.line = field_line(result.lines, diagnostic.field)
	if result.diagnostics.is_empty(): result.node = node
	return result

static func decode_scene(uid: String, sources: Dictionary, files: Dictionary) -> SceneDecodeResult:
	var result := SceneDecodeResult.new()
	var parsed_nodes := {}
	var line_tables := {}
	for id in sources:
		var file: String = files[id] if files.has(id) else ""
		var parsed := parse_node(sources[id], file, true)
		line_tables[id] = parsed.lines
		for diagnostic in parsed.diagnostics:
			diagnostic.scene_uid = uid
			diagnostic.node_id = id
		for warning in parsed.warnings:
			warning.scene_uid = uid
			warning.node_id = id
		result.warnings.append_array(parsed.warnings)
		result.diagnostics.append_array(parsed.diagnostics)
		if parsed.node == null: continue
		if parsed.node.id != id:
			var diagnostic := Diagnostic.create("NODE_ID", "Node id in the text must match the manifest key", id, "id")
			diagnostic.scene_uid = uid
			diagnostic.file = file
			diagnostic.line = field_line(parsed.lines, "id")
			result.diagnostics.append(diagnostic)
		else: parsed_nodes[id] = parsed.node
	if not result.diagnostics.is_empty():
		result.warnings.clear()
		return result
	var document := SceneDocument.new()
	document.uid = uid
	for id in sources:
		var node: SceneNode = parsed_nodes[id]
		node.revision = document.next_revision()
		document.put_node(node)
	result.diagnostics = SceneRules.check_scene(document)
	for diagnostic in result.diagnostics:
		diagnostic.file = files[diagnostic.node_id] if files.has(diagnostic.node_id) else ""
		if line_tables.has(diagnostic.node_id): diagnostic.line = field_line(line_tables[diagnostic.node_id], diagnostic.field)
	if result.diagnostics.is_empty():
		for id in document.ids(): document.node(id).freeze()
		result.document = document
	else: result.warnings.clear()
	return result

static func outline(sources: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in sources:
		var entry := {"id": id, "type": "", "parent": "", "ok": false}
		var parsed := StrictJson.parse(sources[id])
		if parsed.ok and parsed.value is Dictionary:
			var value: Dictionary = parsed.value
			if value.has("id") and value.has("type") and value.has("parent") and typeof(value.id) == TYPE_STRING and typeof(value.type) == TYPE_STRING and typeof(value.parent) == TYPE_STRING and value.id == id:
				entry.type = value.type
				entry.parent = value.parent
				entry.ok = true
		result.append(entry)
	return result

static func field_line(lines: Dictionary, path: String) -> int:
	while not path.is_empty() and not lines.has(path):
		var dot := path.rfind(".")
		var bracket := path.rfind("[")
		var end := maxi(dot, bracket)
		path = path.substr(0, end) if end != -1 else ""
	return lines[path] if lines.has(path) else 1

static func _issue(result: NodeParseResult, code: String, message: String, path: String, file: String, id := "") -> void:
	var diagnostic := Diagnostic.create(code, message, id, path)
	diagnostic.file = file
	diagnostic.line = field_line(result.lines, path)
	result.diagnostics.append(diagnostic)
