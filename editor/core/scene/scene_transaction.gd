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
	# Callers only read this view; all writes go through the transaction's entry points.
	if not _replaced.has(id): _replaced[id] = _document.node(id).clone()
	return _replaced[id]

func set_value(id: String, name: String, value: Variant) -> bool:
	var item := node(id)
	var spec := NodeTypes.spec(item.type, name)
	if spec == null:
		_errors.append(Diagnostic.create("UNKNOWN_PROPERTY", "Unregistered property: " + name, id, "properties." + name))
		return false
	var error := spec.check_error(value)
	if error != null:
		_errors.append(Diagnostic.create(error.code, error.message, id, "properties." + name + error.path))
		return false
	item.props[name] = spec.canonical(value)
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
	var number := 1 if NodeTypes.is_reserved_id(base) else 2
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
	for spec in NodeTypes.props(type):
		if not spec.unique: continue
		var used := {}
		for other_id in view.ids():
			var other := view.node(other_id)
			if other.type == type: used[other.props[spec.name]] = true
		var available := int(spec.min_value)
		while available <= spec.max_value and used.has(available): available += 1
		if available > spec.max_value:
			var reason := SceneRules.creation_error(view, type)
			_errors.append(Diagnostic.create("NODE_COUNT" if not reason.is_empty() else "UNIQUE_VALUE", reason if not reason.is_empty() else "No available value for \"%s\"." % spec.label, id, "properties." + spec.name))
			return null
		item.props[spec.name] = available
	_replaced[id] = item
	return item

func replace_node(item: SceneNode) -> void:
	var original := _document.node(item.id)
	var field := ""
	if original == null: field = "id"
	elif original.type != item.type: field = "type"
	elif original.parent != item.parent: field = "parent"
	if not field.is_empty():
		_errors.append(Diagnostic.create("IMMUTABLE_IDENTITY", "Node text cannot change id, type or parent", item.id, field))
		return
	for spec in NodeTypes.props(item.type):
		if spec.editor == &"readonly" and original.props[spec.name] != item.props[spec.name]:
			_errors.append(Diagnostic.create("READONLY_PROPERTY", "Node text cannot change a read-only property: " + spec.name, item.id, "properties." + spec.name))
	_replaced[item.id] = item.clone()

func remove_node(id: String) -> void:
	if NodeTypes.is_reserved_id(id):
		_errors.append(Diagnostic.create("FIXED_NODE", "Fixed nodes cannot be deleted.", id, "id"))
		return
	_replaced.erase(id)
	if _document.has(id) and not id in _removed: _removed.append(id)

func grid_size() -> Vector2i:
	return preview().grid_size()

func preview() -> SceneDocument:
	return _document.overlay(_replaced, _removed)

func validate() -> Array[Diagnostic]:
	var result: Array[Diagnostic] = _errors.duplicate()
	if result.is_empty():
		for id in _replaced: result.append_array(SceneRules.check_node(_replaced[id]))
	if result.is_empty(): result.append_array(SceneRules.check_scene(preview()))
	var view := preview()
	for diagnostic in result:
		diagnostic.scene_uid = _document.uid
		if diagnostic.code != "NODE_REFERENCE": continue
		var source := view.node(diagnostic.node_id)
		var field := diagnostic.field.trim_prefix("properties.")
		var bracket := field.find("[")
		var property := field if bracket < 0 else field.left(bracket)
		var target := ""
		if bracket < 0: target = source.props[property]
		else:
			var row: Dictionary = source.props[property][field.substr(bracket + 1, field.find("]") - bracket - 1).to_int()]
			target = row[field.substr(field.find("]") + 2)]
		if target in _removed:
			diagnostic.message = "Cannot delete \"%s\": %s \"%s\" still references it." % [_document.node(target).props.name, "rule" if source.type == &"rule" else "object", source.props.name]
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
		replacement.freeze()
		edit.structural = edit.structural or original == null
	return null if edit.after.is_empty() else edit
