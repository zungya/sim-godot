extends VerifySuite

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"

func _document() -> SceneDocument:
	var doc := SceneDocument.create("格式测试", ASSET, Vector2i(100, 80), Vector2(10, 10), Vector2(60, 10), 10.0, 2.0, 10, 8)
	var tx := SceneTransaction.new(doc, "Every object type")
	for type in NodeTypes.ITEM_TYPES: tx.add_node(NodeTypes.ITEM_TYPES[type], type)
	check(tx.validate().is_empty(), "Every registered object type can be added")
	tx.commit().apply(doc)
	tx = SceneTransaction.new(doc, "Terrain values")
	SceneOps.set_terrain_kind(tx, "terrain", "wall_preset")
	SceneOps.edit_cells(tx, "terrain", [Vector2i(1, 1), Vector2i(2, 1)], [])
	SceneOps.set_kind_attribute(tx, "terrain", "collision_layer", 1 << 31)
	SceneOps.set_kind_attribute(tx, "terrain", "collision_mask", 4294967295)
	SceneOps.set_kind_attribute(tx, "terrain", "destroy_event_trigger", "eventTrigger")
	tx.set_value("image", "offset", Vector2(-3.5, 2.25))
	check(tx.validate().is_empty(), "Full terrain values and reference are valid")
	tx.commit().apply(doc)
	return doc

func _has(items: Array[Diagnostic], code: String) -> bool:
	for item in items:
		if item.code == code: return true
	return false

func _reject(value: Dictionary, code: String, title: String) -> NodeCodec.NodeParseResult:
	var result := NodeCodec.parse_node(JSON.stringify(value, "\t", false, true) + "\n", "nodes/test.simnode.json")
	check(result.node == null and _has(result.diagnostics, code), title)
	for diagnostic in result.diagnostics:
		check(diagnostic.file == "nodes/test.simnode.json" and diagnostic.line >= 1 and not diagnostic.field.is_empty() and RegEx.create_from_string("[一-鿿]").search(diagnostic.message) != null, "Parse diagnostic contains precise file/field/line and Chinese message")
	return result

func _sources(doc: SceneDocument) -> Dictionary:
	var result := {}
	for id in doc.ids(): result[id] = NodeCodec.text(doc.node(id))
	return result

func _line(source: String, needle: String) -> int:
	var lines := source.split("\n")
	for index in lines.size():
		if lines[index].contains(needle): return index + 1
	return 0

func _init() -> void:
	var doc := _document()
	for id in doc.ids():
		var node := doc.node(id)
		var encoded := NodeCodec.encode(node)
		var source := NodeCodec.text(node)
		var parsed := NodeCodec.parse_node(source)
		check(parsed.node != null and parsed.diagnostics.is_empty(), "Parse encoded " + id)
		check(parsed.node.props == node.props and NodeCodec.encode(parsed.node) == encoded, "Deep native and JSON roundtrip " + id)
		check(NodeCodec.text(parsed.node) == source and NodeCodec.text(node) == source, "Canonical text is byte-stable " + id)
		check(source.ends_with("\n") and source.contains("\t\"format\""), "Canonical text uses tabs and trailing newline")
		for spec in NodeTypes.props(node.type):
			var missing := encoded.duplicate(true)
			missing.properties.erase(spec.name)
			_reject(missing, "MISSING_PROPERTY", "Require " + id + "." + spec.name)
			var empty := encoded.duplicate(true)
			empty.properties[spec.name] = null
			_reject(empty, "PROPERTY_TYPE", "Reject null " + id + "." + spec.name)
		var extra := encoded.duplicate(true)
		extra.properties.unregistered = "Never drop this"
		_reject(extra, "UNKNOWN_PROPERTY", "Unknown properties rejected for " + id)
	var sources := _sources(doc)
	var path_key := NodeCodec.encode(doc.node("terrain"))
	path_key.properties["kind_attributes/wall_preset/opacity"] = 0.5
	var path_error := _reject(path_key, "UNKNOWN_PROPERTY", "Top-level keys containing a nested property path are rejected")
	check(path_error.diagnostics.size() == 1 and path_error.diagnostics[0].field == "properties.kind_attributes/wall_preset/opacity", "Unknown path key is diagnosed without silently dropping data")
	check(NodeTypes.has_prop(&"terrain", "kind_attributes") and not NodeTypes.has_prop(&"terrain", "kind_attributes/wall_preset/opacity") and NodeTypes.spec(&"terrain", "kind_attributes/wall_preset/opacity").name == "opacity", "Top-level property names and nested lookup paths have distinct contracts")
	var files := {}
	for id in sources: files[id] = "nodes/" + id + ".simnode.json"
	var scene := NodeCodec.decode_scene(doc.uid, sources, files)
	check(scene.document != null and scene.diagnostics.is_empty(), "Decode complete scene")
	check(scene.document.uid == doc.uid and scene.document.ids() == doc.ids(), "Scene identity and node order preserved")
	for id in doc.ids(): check(NodeCodec.encode(scene.document.node(id)) == NodeCodec.encode(doc.node(id)), "Scene roundtrip preserves " + id)
	var reordered := {}
	for id in ["terrain", "grid", "image", "map", "signal", "trigger", "semantic", "dynamicEntity", "staticEntity", "entity"]:
		reordered[id] = sources[id]
	for id in doc.ids():
		if not reordered.has(id): reordered[id] = sources[id]
	var ordered := NodeCodec.decode_scene(doc.uid, reordered, files)
	check(ordered.document.ids() == doc.ids(), "Fixed nodes retain registry order even when input order differs")
	check(scene.document.node("terrain").props.kind_attributes.wall_preset.collision_layer == 1 << 31, "32nd layer bit survives scene decode")
	check(scene.document.node("terrain").props.kind_attributes.wall_preset.collision_mask == 4294967295, "Full 32-bit mask survives scene decode")
	for field in NodeCodec.FIELDS:
		var value := NodeCodec.encode(doc.node("map"))
		value.erase(field)
		_reject(value, "NODE_SCHEMA", "Outer field required: " + field)
	var value := NodeCodec.encode(doc.node("map"))
	value.extra = true
	_reject(value, "NODE_SCHEMA", "Unknown outer field rejected")
	for version in [1, 3, 2.0, "2", null]:
		value = NodeCodec.encode(doc.node("map"))
		value.version = version
		_reject(value, "VERSION", "Unsupported version rejected")
	value = NodeCodec.encode(doc.node("map"))
	value.format = "other"
	_reject(value, "FORMAT", "Wrong format rejected")
	value = NodeCodec.encode(doc.node("map"))
	value.type = "Unknown"
	_reject(value, "NODE_TYPE", "Unknown node type rejected")
	for field in ["id", "type", "parent"]:
		value = NodeCodec.encode(doc.node("map"))
		value[field] = 1
		_reject(value, "NODE_SCHEMA", "Identity must be string: " + field)
	for source in ["null", "[]", "1"]:
		var result := NodeCodec.parse_node(source)
		check(result.node == null and _has(result.diagnostics, "NODE_SCHEMA"), "Node must be object")
	for source in ["{broken}", "{\"id\":1,\"id\":2}"]:
		var result := NodeCodec.parse_node(source)
		check(result.node == null and _has(result.diagnostics, "JSON_SYNTAX"), "Strict syntax rejected by codec")
	for field in ["id", "type", "parent"]:
		value = NodeCodec.encode(doc.node("map"))
		value[field] = "object" if field == "type" else "changed"
		var parsed := NodeCodec.parse_node(JSON.stringify(value))
		var tx := SceneTransaction.new(doc, "Apply text")
		tx.replace_node(parsed.node)
		check(_has(tx.validate(), "IMMUTABLE_IDENTITY"), "Parsed text identity cannot change: " + field)
	var wrong_id := sources.duplicate()
	value = NodeCodec.encode(doc.node("grid"))
	value.id = "other"
	wrong_id.grid = JSON.stringify(value)
	scene = NodeCodec.decode_scene(doc.uid, wrong_id, files)
	check(scene.document == null and _has(scene.diagnostics, "NODE_ID"), "Manifest key must match node id")
	var broken := sources.duplicate()
	broken.grid = "{broken grid}"
	broken.image = "{broken image}"
	scene = NodeCodec.decode_scene(doc.uid, broken, files)
	check(scene.document == null and scene.diagnostics.size() == 2, "All independent parse errors reported; no partial document")
	for diagnostic in scene.diagnostics:
		check(diagnostic.scene_uid == doc.uid and diagnostic.file == files[diagnostic.node_id], "Scene diagnostics carry stable identity and file")
	var missing := sources.duplicate()
	missing.erase("grid")
	check(_has(NodeCodec.decode_scene(doc.uid, missing, files).diagnostics, "MISSING_NODE"), "Incomplete scene rejected")
	var bad_ref := sources.duplicate()
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.kind_attributes.wall_preset.destroy_event_trigger = "missing"
	bad_ref.terrain = JSON.stringify(value, "\t", false, true)
	scene = NodeCodec.decode_scene(doc.uid, bad_ref, files)
	check(scene.document == null and _has(scene.diagnostics, "NODE_REFERENCE"), "Cross-node reference rejected at decode boundary")
	check(scene.diagnostics[0].field == "properties.kind_attributes.wall_preset.destroy_event_trigger" and scene.diagnostics[0].line == _line(bad_ref.terrain, "\"destroy_event_trigger\""), "Cross-node diagnostic points at nested reference")
	value = NodeCodec.encode(doc.node("map"))
	value.properties.name = ""
	var raw := JSON.stringify(value, "\t", false, true)
	var result := NodeCodec.parse_node(raw, "map.json")
	check(result.diagnostics[0].field == "properties.name" and result.diagnostics[0].line == _line(raw, "\"name\""), "Top-level property line is exact")
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.kind_attributes.wall_preset.opacity = -0.25
	raw = JSON.stringify(value, "\t", false, true)
	result = NodeCodec.parse_node(raw)
	check(result.diagnostics[0].field == "properties.kind_attributes.wall_preset.opacity" and result.diagnostics[0].line == _line(raw, "\"opacity\""), "Nested struct field line is exact")
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.kind_attributes["ground_preset"] = NodeTypes.spec(&"terrain", "kind_attributes").encode({"ground_preset": TerrainPresets.kind_attributes("ground_preset")}).ground_preset
	value.properties.kind_attributes.wall_preset.opacity = "bad-wall-opacity"
	raw = JSON.stringify(value, "\t", false, true)
	result = NodeCodec.parse_node(raw)
	check(result.diagnostics[0].line == _line(raw, "bad-wall-opacity"), "Repeated field names do not mislocate nested diagnostic")
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.cells[0][1] = "bad-coordinate"
	raw = JSON.stringify(value, "\t", false, true)
	result = NodeCodec.parse_node(raw)
	check(result.diagnostics[0].field == "properties.cells[0][1]" and result.diagnostics[0].line == _line(raw, "bad-coordinate"), "Cell array component line is exact")
	check(NodeCodec.field_line({"": 1, "properties": 7}, "properties.missing.deep[0]") == 7, "Missing field uses nearest parent line")
	check(NodeCodec.field_line({}, "properties.x") == 1, "Empty line table terminates with line 1")
	check(NodeCodec.field_line({"unrelated": 7}, "properties.x") == 1, "Line table without matching parent or root defaults to line 1")
	check(NodeCodec.field_line({"properties": 7}, "properties.x") == 7, "Nearest parent works without a root entry")
	var outlined := NodeCodec.outline({"map": sources.map, "terrain": "{broken}", "future": "{\"id\":\"future\",\"type\":\"unregistered\",\"parent\":\"staticEntity\",\"properties\":null}", "invalid": "{\"id\":1,\"type\":\"terrain\",\"parent\":\"map\"}"})
	check(outlined[0].ok and outlined[0].type == "Map", "Outline reads actual identity")
	check(not outlined[1].ok and outlined[1].type.is_empty() and outlined[1].parent.is_empty(), "Broken outline never infers type from filename")
	check(outlined[2].ok and outlined[2].type == "unregistered" and outlined[2].parent == "staticEntity", "Outline ignores property schema and preserves declared unknown type")
	check(not outlined[3].ok, "Outline requires typed outer identity")
	var mismatched := NodeCodec.outline({"terrain-file": sources.terrain})[0]
	check(mismatched.id == "terrain-file" and not mismatched.ok and mismatched.type.is_empty() and mismatched.parent.is_empty(), "Outline preserves manifest identity and clears metadata when declared id differs")
	check(_sources(doc) == sources, "Rejected text and scene decoding never modify source model")
	finish("Node codec")
