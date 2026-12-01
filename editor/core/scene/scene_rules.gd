class_name SceneRules extends RefCounted

static func check_node(node: SceneNode) -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	match node.type:
		&"character":
			if node.props.controller == "behaviorTree" and node.props.behavior.is_empty():
				result.append(Diagnostic.create("REQUIRED_REFERENCE", "Select a behaviorTree for the behaviorTree-controlled character first.", node.id, "properties.behavior"))
		&"Grid":
			if node.props.columns * node.props.rows > 10000:
				result.append(Diagnostic.create("GRID_LIMIT", "The grid must not contain more than 10000 cells", node.id, "properties.columns"))
		&"Basemap":
			var a: Vector2 = node.props.measure_start
			var b: Vector2 = node.props.measure_end
			var size: Vector2i = node.props.size
			if a == b:
				result.append(Diagnostic.create("CALIBRATION", "Measurement endpoints must be distinct", node.id, "properties.measure_end"))
			for endpoint in ["measure_start", "measure_end"]:
				var point: Vector2 = node.props[endpoint]
				if point.x < 0 or point.y < 0 or point.x > size.x or point.y > size.y:
					result.append(Diagnostic.create("CALIBRATION", "Measurement endpoints must lie within the basemap", node.id, "properties." + endpoint))
	return result

static func check_scene(doc: SceneDocument) -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	var fixed := {}
	for entry in NodeTypes.FIXED_NODES:
		fixed[entry.id] = entry
		if not doc.has(entry.id): result.append(Diagnostic.create("MISSING_NODE", "Missing fixed node: " + entry.id, entry.id, "id"))
	var identities := {}
	var names := {}
	var counts := {}
	var unique_values := {}
	var grid := doc.node("grid")
	for id in doc.ids():
		var node := doc.node(id)
		if NodeTypes.max_count(node.type) > 0:
			if not counts.has(node.type): counts[node.type] = []
			counts[node.type].append(id)
		if not NodeTypes.is_valid_id(id):
			result.append(Diagnostic.create("NODE_IDENTITY", "Invalid node id", id, "id"))
		var folded := id.to_lower()
		if identities.has(folded):
			result.append(Diagnostic.create("DUPLICATE_ID", "Node ids must be unique, ignoring case", id, "id"))
			result.append(Diagnostic.create("DUPLICATE_ID", "Node ids must be unique, ignoring case", identities[folded], "id"))
		identities[folded] = id
		if fixed.has(id):
			if node.type != fixed[id].type: result.append(Diagnostic.create("NODE_TYPE", "Incorrect type for a fixed node", id, "type"))
			if node.parent != fixed[id].parent: result.append(Diagnostic.create("NODE_PARENT", "Incorrect parent for a fixed node", id, "parent"))
			if NodeTypes.is_item_type(node.type): result.append(Diagnostic.create("RESERVED_ID", "Objects must not use reserved fixed-node ids", id, "id"))
		else:
			if NodeTypes.is_reserved_id(id): result.append(Diagnostic.create("RESERVED_ID", "Objects must not use reserved fixed-node ids", id, "id"))
			if not NodeTypes.is_item_type(node.type):
				result.append(Diagnostic.create("NODE_TYPE", "Fixed-node types must not be used for objects", id, "type"))
			elif node.parent != NodeTypes.item_parent(node.type):
				result.append(Diagnostic.create("NODE_PARENT", "Object parent does not match its registered type", id, "parent"))
		if NodeTypes.is_item_type(node.type):
			var name: String = node.props.name
			if not names.has(name): names[name] = PackedStringArray()
			names[name].append(id)
		for property in NodeTypes.props(node.type):
			if property.unique:
				var key := [node.type, property.name, node.props[property.name]]
				if not unique_values.has(key): unique_values[key] = []
				unique_values[key].append(id)
			if property.kind == &"node_ref":
				_reference(doc, node, property, node.props[property.name], "properties." + property.name, result)
			elif property.kind == &"logic_rows":
				for index in node.props[property.name].size():
					var row: Dictionary = node.props[property.name][index]
					var path := "properties.%s[%d]" % [property.name, index]
					for parameter in LogicTypes.find(property.category, row.type).parameters():
						if parameter.kind != &"node_ref": continue
						var target: String = row[parameter.name]
						if _reference(doc, node, parameter, target, path + "." + parameter.name, result) and row.has("payload") and parameter.name == "target":
							_check_payload(doc.node(target), row.payload, id, path + ".payload", result)
		if grid != null and grid.type == &"Grid":
			var size := Vector2i(grid.props.columns, grid.props.rows)
			for property in NodeTypes.props(node.type):
				if property.kind == &"route":
					for index in node.props[property.name].size():
						if not CellShapes.contains(size, node.props[property.name][index].cell):
							result.append(Diagnostic.create("CELL_RANGE", "Route point is outside the current grid.", id, "properties.%s[%d].cell" % [property.name, index]))
				elif property.kind == &"behavior_tree":
					for entry in BehaviorTreeData.cells(node.props[property.name]):
						if not CellShapes.contains(size, entry.cell): result.append(Diagnostic.create("CELL_RANGE", "Behavior tree target cell is outside the current grid.", id, "properties." + property.name + entry.path))
			for target in CellTarget.all_for_node(node):
				var outside := 0
				var first := -1
				var index := 0
				for cell in target.cells(doc):
					if not CellShapes.contains(size, cell):
						outside += 1
						if first == -1: first = index
					index += 1
				if outside > 0:
					result.append(Diagnostic.create("CELL_RANGE" if target.kind == &"cell" else "CELLS_RANGE", "%d cells are outside the current grid." % outside, id, target.field() + ("[%d]" % first if target.frame_index >= 0 else "")))
	for key in unique_values:
		if unique_values[key].size() < 2: continue
		for id in unique_values[key]: result.append(Diagnostic.create("UNIQUE_VALUE", "%s must be unique among objects of the same type." % NodeTypes.spec(key[0], key[1]).label, id, "properties." + key[1]))
	for type in counts:
		if counts[type].size() <= NodeTypes.max_count(type): continue
		for id in counts[type]: result.append(Diagnostic.create("NODE_COUNT", _limit_message(type), id, "type"))
	for name in names:
		if names[name].size() < 2: continue
		for id in names[name]: result.append(Diagnostic.create("DUPLICATE_NAME", "Duplicate object name: " + name, id, "properties.name"))
	for overlap in CellOccupancy.overlaps(doc):
		result.append(_overlap(doc.node(overlap.target.node_id), overlap.target.property, overlap.conflict))
	return _with_uid(result, doc.uid)

static func _reference(doc: SceneDocument, node: SceneNode, spec: PropertySpec, target: String, path: String, result: Array[Diagnostic]) -> bool:
	if target.is_empty():
		if spec.required: result.append(Diagnostic.create("REQUIRED_REFERENCE", "Select a target for %s." % spec.name, node.id, path))
		return not spec.required
	if not doc.has(target) or not String(doc.node(target).type) in spec.targets:
		result.append(Diagnostic.create("NODE_REFERENCE", "Reference must point to an existing node of an allowed type: " + ", ".join(spec.targets), node.id, path))
		return false
	if spec.loaded and doc.node(target).props.kind.is_empty():
		result.append(Diagnostic.create("NODE_REFERENCE", "Referenced terrain must be loaded.", node.id, path))
		return false
	return true

static func _overlap(node: SceneNode, property: String, conflict: Dictionary) -> Diagnostic:
	return Diagnostic.create("OCCUPANCY_OVERLAP", "Objects %s and %s overlap at [%d,%d] on Layer %d." % [node.props.name, conflict.other_name, conflict.cell.x, conflict.cell.y, conflict.layer], node.id, "properties." + property)

static func _with_uid(items: Array[Diagnostic], uid: String) -> Array[Diagnostic]:
	for item in items: item.scene_uid = uid
	return items

static func _check_payload(channel: SceneNode, payload: Dictionary, id: String, path: String, result: Array[Diagnostic]) -> void:
	var fields := NodeTypes.signal_payload(channel.type)
	var names := PackedStringArray()
	for field in fields: names.append(field.name)
	for name in payload:
		if name not in names: result.append(Diagnostic.create("UNKNOWN_PROPERTY", "Signal payload contains an unregistered field: " + str(name), id, path + "." + str(name)))
	for field in fields:
		if not payload.has(field.name):
			result.append(Diagnostic.create("MISSING_PROPERTY", "Signal payload is missing field: " + field.name, id, path + "." + field.name))
			continue
		var error := field.check_error(payload[field.name])
		if error != null:
			result.append(Diagnostic.create(error.code, error.message, id, path + "." + field.name + error.path))
			continue
		if not field.keys_from.is_empty():
			var mismatch := SignalFields.mismatch(channel.props[field.keys_from], payload[field.name])
			if not mismatch.is_empty(): result.append(Diagnostic.create("SIGNAL_FIELDS", "Channel %s: %s" % [channel.props.name, mismatch.message], id, path + "." + field.name + mismatch.path))

static func creation_error(doc: SceneDocument, type: StringName) -> String:
	var limit := NodeTypes.max_count(type)
	if limit == 0: return ""
	var count := 0
	for id in doc.ids():
		if doc.node(id).type == type: count += 1
	return _limit_message(type) if count >= limit else ""

static func _limit_message(type: StringName) -> String:
	return "A scene can contain at most %d %s objects." % [NodeTypes.max_count(type), type]
