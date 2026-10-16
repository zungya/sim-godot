extends VerifySuite

func _init() -> void: call_deferred("_run")

func _reject(tree: Variant, field: String) -> void:
	var node := NodeCodec.encode(NodeTypes.new_node(&"behaviorTree", "tree", "behavior"))
	node.properties.root = tree
	var text := NodeCodec.write(node)
	var parsed := NodeCodec.parse_node(text, "tree.json")
	check(parsed.node == null and parsed.diagnostics[0].field == "properties.root" + field and parsed.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, "properties.root" + field), "Tree rejection retains exact nested path and line: " + field)

func _reject_targets(doc: SceneDocument) -> void:
	var session := DocumentSession.new()
	session.uid = doc.uid
	session.document = doc
	var context := EditorContext.new()
	root.add_child(context)
	context.open_project("", [session], session.uid)
	context.edit("Seed redo history", func(tx: SceneTransaction) -> void: tx.set_value("behaviorTree", "name", "Temporary name"))
	context.undo()
	var original := doc.node("behaviorTree")
	var source := NodeCodec.text(original)
	var exported := SceneExport.text(doc)
	var state := session.history.state_id()
	var redo := session.history.next_redo()
	var invalid := {"integer": 5, "array": ["cell"], "object": {"x": 1}, "boolean": true, "float": 1.5, "null": null}
	var field := "properties.root.children[0].target"
	for type in ["at", "move_to"]:
		for label in invalid:
			var tree := {"type": "selector", "children": [{"type": type, "target": invalid[label]}]}
			var node := NodeCodec.encode(original)
			node.properties.root = tree
			var text := NodeCodec.write(node)
			var parsed := NodeCodec.parse_node(text, "tree.json")
			check(parsed.node == null and parsed.diagnostics.size() == 1 and parsed.diagnostics[0].code == "PROPERTY_RANGE" and parsed.diagnostics[0].field == field and parsed.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, field), "Non-string target text is rejected with the exact code, path and line: " + type + "/" + label)
			var errors := context.edit("Reject non-string target", func(tx: SceneTransaction) -> void: tx.set_value("behaviorTree", "root", tree))
			check(errors.size() == 1 and errors[0].code == "PROPERTY_RANGE" and errors[0].field == field and is_same(session.document, doc) and is_same(doc.node("behaviorTree"), original) and NodeCodec.text(original) == source and SceneExport.text(doc) == exported and session.history.state_id() == state and not session.history.can_undo() and is_same(session.history.next_redo(), redo), "Non-string target transaction preserves model, serialization and redo history: " + type + "/" + label)
	context.free()

func _run() -> void:
	var tree_spec := NodeTypes.spec(&"behaviorTree", "root")
	for template in BehaviorTemplates.all().values():
		check(tree_spec.check(template).is_empty(), "All four templates satisfy the registered tree contract")
	var complete := BehaviorFixture.all_nodes()
	var encoded: Dictionary = tree_spec.encode(complete)
	var decoded: Dictionary = tree_spec.decode(encoded)
	check(decoded == complete and NodeCodec.write(tree_spec.encode(decoded)) == NodeCodec.write(encoded), "Every node type roundtrips in canonical field order")
	var unordered := {"children": [{"cell": [3, 2], "target": "cell", "type": "move_to"}], "ticks": 4, "type": "timeout"}
	check(tree_spec.encode(tree_spec.decode(unordered)).keys() == ["type", "ticks", "children"] and tree_spec.encode(tree_spec.decode(unordered)).children[0].keys() == ["type", "target", "cell"], "Canonical order is type, parameters, children at every depth")
	for case in [[{"type": "unknown"}, ".type"], [{}, ".type"], [{"type": "wait"}, ".ticks"], [{"type": "wait", "ticks": 1, "extra": 2}, ".extra"], [{"type": "wait", "ticks": 1.0}, ".ticks"], [{"type": "timeout", "ticks": 0, "children": []}, ".ticks"], [{"type": "see_enemy", "max_distance": 10001}, ".max_distance"], [{"type": "at", "target": "home", "cell": [1, 2]}, ".cell"], [{"type": "move_to", "target": "cell"}, ".cell"], [{"type": "act", "action": "attack"}, ".action"], [{"type": "forget", "key": "other"}, ".key"], [{"type": "invert", "children": [{"type": "patrol"}, {"type": "chase"}]}, ".children"], [{"type": "sequence", "children": [{"type": "wait", "ticks": -1}]}, ".children[0].ticks"], [{"type": "at", "target": "cell", "cell": [1.5, 2]}, ".cell[0]"]]: _reject(case[0], case[1])
	var deep := {"type": "patrol"}
	for index in 15: deep = {"type": "invert", "children": [deep]}
	check(tree_spec.check(deep).is_empty(), "Sixteen tree levels are allowed")
	deep = {"type": "invert", "children": [deep]}
	check(tree_spec.check_error(deep).path == ".children[0]".repeat(16), "Seventeenth level is rejected at the complete path")
	var wide := {"type": "selector", "children": []}
	for index in 199: wide.children.append({"type": "patrol"})
	check(tree_spec.check(wide).is_empty(), "Two hundred nodes are allowed")
	wide.children.append({"type": "patrol"})
	check(tree_spec.check_error(wide).path == ".children[199]", "Two hundred and first node is rejected")
	var doc := SimulationFixture.create([Vector2i.ONE], BehaviorFixture.populate)
	_reject_targets(doc)
	var root: Dictionary = doc.node("behaviorTree").props.root
	var route: Array = doc.node("character").props.route
	check(root.is_read_only() and root.children.is_read_only() and root.children[0].children[2].is_read_only() and route.is_read_only() and route[0].is_read_only(), "Committed tree and route containers are recursively frozen")
	var initial := SceneExport.text(doc)
	for change in [func(tx: SceneTransaction) -> void: tx.remove_node("behaviorTree"), func(tx: SceneTransaction) -> void: tx.set_value("character", "behavior", ""), func(tx: SceneTransaction) -> void: tx.set_value("grid", "columns", 3)]:
		var tx := SceneTransaction.new(doc, "Reject invalid change")
		change.call(tx)
		var errors := tx.validate()
		check(not errors.is_empty() and SceneExport.text(doc) == initial, "Reference, required-reference and grid shrink failures preserve the document")
	var tx := SceneTransaction.new(doc, "Required reference")
	tx.set_value("character", "behavior", "")
	check(tx.validate()[0].code == "REQUIRED_REFERENCE" and tx.validate()[0].field == "properties.behavior", "Behavior controller requires a tree at the specified property")
	tx = SceneTransaction.new(doc, "Out of grid tree")
	tx.set_value("behaviorTree", "root", {"type": "sequence", "children": [{"type": "move_to", "target": "cell", "cell": Vector2i(16, 0)}]})
	check(tx.validate()[0].field == "properties.root.children[0].cell", "Tree target rejects an out-of-grid cell at the nested path")
	var route_spec := NodeTypes.spec(&"character", "route")
	for value in [[{"cell": [1, 2], "wait": 1.0}], [{"cell": [1, 2], "wait": -1}], [{"cell": [1, 2], "wait": 10001}], [{"cell": [1, 2]}], [{"cell": [1, 2], "wait": 0, "extra": true}], [{"cell": [1.5, 2], "wait": 0}]]:
		check(route_spec.decode(value) is PropertySpec.DecodeError, "Route rejects malformed, fractional, missing, extra and out-of-range parameters")
	var points: Array = []
	for index in 100: points.append({"cell": [1, 2], "wait": 10000})
	check(route_spec.decode(points) is Array, "One hundred route points and maximum dwell time are allowed")
	points.append({"cell": [1, 2], "wait": 0})
	check(route_spec.decode(points) is PropertySpec.DecodeError, "One hundred and first route point is rejected")
	var sources := {}
	for id in doc.ids(): sources[id] = NodeCodec.text(doc.node(id))
	var bad := NodeCodec.encode(doc.node("character"))
	bad.properties.route[1].cell = [16, 0]
	sources.character = NodeCodec.write(bad)
	var failed := NodeCodec.decode_scene(doc.uid, sources, {})
	check(failed.document == null and failed.diagnostics[0].field == "properties.route[1].cell" and failed.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(sources.character).lines, "properties.route[1].cell"), "Route grid failure keeps precise nested field and source line")
	sources.character = NodeCodec.text(doc.node("character"))
	bad = NodeCodec.encode(doc.node("behaviorTree"))
	bad.properties.root = {"type": "sequence", "children": [{"type": "move_to", "target": "cell", "cell": [16, 0]}]}
	sources.behaviorTree = NodeCodec.write(bad)
	failed = NodeCodec.decode_scene(doc.uid, sources, {})
	check(failed.document == null and failed.diagnostics[0].field == "properties.root.children[0].cell" and failed.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(sources.behaviorTree).lines, failed.diagnostics[0].field), "Tree grid failure keeps precise nested field and source line")
	for property in ["observation_level", "behavior", "route", "route_mode"]:
		bad = NodeCodec.encode(doc.node("character"))
		bad.properties.controller = "directInput"
		bad.properties.erase(property)
		var parsed := NodeCodec.parse_node(NodeCodec.write(bad), "current.json", true)
		check(parsed.node != null and parsed.warnings.size() == 1 and parsed.warnings[0].code == "PROPERTY_DEFAULTED" and parsed.node.props[property] == NodeTypes.spec(&"character", property).default and NodeCodec.parse_node(NodeCodec.write(bad)).node == null, "Current-version disk fields default individually while Script still rejects missing fields: " + property)
	bad = NodeCodec.encode(doc.node("behaviorTree"))
	bad.properties.erase("root")
	var defaulted := NodeCodec.parse_node(NodeCodec.write(bad), "current.json", true)
	check(defaulted.node != null and defaulted.warnings.size() == 1 and defaulted.node.props.root == BehaviorTemplates.patrol_guard() and not is_same(defaulted.node.props.root, tree_spec.default), "Missing current-version tree defaults without aliasing the registry")
	finish("Behavior format")
