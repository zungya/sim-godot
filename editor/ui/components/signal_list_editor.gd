## Expansion belongs to this inspector; payload fields come from the target registry.
class_name SignalListEditor extends VBoxContainer

signal value_changed(value: Array)
signal input_rejected(code: String, message: String, path: String)
const ROW := preload("res://editor/ui/components/signal_list_row.tscn")
const FIELD := preload("res://editor/ui/components/signal_payload_field.tscn")
@onready var add_button: Button = $Add
@onready var menu: PopupMenu = $Add/Menu
var _node: SceneNode
var _document: SceneDocument
var _spec: PropertySpec
var _expanded: Array[bool] = []
var _enabled := true

func _ready() -> void:
	add_button.pressed.connect(_show_menu)
	menu.id_pressed.connect(func(index: int) -> void:
		var choice: Dictionary = menu.get_item_metadata(menu.get_item_index(index))
		var payload := {}
		for field in NodeTypes.signal_payload(choice.type): payload[field.name] = field.default
		var candidate: Array = _node.props[_spec.name].duplicate(true)
		candidate.append({"target": choice.id, "payload": payload})
		value_changed.emit(candidate)
		if _node.props[_spec.name].size() == candidate.size():
			_expanded[-1] = true
			_refresh())

func bind_value(node: SceneNode, document: SceneDocument, spec: PropertySpec, enabled: bool) -> void:
	_expanded = _expansion_for(node.props[spec.name])
	_node = node
	_document = document
	_spec = spec
	_enabled = enabled
	var values: Array = node.props[spec.name]
	if $Rows.get_child_count() != values.size():
		_clear_rows()
		for index in values.size():
			var row := ROW.instantiate()
			$Rows.add_child(row)
			row.get_node("Header/Toggle").pressed.connect(func() -> void:
				_expanded[index] = not _expanded[index]
				_refresh())
			row.get_node("Header/Up").pressed.connect(func() -> void: _move(index, index - 1))
			row.get_node("Header/Down").pressed.connect(func() -> void: _move(index, index + 1))
			row.get_node("Header/Remove").pressed.connect(func() -> void:
				var candidate: Array = _node.props[_spec.name].duplicate(true)
				var states: Array[bool] = _expanded.duplicate()
				candidate.remove_at(index)
				states.remove_at(index)
				value_changed.emit(candidate)
				if _node.props[_spec.name].size() == candidate.size():
					_expanded = states
					_refresh())
	_refresh()

func commit() -> void:
	for index in $Rows.get_child_count():
		for field in $Rows.get_child(index).get_node("Fields").get_children():
			if field.get_node("Edit").has_focus(): _submit(index, field.get_meta("spec"))

func clear_binding() -> void:
	menu.hide()
	menu.clear()
	_clear_rows()
	_node = null
	_expanded.clear()
	add_button.disabled = true

func _expansion_for(values: Array) -> Array[bool]:
	var result: Array[bool] = []
	var previous: Array = [] if _node == null else _node.props[_spec.name]
	var used := {}
	var all_matched := true
	for value in values:
		var match_index := -1
		for index in previous.size():
			if not used.has(index) and previous[index] == value:
				match_index = index
				break
		if match_index < 0:
			all_matched = false
			result.append(false)
		else:
			used[match_index] = true
			result.append(_expanded[match_index])
	# An in-place text edit retains its row's expansion; reordered rows follow their data.
	return _expanded.duplicate() if not all_matched and values.size() == previous.size() else result

func _refresh() -> void:
	var values: Array = _node.props[_spec.name]
	for index in values.size():
		var row := $Rows.get_child(index)
		var target := _document.node(values[index].target)
		var fields := NodeTypes.signal_payload(target.type)
		var names: Array = []
		for field in fields: names.append(field.name)
		var body := row.get_node("Fields")
		var shown: Array = []
		for field in body.get_children(): shown.append(String(field.name))
		if shown != names:
			_clear_fields(body)
			for field_spec in fields:
				var field := FIELD.instantiate()
				field.name = field_spec.name
				field.set_meta("spec", field_spec)
				body.add_child(field)
				field.get_node("Title").text = field_spec.label
				field.get_node("Edit").text_submitted.connect(func(_text: String) -> void: _submit(index, field_spec))
				field.get_node("Edit").focus_exited.connect(func() -> void: _submit(index, field_spec))
		var summary := PackedStringArray()
		for field_spec in fields:
			body.get_node(NodePath(field_spec.name + "/Edit")).text = values[index].payload[field_spec.name]
			body.get_node(NodePath(field_spec.name + "/Edit")).editable = _enabled
			summary.append(values[index].payload[field_spec.name])
		var toggle: Button = row.get_node("Header/Toggle")
		toggle.set_pressed_no_signal(_expanded[index])
		toggle.icon = EIcons.tex("chevron_down" if _expanded[index] else "chevron_right", 12)
		toggle.text = "%d. %s" % [index + 1, target.props.name] + (" · " + " / ".join(summary) if not _expanded[index] else "")
		toggle.tooltip_text = toggle.text
		body.visible = _expanded[index]
		row.get_node("Header/Up").disabled = not _enabled or index == 0
		row.get_node("Header/Down").disabled = not _enabled or index == values.size() - 1
		row.get_node("Header/Remove").disabled = not _enabled
	add_button.disabled = not _enabled or values.size() == 100 or _available().is_empty()

func _clear_fields(body: Node) -> void:
	for field in body.get_children():
		var control: LineEdit = field.get_node("Edit")
		for signal_name in ["text_submitted", "focus_exited"]:
			for connection in control.get_signal_connection_list(signal_name): control.disconnect(signal_name, connection.callable)
		body.remove_child(field)
		field.queue_free()

func _clear_rows() -> void:
	for row in $Rows.get_children():
		_clear_fields(row.get_node("Fields"))
		$Rows.remove_child(row)
		row.queue_free()

func _available() -> PackedStringArray:
	var result := PackedStringArray()
	for id in _document.ids():
		if _document.node(id).type in _spec.targets: result.append(id)
	return result

func _show_menu() -> void:
	menu.clear()
	for id in _available():
		menu.add_item(_document.node(id).props.name)
		menu.set_item_metadata(menu.item_count - 1, {"id": id, "type": _document.node(id).type})
	menu.reset_size()
	var transform := get_global_transform_with_canvas() if menu.is_embedded() else get_screen_transform()
	menu.position = Vector2i(transform * add_button.position + Vector2(0, add_button.size.y))
	menu.popup()

func _move(index: int, destination: int) -> void:
	var candidate: Array = _node.props[_spec.name].duplicate(true)
	var states: Array[bool] = _expanded.duplicate()
	var row: Dictionary = candidate.pop_at(index)
	var expanded: bool = states.pop_at(index)
	candidate.insert(destination, row)
	states.insert(destination, expanded)
	value_changed.emit(candidate)
	if _node.props[_spec.name] == candidate:
		_expanded = states
		_refresh()

func _submit(index: int, field_spec: PropertySpec) -> void:
	var control: LineEdit = $Rows.get_child(index).get_node(NodePath("Fields/" + field_spec.name + "/Edit"))
	if control.text == _node.props[_spec.name][index].payload[field_spec.name]: return
	var error := field_spec.check_error(control.text)
	if error != null:
		input_rejected.emit(error.code, error.message, "[%d].payload.%s%s" % [index, field_spec.name, error.path])
		return
	var candidate: Array = _node.props[_spec.name].duplicate(true)
	candidate[index].payload[field_spec.name] = control.text
	value_changed.emit(candidate)
