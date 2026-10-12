class_name SceneRules extends RefCounted

static func check_node(node: SceneNode) -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	match node.type:
		&"Grid":
			if node.props.columns * node.props.rows > 10000:
				result.append(Diagnostic.create("GRID_LIMIT", "Grid exceeds 10000 cells", node.id, "properties.columns"))
		&"Basemap":
			var a: Vector2 = node.props.measure_start
			var b: Vector2 = node.props.measure_end
			var size: Vector2i = node.props.size
			if a == b:
				result.append(Diagnostic.create("CALIBRATION", "Measurement endpoints must differ", node.id, "properties.measure_end"))
			for endpoint in ["measure_start", "measure_end"]:
				var point: Vector2 = node.props[endpoint]
				if point.x < 0 or point.y < 0 or point.x > size.x or point.y > size.y:
					result.append(Diagnostic.create("CALIBRATION", "Measurement endpoint outside image", node.id, "properties." + endpoint))
		&"terrain":
			if not node.props.kind.is_empty() and not node.props.kind_attributes.has(node.props.kind):
				result.append(Diagnostic.create("MISSING_KIND", "Loaded terrain requires an attribute copy", node.id, "properties.kind_attributes"))
	return result

static func check_scene(doc: SceneDocument) -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	var fixed := {}
	for entry in NodeTypes.FIXED_NODES:
		fixed[entry.id] = entry
		if not doc.has(entry.id): result.append(Diagnostic.create("MISSING_NODE", "Missing fixed node: " + entry.id, entry.id, "id"))
	var identities := {}
	var names := {}
	var pattern := RegEx.create_from_string("^[A-Za-z0-9_.-]{1,128}$")
	for id in doc.ids():
		var node := doc.node(id)
		if id in [".", ".."] or pattern.search(id) == null:
			result.append(Diagnostic.create("NODE_IDENTITY", "Invalid node id", id, "id"))
		var folded := id.to_lower()
		if identities.has(folded):
			result.append(Diagnostic.create("DUPLICATE_ID", "Node ids must be unique ignoring case", id, "id"))
			result.append(Diagnostic.create("DUPLICATE_ID", "Node ids must be unique ignoring case", identities[folded], "id"))
		identities[folded] = id
		if not NodeTypes.is_registered_type(node.type):
			result.append(Diagnostic.create("NODE_TYPE", "Unknown node type", id, "type"))
			continue
		if fixed.has(id):
			if node.type != fixed[id].type: result.append(Diagnostic.create("NODE_TYPE", "Fixed node has the wrong type", id, "type"))
			if node.parent != fixed[id].parent: result.append(Diagnostic.create("NODE_PARENT", "Fixed node has the wrong parent", id, "parent"))
			if NodeTypes.is_item_type(node.type): result.append(Diagnostic.create("RESERVED_ID", "Object uses a reserved id", id, "id"))
		else:
			if NodeTypes.is_reserved_id(id): result.append(Diagnostic.create("RESERVED_ID", "Object uses a reserved id", id, "id"))
			if not NodeTypes.is_item_type(node.type):
				result.append(Diagnostic.create("NODE_TYPE", "Fixed type cannot be used as an object", id, "type"))
			elif node.parent != NodeTypes.ITEM_TYPES[node.type] or not doc.has(node.parent):
				result.append(Diagnostic.create("NODE_PARENT", "Object has the wrong parent", id, "parent"))
		if NodeTypes.is_item_type(node.type):
			var name: String = node.props.name
			if not names.has(name): names[name] = PackedStringArray()
			names[name].append(id)
		for property in NodeTypes.props(node.type):
			if property.kind == &"node_ref":
				_reference(doc, node, property, node.props[property.name], "properties." + property.name, result)
			elif property.kind == &"struct_map":
				for key in node.props[property.name]:
					for field in property.fields:
						if field.kind == &"node_ref":
							_reference(doc, node, field, node.props[property.name][key][field.name], "properties." + property.name + "." + key + "." + field.name, result)
	for name in names:
		if names[name].size() < 2: continue
		for id in names[name]: result.append(Diagnostic.create("DUPLICATE_NAME", "Duplicate object name: " + name, id, "properties.name"))
	_terrain_overlaps(doc, result)
	return _with_uid(result, doc.uid)

static func _reference(doc: SceneDocument, node: SceneNode, spec: PropertySpec, target: String, path: String, result: Array[Diagnostic]) -> void:
	if target.is_empty(): return
	if not doc.has(target) or not String(doc.node(target).type) in spec.targets:
		result.append(Diagnostic.create("NODE_REFERENCE", "Reference must target " + ", ".join(spec.targets), node.id, path))

static func _terrain_overlaps(doc: SceneDocument, result: Array[Diagnostic]) -> void:
	var occupied := {}
	var reported := {}
	for id in doc.ids():
		var node := doc.node(id)
		if node.type != &"terrain" or node.props.kind.is_empty(): continue
		var bits: int = node.props.kind_attributes[node.props.kind].collision_layer
		if bits == 0: continue
		for cell in node.props.cells:
			if not occupied.has(cell): occupied[cell] = []
			for entry in occupied[cell]:
				var shared: int = bits & entry.bits
				var pair: String = entry.id + ":" + id
				if shared == 0 or reported.has(pair): continue
				reported[pair] = true
				var other := doc.node(entry.id)
				var conflict := TerrainRules.conflict_info(cell, shared, other.id, other.props.name)
				result.append(_overlap(node, conflict))
				result.append(_overlap(other, TerrainRules.conflict_info(cell, shared, id, node.props.name)))
			occupied[cell].append({"id": id, "bits": bits})

static func _overlap(node: SceneNode, conflict: Dictionary) -> Diagnostic:
	return Diagnostic.create("TERRAIN_OVERLAP", "Cell <%d,%d>, Layer %d overlaps %s" % [conflict.cell.x, conflict.cell.y, conflict.layer, conflict.other_name], node.id, "properties.cells")

static func _with_uid(items: Array[Diagnostic], uid: String) -> Array[Diagnostic]:
	for item in items: item.scene_uid = uid
	return items
