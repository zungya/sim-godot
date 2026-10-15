class_name SceneRules extends RefCounted

static func check_node(node: SceneNode) -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	match node.type:
		&"Grid":
			if node.props.columns * node.props.rows > 10000:
				result.append(Diagnostic.create("GRID_LIMIT", "网格总单元格数不能超过 10000", node.id, "properties.columns"))
		&"Basemap":
			var a: Vector2 = node.props.measure_start
			var b: Vector2 = node.props.measure_end
			var size: Vector2i = node.props.size
			if a == b:
				result.append(Diagnostic.create("CALIBRATION", "测量线的两个端点不能重合", node.id, "properties.measure_end"))
			for endpoint in ["measure_start", "measure_end"]:
				var point: Vector2 = node.props[endpoint]
				if point.x < 0 or point.y < 0 or point.x > size.x or point.y > size.y:
					result.append(Diagnostic.create("CALIBRATION", "测量线端点必须位于底图范围内", node.id, "properties." + endpoint))
	return result

static func check_scene(doc: SceneDocument) -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	var fixed := {}
	for entry in NodeTypes.FIXED_NODES:
		fixed[entry.id] = entry
		if not doc.has(entry.id): result.append(Diagnostic.create("MISSING_NODE", "缺少固定节点：" + entry.id, entry.id, "id"))
	var identities := {}
	var names := {}
	var grid := doc.node("grid")
	for id in doc.ids():
		var node := doc.node(id)
		if not NodeTypes.is_valid_id(id):
			result.append(Diagnostic.create("NODE_IDENTITY", "节点 id 格式无效", id, "id"))
		var folded := id.to_lower()
		if identities.has(folded):
			result.append(Diagnostic.create("DUPLICATE_ID", "节点 id 必须唯一，且不区分大小写", id, "id"))
			result.append(Diagnostic.create("DUPLICATE_ID", "节点 id 必须唯一，且不区分大小写", identities[folded], "id"))
		identities[folded] = id
		if fixed.has(id):
			if node.type != fixed[id].type: result.append(Diagnostic.create("NODE_TYPE", "固定节点的类型不正确", id, "type"))
			if node.parent != fixed[id].parent: result.append(Diagnostic.create("NODE_PARENT", "固定节点的父节点不正确", id, "parent"))
			if NodeTypes.is_item_type(node.type): result.append(Diagnostic.create("RESERVED_ID", "对象不能使用固定节点的保留 id", id, "id"))
		else:
			if NodeTypes.is_reserved_id(id): result.append(Diagnostic.create("RESERVED_ID", "对象不能使用固定节点的保留 id", id, "id"))
			if not NodeTypes.is_item_type(node.type):
				result.append(Diagnostic.create("NODE_TYPE", "固定节点类型不能用于对象节点", id, "type"))
			elif node.parent != NodeTypes.item_parent(node.type):
				result.append(Diagnostic.create("NODE_PARENT", "对象的父节点不符合类型要求", id, "parent"))
		if NodeTypes.is_item_type(node.type):
			var name: String = node.props.name
			if not names.has(name): names[name] = PackedStringArray()
			names[name].append(id)
		for property in NodeTypes.props(node.type):
			if property.kind == &"node_ref":
				_reference(doc, node, property, node.props[property.name], "properties." + property.name, result)
			elif property.kind == &"node_refs":
				var targets: Array = node.props[property.name]
				for index in targets.size():
					_reference(doc, node, property, targets[index], "properties.%s[%d]" % [property.name, index], result)
		if grid != null and grid.type == &"Grid":
			var size := Vector2i(grid.props.columns, grid.props.rows)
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
					result.append(Diagnostic.create("CELL_RANGE" if target.kind == &"cell" else "CELLS_RANGE", "%d 个格子超出当前网格范围。" % outside, id, target.field() + ("[%d]" % first if target.frame_index >= 0 else "")))
	for name in names:
		if names[name].size() < 2: continue
		for id in names[name]: result.append(Diagnostic.create("DUPLICATE_NAME", "对象名称重复：" + name, id, "properties.name"))
	for overlap in CellOccupancy.overlaps(doc):
		result.append(_overlap(doc.node(overlap.target.node_id), overlap.target.property, overlap.conflict))
	return _with_uid(result, doc.uid)

static func _reference(doc: SceneDocument, node: SceneNode, spec: PropertySpec, target: String, path: String, result: Array[Diagnostic]) -> void:
	if target.is_empty(): return
	if not doc.has(target) or not String(doc.node(target).type) in spec.targets:
		result.append(Diagnostic.create("NODE_REFERENCE", "引用必须指向已存在的目标节点，允许的类型为：" + ", ".join(spec.targets), node.id, path))

static func _overlap(node: SceneNode, property: String, conflict: Dictionary) -> Diagnostic:
	return Diagnostic.create("OCCUPANCY_OVERLAP", "对象「%s」与「%s」在坐标 [%d,%d] 的 Layer %d 重叠。" % [node.props.name, conflict.other_name, conflict.cell.x, conflict.cell.y, conflict.layer], node.id, "properties." + property)

static func _with_uid(items: Array[Diagnostic], uid: String) -> Array[Diagnostic]:
	for item in items: item.scene_uid = uid
	return items
