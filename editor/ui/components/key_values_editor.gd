## Model references and text controls; only a submitted candidate is copied.
class_name KeyValuesEditor extends VBoxContainer

signal value_changed(value: Array)
signal input_rejected(code: String, message: String, path: String)
const ROW := preload("res://editor/ui/components/key_values_row.tscn")
var _read: Callable
var _spec: PropertySpec

func _ready() -> void:
	$Add.pressed.connect(func() -> void:
		var candidate: Array = _read.call().duplicate(true)
		var keys: Array = candidate.map(func(row: Dictionary) -> String: return row.key)
		var key := "property"
		var number := 2
		while key in keys:
			key = "property_%d" % number
			number += 1
		candidate.append({"key": key, "value": ""})
		_emit(candidate))

func bind_value(node: SceneNode, spec: PropertySpec, enabled: bool) -> void:
	bind_source(func() -> Array: return node.props[spec.name], spec, enabled)

func bind_source(read: Callable, spec: PropertySpec, enabled: bool) -> void:
	_read = read
	_spec = spec
	var values: Array = read.call()
	if $Rows.get_child_count() != values.size():
		_clear_rows()
		for index in values.size():
			var row := ROW.instantiate()
			$Rows.add_child(row)
			for field in ["key", "value"]:
				var control := _control(row, field)
				control.text_submitted.connect(func(_text: String) -> void: _submit(index, field))
				control.focus_exited.connect(func() -> void: _submit(index, field))
			row.get_node("Header/Up").pressed.connect(func() -> void: _move(index, index - 1))
			row.get_node("Header/Down").pressed.connect(func() -> void: _move(index, index + 1))
			row.get_node("Header/Remove").pressed.connect(func() -> void:
				var candidate: Array = _read.call().duplicate(true)
				candidate.remove_at(index)
				_emit(candidate))
	for index in values.size():
		var row := $Rows.get_child(index)
		for field in ["key", "value"]:
			var control := _control(row, field)
			control.text = values[index][field]
			control.editable = enabled
		row.get_node("Header/Up").disabled = not enabled or index == 0
		row.get_node("Header/Down").disabled = not enabled or index == values.size() - 1
		row.get_node("Header/Remove").disabled = not enabled
	$Add.disabled = not enabled or values.size() == 100

func commit() -> void:
	for index in $Rows.get_child_count():
		for field in ["key", "value"]:
			if _control($Rows.get_child(index), field).has_focus(): _submit(index, field)

func clear_binding() -> void:
	_clear_rows()
	_read = Callable()
	$Add.disabled = true

func _clear_rows() -> void:
	for row in $Rows.get_children():
		for field in ["key", "value"]:
			var control := _control(row, field)
			for signal_name in ["text_submitted", "focus_exited"]:
				for connection in control.get_signal_connection_list(signal_name): control.disconnect(signal_name, connection.callable)
		$Rows.remove_child(row)
		row.queue_free()

func _control(row: Node, field: String) -> LineEdit:
	return row.get_node("Header/Key" if field == "key" else "Value")

func _submit(index: int, field: String) -> void:
	var text := _control($Rows.get_child(index), field).text
	if text == _read.call()[index][field]: return
	var candidate: Array = _read.call().duplicate(true)
	candidate[index][field] = text
	_emit(candidate)

func _move(index: int, destination: int) -> void:
	var candidate: Array = _read.call().duplicate(true)
	var row: Dictionary = candidate.pop_at(index)
	candidate.insert(destination, row)
	_emit(candidate)

func _emit(candidate: Array) -> void:
	var error := _spec.check_error(candidate)
	if error != null: input_rejected.emit(error.code, error.message, error.path)
	else: value_changed.emit(candidate)
