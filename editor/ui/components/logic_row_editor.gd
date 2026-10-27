class_name LogicRowEditor extends VBoxContainer

signal parameter_changed(path: PackedStringArray, value: Variant, continuous: bool)
signal input_rejected(code: String, message: String, path: String)
signal editing_finished
signal reference_requested(id: String)
signal create_requested(type: StringName)
signal move_requested(delta: int)
signal remove_requested
const PARAMETER = preload("res://editor/ui/components/logic_parameter_editor.tscn")
@onready var header: Button = $Header/Expand
var _node: SceneNode
var _property: String
var _index: int
var _fields := {}

func _ready() -> void:
	header.toggled.connect(func(expanded: bool) -> void:
		$Parameters.visible = expanded
		$Summary.visible = not expanded)
	$Header/Up.pressed.connect(func() -> void: move_requested.emit(-1))
	$Header/Down.pressed.connect(func() -> void: move_requested.emit(1))
	$Header/Remove.pressed.connect(func() -> void: remove_requested.emit())

func bind_value(node: SceneNode, spec: PropertySpec, index: int, doc: SceneDocument, enabled: bool) -> void:
	_node = node
	_property = spec.name
	_index = index
	var row: Dictionary = node.props[spec.name][index]
	var entry := LogicTypes.find(spec.category, row.type)
	var declarations: Array[Dictionary] = []
	for parameter in entry.parameters():
		if parameter.kind == &"signal_payload":
			for field in NodeTypes.signal_payload(doc.node(row.target).type): declarations.append({"path": PackedStringArray([parameter.name, field.name]), "spec": field})
		else: declarations.append({"path": PackedStringArray([parameter.name]), "spec": parameter})
	var names: Array = declarations.map(func(field: Dictionary) -> String: return ".".join(field.path))
	if _fields.keys() != names:
		_clear_fields()
		for field in declarations:
			var editor: LogicParameterEditor = PARAMETER.instantiate()
			$Parameters.add_child(editor)
			_fields[".".join(field.path)] = editor
			editor.value_changed.connect(func(value: Variant, continuous: bool) -> void: parameter_changed.emit(field.path, value, continuous))
			editor.input_rejected.connect(func(code: String, message: String, path: String) -> void: input_rejected.emit(code, message, "." + ".".join(field.path) + path))
			editor.editing_finished.connect(func() -> void: editing_finished.emit())
			editor.reference_requested.connect(func(id: String) -> void: reference_requested.emit(id))
			editor.create_requested.connect(func(type: StringName) -> void: create_requested.emit(type))
	for field in declarations:
		var editor: LogicParameterEditor = _fields[".".join(field.path)]
		editor.bind_source(func() -> Variant: return _value(field.path), field.spec, doc, enabled, row.has("payload") and field.spec.kind == &"node_ref")
	header.text = entry.label
	$Summary.text = LogicPresentation.row_summary(row, spec.category, doc)
	$Header/Up.disabled = not enabled or index == 0
	$Header/Down.disabled = not enabled or index == node.props[spec.name].size() - 1
	$Header/Remove.disabled = not enabled

func parameter_for(path: String) -> LogicParameterEditor:
	return _fields[path]

func _value(path: PackedStringArray) -> Variant:
	var value: Variant = _node.props[_property][_index]
	for key in path: value = value[key]
	return value

func commit() -> void:
	for editor: LogicParameterEditor in _fields.values(): editor.commit()

func close_popups() -> void:
	for editor: LogicParameterEditor in _fields.values(): editor.close_popups()

func clear_binding() -> void:
	for editor: LogicParameterEditor in _fields.values(): editor.clear_binding()
	_node = null

func _clear_fields() -> void:
	for editor: LogicParameterEditor in _fields.values():
		editor.clear_binding()
		$Parameters.remove_child(editor)
		editor.queue_free()
	_fields.clear()
