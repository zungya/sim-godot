## Route rows always read the bound model; only a submitted operation builds a candidate.
class_name RouteEditor extends VBoxContainer

signal value_changed(value: Array)
signal input_rejected(code: String, message: String, path: String)
const ROW := preload("res://editor/ui/components/route_row.tscn")
var _node: SceneNode
var _spec: PropertySpec

func _ready() -> void:
	$Clear.pressed.connect(func() -> void: value_changed.emit([]))

func bind_value(node: SceneNode, spec: PropertySpec, enabled: bool) -> void:
	_node = node
	_spec = spec
	var values: Array = node.props[spec.name]
	if $Rows.get_child_count() != values.size():
		_clear_rows()
		for index in values.size():
			var row := ROW.instantiate()
			$Rows.add_child(row)
			for field in ["Cell/X", "Cell/Y", "Wait/Edit"]:
				var control: LineEdit = row.get_node(NodePath(field))
				control.text_submitted.connect(func(_text: String) -> void: _submit(index, field))
				control.focus_exited.connect(func() -> void: _submit(index, field))
			row.get_node("Header/Remove").pressed.connect(func() -> void:
				var candidate: Array = _node.props[_spec.name].duplicate(true)
				candidate.remove_at(index)
				value_changed.emit(candidate))
			row.get_node("Header/Up").pressed.connect(func() -> void: _move(index, -1))
			row.get_node("Header/Down").pressed.connect(func() -> void: _move(index, 1))
	for index in values.size():
		var row := $Rows.get_child(index)
		row.get_node("Header/Number").text = UiText.t("Route point %d") % (index + 1)
		row.get_node("Cell/X").text = str(values[index].cell.x)
		row.get_node("Cell/Y").text = str(values[index].cell.y)
		row.get_node("Wait/Edit").text = str(values[index].wait)
		for field in ["Cell/X", "Cell/Y", "Wait/Edit"]: row.get_node(NodePath(field)).editable = enabled
		row.get_node("Header/Remove").disabled = not enabled
		row.get_node("Header/Up").disabled = not enabled or index == 0
		row.get_node("Header/Down").disabled = not enabled or index == values.size() - 1
	$Empty.visible = values.is_empty()
	$Clear.disabled = not enabled or values.is_empty()

func _submit(index: int, field: String) -> void:
	var control: LineEdit = $Rows.get_child(index).get_node(NodePath(field))
	if not control.editable: return
	var point: Dictionary = _node.props[_spec.name][index]
	var axis := 0 if field == "Cell/X" else 1
	if control.text == str(point.wait if field == "Wait/Edit" else point.cell[axis]): return
	var path := "[%d].%s" % [index, "wait" if field == "Wait/Edit" else "cell"]
	var parsed := StrictJson.parse(control.text)
	if not parsed.ok:
		input_rejected.emit("PROPERTY_TYPE", UiText.t("Route coordinates and wait ticks must be integers."), path)
		return
	var candidate: Array = _spec.encode(_node.props[_spec.name])
	if field == "Wait/Edit": candidate[index].wait = parsed.value
	else: candidate[index].cell[axis] = parsed.value
	var decoded: Variant = _spec.decode(candidate)
	if decoded is PropertySpec.DecodeError: input_rejected.emit(decoded.code, decoded.message, decoded.path)
	else: value_changed.emit(decoded)

func _move(index: int, delta: int) -> void:
	var candidate: Array = _node.props[_spec.name].duplicate(true)
	var point: Dictionary = candidate.pop_at(index)
	candidate.insert(index + delta, point)
	value_changed.emit(candidate)

func commit() -> void:
	for index in $Rows.get_child_count():
		for field in ["Cell/X", "Cell/Y", "Wait/Edit"]:
			if $Rows.get_child(index).get_node(NodePath(field)).has_focus(): _submit(index, field)

func clear_binding() -> void:
	_clear_rows()
	_node = null
	$Clear.disabled = true

func _clear_rows() -> void:
	for row in $Rows.get_children():
		for field in ["Cell/X", "Cell/Y", "Wait/Edit"]:
			var control: LineEdit = row.get_node(NodePath(field))
			for signal_name in ["text_submitted", "focus_exited"]:
				for connection in control.get_signal_connection_list(signal_name): control.disconnect(signal_name, connection.callable)
		$Rows.remove_child(row)
		row.queue_free()
