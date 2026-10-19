## One registered property; controls are authored once and selected by its spec.
class_name InspectorPropertyRow extends VBoxContainer

signal value_changed(value: Variant, continuous: bool)
signal editing_finished
signal input_rejected(code: String, message: String, path: String)
@onready var text_edit: LineEdit = $String
@onready var check_box: CheckBox = $Bool
@onready var number: SpinBox = $Number
@onready var options: OptionButton = $Enum
@onready var color_editor: RGBColorEditor = $Color
@onready var mask_editor: CollisionMaskEditor = $Mask
@onready var x_edit: SpinBox = $Vector/X
@onready var y_edit: SpinBox = $Vector/Y
@onready var cell_x: LineEdit = $Cell/X
@onready var cell_y: LineEdit = $Cell/Y
@onready var cells_button: Button = $Cells/Header
@onready var cells_list: ItemList = $Cells/List
@onready var key_values_editor: KeyValuesEditor = $KeyValues
@onready var actions_editor: ActionListEditor = $Actions
@onready var signals_editor: SignalListEditor = $Signals
@onready var integer_edit: LineEdit = $Integer/Edit
@onready var references_editor: NodeRefsEditor = $References
@onready var frames_editor: CellFramesEditor = $Frames
@onready var reference_button: Button = $Reference
@onready var reference_menu: PopupMenu = $Reference/Menu
@onready var behavior_editor: BehaviorTreeEditor = $BehaviorTree
@onready var route_editor: RouteEditor = $Route
var spec: PropertySpec
var _node: SceneNode
var _document: SceneDocument
var _binding := false

func _ready() -> void:
	behavior_editor.value_changed.connect(func(value: Dictionary) -> void: _emit(value))
	behavior_editor.input_rejected.connect(func(code: String, message: String, path: String) -> void: input_rejected.emit(code, message, path))
	route_editor.value_changed.connect(func(value: Array) -> void: _emit(value))
	route_editor.input_rejected.connect(func(code: String, message: String, path: String) -> void: input_rejected.emit(code, message, path))
	for editor in [key_values_editor, signals_editor, actions_editor]:
		editor.value_changed.connect(func(value: Array) -> void: _emit(value))
		editor.input_rejected.connect(func(code: String, message: String, path: String) -> void: input_rejected.emit(code, message, path))
	integer_edit.text_submitted.connect(func(_text: String) -> void: _submit_integer())
	integer_edit.focus_exited.connect(_submit_integer)
	references_editor.value_changed.connect(func(value: Array) -> void: _emit(value))
	text_edit.text_submitted.connect(func(_text: String) -> void: _submit_text())
	text_edit.focus_exited.connect(_submit_text)
	check_box.toggled.connect(func(value: bool) -> void: _emit(value))
	number.value_changed.connect(func(value: float) -> void:
		_emit(int(value) if spec.kind == &"int" else (round(value) / 100.0 if spec.editor == &"percent" else round(value * 10000.0) / 10000.0), true))
	options.item_selected.connect(func(index: int) -> void: _emit(options.get_item_metadata(index) if spec.unique else spec.options[index]))
	color_editor.color_changed.connect(func(value: Color) -> void: _emit(value, true))
	color_editor.editing_finished.connect(func() -> void: editing_finished.emit())
	mask_editor.value_changed.connect(func(value: int) -> void: _emit(value))
	for control in [number, x_edit, y_edit]:
		control.get_line_edit().text_submitted.connect(func(_text: String) -> void: editing_finished.emit())
		control.get_line_edit().focus_exited.connect(func() -> void: editing_finished.emit())
		control.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and not event.pressed: editing_finished.emit())
	for axis in 2:
		var cell_control: LineEdit = [cell_x, cell_y][axis]
		cell_control.text_submitted.connect(func(_text: String) -> void: _submit_cell(axis))
		cell_control.focus_exited.connect(func() -> void: _submit_cell(axis))
		[x_edit, y_edit][axis].value_changed.connect(func(value: float) -> void:
			if _binding: return
			var vector: Vector2 = _node.props[spec.name]
			vector[axis] = round(value * 10000.0) / 10000.0
			_emit(vector, true))
	cells_button.toggled.connect(func(expanded: bool) -> void:
		cells_list.visible = expanded
		cells_button.icon = EIcons.tex("chevron_down" if expanded else "chevron_right", 12)
		if expanded: _fill_cells())
	reference_button.pressed.connect(_show_references)
	reference_menu.id_pressed.connect(func(index: int) -> void: _emit(reference_menu.get_item_metadata(reference_menu.get_item_index(index))))

func configure(property: PropertySpec) -> void:
	spec = property
	_binding = true
	$Title.text = property.label
	for control in [$String, $Bool, $Number, $Enum, $Color, $Mask, $Vector, $Cell, $Cells, $Frames, $Reference, $References, $KeyValues, $Signals, $Actions, $Integer, $Readonly, $BehaviorTree, $Route]: control.hide()
	var kind: StringName = &"unique" if property.unique else property.editor if property.editor in [&"readonly", &"integer"] else property.kind
	var controls := {&"unique": $Enum, &"action_list": $Actions, &"key_values": $KeyValues, &"signal_list": $Signals, &"integer": $Integer, &"string": $String, &"bool": $Bool, &"int": $Number, &"float": $Number,
		&"enum": $Enum, &"color": $Color, &"bitmask32": $Mask, &"vec2": $Vector, &"cell": $Cell,
		&"cells": $Cells, &"cell_frames": $Frames, &"node_ref": $Reference, &"node_refs": $References, &"asset_path": $Readonly, &"size": $Readonly, &"readonly": $Readonly,
		&"behavior_tree": $BehaviorTree, &"route": $Route}
	controls[kind].show()
	$Integer/Unit.text = property.suffix
	if kind in [&"int", &"float"]:
		number.min_value = property.min_value * (100.0 if property.editor == &"percent" else 1.0)
		number.max_value = property.max_value * (100.0 if property.editor == &"percent" else 1.0)
		number.step = 1.0 if kind == &"int" or property.editor == &"percent" else 0.0001
		number.custom_arrow_step = 1.0 if kind == &"int" or property.editor == &"percent" else 0.1
		number.suffix = property.suffix
	if kind == &"enum":
		options.clear()
		for value in property.options: options.add_item(property.option_labels.get(value, value))
	_binding = false

func bind_value(node: SceneNode, document: SceneDocument, writable := true) -> void:
	_node = node
	_document = document
	_binding = true
	var value: Variant = node.props[spec.name]
	var enabled: bool = writable and (spec.requires.is_empty() or not node.props[spec.requires].is_empty())
	integer_edit.editable = enabled
	text_edit.editable = enabled
	check_box.disabled = not enabled
	number.editable = enabled
	options.disabled = not enabled
	color_editor.disabled = not enabled
	if not enabled:
		color_editor.popup.hide()
		reference_menu.hide()
	mask_editor.set_editable(enabled)
	for control in [x_edit, y_edit, cell_x, cell_y]: control.editable = enabled
	reference_button.disabled = not enabled
	match spec.kind:
		&"behavior_tree": behavior_editor.bind_value(node, spec, enabled)
		&"route": route_editor.bind_value(node, spec, enabled)
		&"string": text_edit.text = value
		&"bool": check_box.set_pressed_no_signal(value)
		&"int", &"float":
			if spec.unique: _unique_options()
			elif spec.editor == &"integer": integer_edit.text = str(value)
			else: number.set_value_no_signal(value * (100.0 if spec.editor == &"percent" else 1.0))
		&"enum": options.select(spec.options.find(value))
		&"color": color_editor.set_color(value)
		&"bitmask32": mask_editor.set_value(value)
		&"cell":
			cell_x.text = str(value.x)
			cell_y.text = str(value.y)
		&"vec2":
			x_edit.set_value_no_signal(value.x)
			y_edit.set_value_no_signal(value.y)
		&"node_ref": reference_button.text = "<空>" if value.is_empty() else document.node(value).props.name
		&"cells":
			cells_button.text = "%s (%d)" % [spec.label, value.size()]
			cells_list.clear()
			if cells_button.button_pressed: _fill_cells()
		&"action_list": actions_editor.bind_value(node, document, spec, enabled)
		&"key_values": key_values_editor.bind_value(node, spec, enabled)
		&"signal_list": signals_editor.bind_value(node, document, spec, enabled)
		&"node_refs": references_editor.bind_value(node, document, spec, enabled)
		&"cell_frames": pass
		_: $Readonly.text = str(value)
	if spec.editor == &"readonly": $Readonly.text = str(value)
	_binding = false

func commit() -> void:
	if spec.kind == &"behavior_tree": behavior_editor.commit()
	elif spec.kind == &"route": route_editor.commit()
	elif spec.kind == &"action_list": actions_editor.commit()
	elif spec.kind == &"key_values": key_values_editor.commit()
	elif spec.kind == &"signal_list": signals_editor.commit()
	elif spec.editor == &"integer":
		if integer_edit.has_focus(): _submit_integer()
		return
	if spec.kind == &"cell_frames": frames_editor.commit()
	if spec.kind == &"string" and text_edit.has_focus(): _submit_text()
	elif spec.kind in [&"int", &"float"] and number.get_line_edit().is_editing(): number.apply()
	elif spec.kind == &"cell":
		for axis in 2:
			if [cell_x, cell_y][axis].has_focus(): _submit_cell(axis)
	elif spec.kind == &"vec2":
		for control in [x_edit, y_edit]:
			if control.get_line_edit().is_editing(): control.apply()

func clear_binding() -> void:
	behavior_editor.clear_binding()
	route_editor.clear_binding()
	actions_editor.clear_binding()
	key_values_editor.clear_binding()
	signals_editor.clear_binding()
	integer_edit.editable = false
	references_editor.clear_binding()
	frames_editor.clear_binding()
	_node = null
	text_edit.editable = false
	cell_x.editable = false
	cell_y.editable = false
	reference_menu.hide()
	color_editor.popup.hide()

func _submit_text() -> void:
	if _node == null or not text_edit.editable: return
	var value := text_edit.text.strip_edges()
	if value != _node.props[spec.name]: _emit(value)
	else: text_edit.text = value
	editing_finished.emit()

func _emit(value: Variant, continuous := false) -> void:
	if not _binding: value_changed.emit(value, continuous)

func _fill_cells() -> void:
	cells_list.clear()
	var cells: Array = _node.props[spec.name].keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for cell: Vector2i in cells: cells_list.add_item("<%d, %d>" % [cell.x, cell.y])

func _show_references() -> void:
	reference_menu.clear()
	reference_menu.add_radio_check_item("<清除>")
	reference_menu.set_item_checked(0, _node.props[spec.name].is_empty())
	reference_menu.set_item_metadata(0, "")
	for id in _document.ids():
		var target := _document.node(id)
		if target.type in spec.targets:
			reference_menu.add_radio_check_item(target.props.name)
			reference_menu.set_item_checked(reference_menu.item_count - 1, _node.props[spec.name] == id)
			reference_menu.set_item_metadata(reference_menu.item_count - 1, id)
	reference_menu.reset_size()
	var transform := get_global_transform_with_canvas() if reference_menu.is_embedded() else get_screen_transform()
	reference_menu.position = Vector2i(transform * reference_button.position + Vector2(0, reference_button.size.y))
	reference_menu.popup()

func close_popups() -> void:
	behavior_editor.close_popups()
	actions_editor.menu.hide()
	options.get_popup().hide()
	signals_editor.menu.hide()
	references_editor.menu.hide()
	reference_menu.hide()
	reference_menu.clear()
	color_editor.popup.hide()

func _submit_cell(axis: int) -> void:
	var control: LineEdit = [cell_x, cell_y][axis]
	if _node == null or not control.editable: return
	var current: Vector2i = _node.props[spec.name]
	if control.text == str(current[axis]): return
	var parsed := StrictJson.parse(control.text)
	if not parsed.ok:
		input_rejected.emit("PROPERTY_TYPE", "坐标分量必须为整数", "")
	else:
		var components: Array = [current.x, current.y]
		components[axis] = parsed.value
		var decoded: Variant = spec.decode(components)
		if decoded is PropertySpec.DecodeError: input_rejected.emit(decoded.code, decoded.message, decoded.path)
		else: _emit(decoded)
	editing_finished.emit()

func _submit_integer() -> void:
	if not integer_edit.editable: return
	if integer_edit.text == str(_node.props[spec.name]): return
	var parsed := StrictJson.parse(integer_edit.text)
	if not parsed.ok: input_rejected.emit("PROPERTY_TYPE", "%s必须为整数" % spec.label, "")
	else:
		var value: Variant = spec.decode(parsed.value)
		if value is PropertySpec.DecodeError: input_rejected.emit(value.code, "%s：%s" % [spec.label, value.message], value.path)
		else: _emit(value)
	editing_finished.emit()

func _unique_options() -> void:
	var owners := {}
	for id in _document.ids():
		var item := _document.node(id)
		if item.type == _node.type: owners[item.props[spec.name]] = item.props.name
	options.clear()
	for value in range(int(spec.min_value), int(spec.max_value) + 1):
		options.add_item("%d · %s" % [value, owners.get(value, "空闲")])
		options.set_item_metadata(options.item_count - 1, value)
		if value == _node.props[spec.name]: options.select(options.item_count - 1)
