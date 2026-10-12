class_name NodeCodec extends RefCounted

const FORMAT := "sim-node"
const VERSION := 2
const FIELDS := ["format", "version", "id", "type", "parent", "properties"]

class NodeParseResult extends RefCounted:
	var node: SceneNode
	var diagnostics: Array[Diagnostic] = []
	var lines: Dictionary = {}

class SceneDecodeResult extends RefCounted:
	var document: SceneDocument
	var diagnostics: Array[Diagnostic] = []

static func encode(node: SceneNode) -> Dictionary:
	var properties := {}
	for spec in NodeTypes.props(node.type): properties[spec.name] = spec.encode(node.props[spec.name])
	return {"format": FORMAT, "version": VERSION, "id": node.id, "type": String(node.type), "parent": node.parent, "properties": properties}

static func text(node: SceneNode) -> String:
	return JSON.stringify(encode(node), "\t", false, true) + "\n"

static func parse_node(source: String, file := "") -> NodeParseResult:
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
		_issue(result, "NODE_SCHEMA", "Expected node object", "", file)
		return result
	for field in value:
		if not field in FIELDS: _issue(result, "NODE_SCHEMA", "Unknown field: " + field, field, file)
	for field in FIELDS:
		if not value.has(field): _issue(result, "NODE_SCHEMA", "Missing field: " + field, field, file)
	if not result.diagnostics.is_empty(): return result
	if typeof(value.format) != TYPE_STRING or value.format != FORMAT: _issue(result, "FORMAT", "Expected sim-node format", "format", file)
	if typeof(value.version) != TYPE_INT or value.version != VERSION: _issue(result, "VERSION", "Only sim-node version 2 is supported", "version", file)
	for field in ["id", "type", "parent"]:
		if typeof(value[field]) != TYPE_STRING: _issue(result, "NODE_SCHEMA", "Expected string: " + field, field, file)
	if not value.properties is Dictionary: _issue(result, "PROPERTY_TYPE", "Expected properties object", "properties", file)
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
			_issue(result, "MISSING_PROPERTY", "Missing property: " + spec.name, path, file, node.id)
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
		var parsed := parse_node(sources[id], file)
		line_tables[id] = parsed.lines
		for diagnostic in parsed.diagnostics:
			diagnostic.scene_uid = uid
			diagnostic.node_id = id
		result.diagnostics.append_array(parsed.diagnostics)
		if parsed.node == null: continue
		if parsed.node.id != id:
			var diagnostic := Diagnostic.create("NODE_ID", "Node id must match its manifest key", id, "id")
			diagnostic.scene_uid = uid
			diagnostic.file = file
			diagnostic.line = field_line(parsed.lines, "id")
			result.diagnostics.append(diagnostic)
		else: parsed_nodes[id] = parsed.node
	if not result.diagnostics.is_empty(): return result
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
	if result.diagnostics.is_empty(): result.document = document
	return result

static func outline(sources: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in sources:
		var entry := {"id": id, "type": "", "parent": "", "ok": false}
		var parsed := StrictJson.parse(sources[id])
		if parsed.ok and parsed.value is Dictionary:
			var value: Dictionary = parsed.value
			if value.has("id") and value.has("type") and value.has("parent") and typeof(value.id) == TYPE_STRING and typeof(value.type) == TYPE_STRING and typeof(value.parent) == TYPE_STRING:
				entry.id = value.id
				entry.type = value.type
				entry.parent = value.parent
				entry.ok = true
		result.append(entry)
	return result

static func field_line(lines: Dictionary, path: String) -> int:
	while not lines.has(path):
		var dot := path.rfind(".")
		var bracket := path.rfind("[")
		var end := maxi(dot, bracket)
		path = path.substr(0, end) if end != -1 else ""
	return lines[path]

static func _issue(result: NodeParseResult, code: String, message: String, path: String, file: String, id := "") -> void:
	var diagnostic := Diagnostic.create(code, message, id, path)
	diagnostic.file = file
	diagnostic.line = field_line(result.lines, path)
	result.diagnostics.append(diagnostic)
