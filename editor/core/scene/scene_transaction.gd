class_name SceneTransaction extends RefCounted

var _document: SceneDocument
var _label: String
var _replaced: Dictionary = {}
var _removed := PackedStringArray()
var _errors: Array[Diagnostic] = []

func _init(doc: SceneDocument, label: String) -> void:
	_document = doc
	_label = label

func node(id: String) -> SceneNode:
	if not _replaced.has(id): _replaced[id] = _document.node(id).clone()
	return _replaced[id]

func set_value(id: String, path: String, value: Variant) -> bool:
	var item := node(id)
	var spec := NodeTypes.spec(item.type, path)
	if spec == null:
		_errors.append(Diagnostic.create("UNKNOWN_PROPERTY", "Unregistered property: " + path, id, "properties." + path.replace("/", ".")))
		return false
	var error := spec.check_error(value)
	if error != null:
		_errors.append(Diagnostic.create(error.code, error.message, id, "properties." + path.replace("/", ".") + error.path))
		return false
	var parts := path.split("/")
	var target: Dictionary = item.props
	for index in parts.size() - 1: target = target[parts[index]]
	target[parts[-1]] = value.duplicate(true) if spec.kind in [&"cells", &"struct_map"] else value
	return true

func add_node(parent: String, type: StringName) -> SceneNode:
	if not NodeTypes.is_item_type(type):
		_errors.append(Diagnostic.create("NODE_TYPE", "Only registered object types can be added", "", "type"))
		return null
	var view := preview()
	var used_ids := {}
	var used_names := {}
	for id in view.ids():
		used_ids[id.to_lower()] = true
		var item := view.node(id)
		if NodeTypes.has_prop(item.type, "name"): used_names[item.props.name.to_lower()] = true
	var base := String(type)
	var id := base
	var number := 2
	while NodeTypes.is_reserved_id(id) or used_ids.has(id.to_lower()):
		id = base + "_%d" % number
		number += 1
	var name := base
	number = 2
	while used_names.has(name.to_lower()):
		name = base + " (%d)" % number
		number += 1
	var item := NodeTypes.new_node(type, id, parent)
	item.props.name = name
	_replaced[id] = item
	return item

func replace_node(item: SceneNode) -> void:
	var original := _document.node(item.id)
	var field := ""
	if original == null: field = "id"
	elif original.type != item.type: field = "type"
	elif original.parent != item.parent: field = "parent"
	if not field.is_empty():
		_errors.append(Diagnostic.create("IMMUTABLE_IDENTITY", "Text cannot change id, type or parent", item.id, field))
		return
	_replaced[item.id] = item.clone()

func remove_node(id: String) -> void:
	_replaced.erase(id)
	if _document.has(id) and not id in _removed: _removed.append(id)

func grid_size() -> Vector2i:
	return preview().grid_size()

func preview() -> SceneDocument:
	return _document.overlay(_replaced, _removed)

func validate() -> Array[Diagnostic]:
	var result: Array[Diagnostic] = _errors.duplicate()
	for id in _replaced:
		var item: SceneNode = _replaced[id]
		var original := _document.node(id)
		if item.id != id or (original != null and (item.type != original.type or item.parent != original.parent)):
			result.append(Diagnostic.create("IMMUTABLE_IDENTITY", "Node identity is immutable", id, "id"))
			continue
		for field in item.props:
			if not NodeTypes.has_prop(item.type, field): result.append(Diagnostic.create("UNKNOWN_PROPERTY", "Unregistered property", id, "properties." + field))
		for spec in NodeTypes.props(item.type):
			if not item.props.has(spec.name): result.append(Diagnostic.create("MISSING_PROPERTY", "Missing property", id, "properties." + spec.name))
	if result.is_empty():
		for id in _replaced: result.append_array(SceneRules.check_node(_replaced[id]))
	if result.is_empty(): result.append_array(SceneRules.check_scene(preview()))
	for diagnostic in result: diagnostic.scene_uid = _document.uid
	return result

func commit() -> SceneEdit:
	var edit := SceneEdit.new()
	edit.label = _label
	for id in _removed:
		edit.before[id] = _document.node(id)
		edit.after[id] = null
		edit.positions[id] = _document.ids().find(id)
		edit.structural = true
	for id in _replaced:
		var original := _document.node(id)
		var replacement: SceneNode = _replaced[id]
		if original != null and original.props == replacement.props: continue
		edit.before[id] = original
		edit.after[id] = replacement
		replacement.revision = _document.next_revision()
		edit.structural = edit.structural or original == null
	return null if edit.after.is_empty() else edit
