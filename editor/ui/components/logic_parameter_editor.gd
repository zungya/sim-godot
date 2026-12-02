## Binds a getter into the frozen rule; candidates are only made on submission.
class_name LogicParameterEditor extends VBoxContainer

signal value_changed(value: Variant, continuous: bool)
signal input_rejected(code: String, message: String, path: String)
signal editing_finished
signal reference_requested(id: String)
signal create_requested(type: StringName)
@onready var text_edit: LineEdit = $Text
@onready var integer_edit: LineEdit = $Integer/Edit
@onready var options: OptionButton = $Enum
@onready var reference: NodeReferenceEditor = $Reference
@onready var key_values: KeyValuesEditor = $KeyValues
var _read: Callable
var _spec: PropertySpec
var _step := 0

func _ready() -> void:
	for control in [text_edit, integer_edit]:
		control.text_submitted.connect(func(_text: String) -> void: _submit(control))
		control.focus_exited.connect(func() -> void: _submit(control))
	options.item_selected.connect(func(index: int) -> void: value_changed.emit(_spec.options[index], false))
	reference.value_changed.connect(func(id: String) -> void: value_changed.emit(id, false))
	reference.reference_requested.connect(func(id: String) -> void: reference_requested.emit(id))
	reference.create_requested.connect(func(type: StringName) -> void: create_requested.emit(type))
	key_values.value_changed.connect(func(value: Array, _origins: PackedInt32Array) -> void: value_changed.emit(value, false))
	key_values.input_rejected.connect(func(code: String, message: String, path: String) -> void: input_rejected.emit(code, message, path))
	for direction in [-1, 1]:
		var button: Button = $Integer/Down if direction < 0 else $Integer/Up
		button.button_down.connect(func() -> void:
			_step = direction
			_tick()
			if _step != 0: $Repeat.start())
		button.button_up.connect(_finish_step)
	$Repeat.timeout.connect(_tick)
	get_window().focus_exited.connect(_finish_step)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): _finish_step())

func bind_source(read: Callable, spec: PropertySpec, document: SceneDocument, enabled: bool, creation := false) -> void:
	_read = read
	_spec = spec
	$Title.text = spec.label
	text_edit.visible = spec.kind == &"string"
	$Integer.visible = spec.kind == &"int"
	options.visible = spec.kind == &"enum"
	reference.visible = spec.kind == &"node_ref"
	key_values.visible = spec.kind == &"key_values"
	var value: Variant = read.call()
	match spec.kind:
		&"node_ref":
			reference.show()
			reference.bind_value(document, spec, value, enabled, creation)
		&"enum":
			options.show()
			options.clear()
			for option in spec.options: options.add_item(spec.option_labels.get(option, option))
			options.select(spec.options.find(value))
			options.disabled = not enabled
		&"int":
			$Integer.show()
			integer_edit.text = str(value)
			integer_edit.editable = enabled
			$Integer/Down.disabled = not enabled or value <= spec.min_value
			$Integer/Up.disabled = not enabled or value >= spec.max_value
		&"string":
			text_edit.show()
			text_edit.text = value
			text_edit.editable = enabled
		&"key_values":
			key_values.show()
			key_values.bind_source(read, spec, enabled, not spec.keys_from.is_empty())
	if not enabled:
		_finish_step()
		close_popups()

func _submit(control: LineEdit) -> void:
	if not control.editable: return
	var value: Variant = control.text
	if control == integer_edit:
		if control.text == str(_read.call()): return
		var parsed := StrictJson.parse(control.text)
		if not parsed.ok:
			input_rejected.emit("PROPERTY_TYPE", UiText.t("%s must be an integer") % _spec.label, "")
			return
		value = parsed.value
	elif value == _read.call(): return
	var decoded: Variant = _spec.decode(value)
	if decoded is PropertySpec.DecodeError: input_rejected.emit(decoded.code, decoded.message, decoded.path)
	else: value_changed.emit(decoded, false)
	editing_finished.emit()

func _tick() -> void:
	var value: int = _read.call() + _step
	if value < _spec.min_value or value > _spec.max_value:
		_finish_step()
		return
	value_changed.emit(value, true)

func _finish_step() -> void:
	$Repeat.stop()
	if _step == 0: return
	_step = 0
	editing_finished.emit()

func commit() -> void:
	for control in [text_edit, integer_edit]:
		if control.has_focus(): _submit(control)
	key_values.commit()

func close_popups() -> void:
	reference.close_popup()
	options.get_popup().hide()

func clear_binding() -> void:
	_finish_step()
	text_edit.editable = false
	integer_edit.editable = false
	key_values.clear_binding()
	close_popups()
	_read = Callable()
