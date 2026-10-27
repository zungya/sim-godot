## All edits read the active model and submit one complete list transaction.
class_name LogicRowsEditor extends VBoxContainer

const ROW = preload("res://editor/ui/components/logic_row_editor.tscn")
@onready var add_button: Button = $Add
@onready var menu: PopupMenu = $Add/Menu
@onready var pending_reference: NodeReferenceEditor = $PendingChannel
var _context: EditorContext
var _id := ""
var _spec: PropertySpec
var _pending_type := ""
var _shown := PackedStringArray()

func _ready() -> void:
	add_button.pressed.connect(_show_add)
	menu.index_pressed.connect(func(index: int) -> void: _add(menu.get_item_metadata(index)))
	pending_reference.value_changed.connect(func(id: String) -> void: _append(_pending_type, {"target": id}))
	pending_reference.create_requested.connect(func(type: StringName) -> void: _create_channel(type, -1))

func bind(context: EditorContext, id: String, spec: PropertySpec) -> void:
	if _id != id or _context != context:
		clear_binding()
	_context = context
	_id = id
	_spec = spec
	var node := context.active.document.node(id)
	var values: Array = node.props[spec.name]
	var types := PackedStringArray()
	for row in values: types.append(row.type)
	if types != _shown:
		_clear_rows()
		for index in values.size():
			var row: LogicRowEditor = ROW.instantiate()
			$Rows.add_child(row)
			row.parameter_changed.connect(_parameter.bind(index))
			row.input_rejected.connect(func(code: String, message: String, path: String) -> void: _context.reject_form(_id, _spec.name + "[%d]" % index + path, code, message))
			row.editing_finished.connect(func() -> void: _context.active.history.seal())
			row.reference_requested.connect(func(target: String) -> void: _context.select(target))
			row.create_requested.connect(_create_channel.bind(index))
			row.move_requested.connect(_move.bind(index))
			row.remove_requested.connect(_remove.bind(index))
		_shown = types
	for index in values.size(): row_at(index).bind_value(node, spec, index, context.active.document, context.can_edit())
	$Empty.text = LogicPresentation.summary([], spec.category, context.active.document)
	$Empty.visible = values.is_empty()
	add_button.disabled = not context.can_edit() or values.size() >= 100
	if not _pending_type.is_empty():
		pending_reference.bind_value(context.active.document, LogicTypes.find(spec.category, _pending_type).parameters()[0], "", context.can_edit(), true)
		pending_reference.visible = context.can_edit()
	if not context.can_edit(): close_popups()

func row_at(index: int) -> LogicRowEditor:
	return $Rows.get_child(index)

func _show_add() -> void:
	menu.clear()
	for entry in LogicTypes.entries(_spec.category):
		menu.add_item(entry.label)
		menu.set_item_metadata(menu.item_count - 1, entry.id)
		var available := not LogicPresentation.create(entry, _context.active.document).is_empty()
		var channel := entry.parameters().any(func(p: PropertySpec) -> bool: return p.kind == &"signal_payload")
		menu.set_item_disabled(menu.item_count - 1, not available and not channel)
		menu.set_item_tooltip(menu.item_count - 1, "请先创建此类型需要的对象（地形需已加载）。" if not available and not channel else "")
	menu.reset_size()
	var transform := add_button.get_global_transform_with_canvas() if menu.is_embedded() else add_button.get_screen_transform()
	menu.position = Vector2i(transform * Vector2(0, add_button.size.y))
	menu.popup()

func _add(type: String) -> void:
	var entry := LogicTypes.find(_spec.category, type)
	if LogicPresentation.create(entry, _context.active.document).is_empty():
		_pending_type = type
		pending_reference.show()
		pending_reference.bind_value(_context.active.document, entry.parameters()[0], "", _context.can_edit(), true)
		pending_reference.show_menu()
	else: _append(type)

func _append(type: String, overrides := {}) -> void:
	var candidate: Array = _context.active.document.node(_id).props[_spec.name].duplicate(true)
	candidate.append(LogicPresentation.create(LogicTypes.find(_spec.category, type), _context.active.document, overrides))
	_submit(candidate)
	pending_reference.hide()
	_pending_type = ""

func _parameter(path: PackedStringArray, value: Variant, continuous: bool, index: int) -> void:
	var candidate: Array = _context.active.document.node(_id).props[_spec.name].duplicate(true)
	var parent: Dictionary = candidate[index]
	for key in path.slice(0, -1): parent = parent[key]
	parent[path[-1]] = value
	if path == PackedStringArray(["target"]) and candidate[index].has("payload"):
		var before: String = _context.active.document.node(_id).props[_spec.name][index].target
		if _context.active.document.node(before).type != _context.active.document.node(value).type:
			candidate[index].payload = LogicPresentation.payload(_context.active.document.node(value).type)
	_submit(candidate, "%s[%d].%s" % [_spec.name, index, ".".join(path)] if continuous else "")

func _create_channel(type: StringName, index: int) -> void:
	var errors := _context.edit("新建通道并引用", func(tx: SceneTransaction) -> void:
		var channel := tx.add_node(NodeTypes.item_parent(type), type)
		if channel == null: return
		var candidate: Array = tx.node(_id).props[_spec.name].duplicate(true)
		if index < 0: candidate.append(LogicPresentation.create(LogicTypes.find(_spec.category, _pending_type), tx.preview(), {"target": channel.id}))
		else:
			var previous_type := tx.preview().node(candidate[index].target).type
			candidate[index].target = channel.id
			if previous_type != type: candidate[index].payload = LogicPresentation.payload(type)
		tx.set_value(_id, _spec.name, candidate))
	if errors.is_empty():
		pending_reference.hide()
		_pending_type = ""

func _move(delta: int, index: int) -> void:
	var candidate: Array = _context.active.document.node(_id).props[_spec.name].duplicate(true)
	var row: Dictionary = candidate.pop_at(index)
	candidate.insert(index + delta, row)
	_submit(candidate)

func _remove(index: int) -> void:
	var candidate: Array = _context.active.document.node(_id).props[_spec.name].duplicate(true)
	candidate.remove_at(index)
	_submit(candidate)

func _submit(candidate: Array, merge_property := "") -> void:
	_context.edit("修改" + _spec.label, func(tx: SceneTransaction) -> void: tx.set_value(_id, _spec.name, candidate), _id + ":" + merge_property if not merge_property.is_empty() else "")

func commit() -> void:
	for row: LogicRowEditor in $Rows.get_children(): row.commit()

func close_popups() -> void:
	menu.hide()
	pending_reference.close_popup()
	for row: LogicRowEditor in $Rows.get_children(): row.close_popups()

func clear_binding() -> void:
	close_popups()
	_clear_rows()
	_id = ""
	_pending_type = ""
	pending_reference.hide()

func _clear_rows() -> void:
	for row: LogicRowEditor in $Rows.get_children():
		row.clear_binding()
		$Rows.remove_child(row)
		row.queue_free()
	_shown.clear()
