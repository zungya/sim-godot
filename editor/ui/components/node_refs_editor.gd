## A registered ordered reference property; only edit candidates are copied.
class_name NodeRefsEditor extends VBoxContainer

signal value_changed(value: Array)
const ROW := preload("res://editor/ui/components/node_refs_row.tscn")
@onready var add_button: Button = $Add
@onready var menu: PopupMenu = $Add/Menu
var _node: SceneNode
var _document: SceneDocument
var _spec: PropertySpec

func _ready() -> void:
	add_button.pressed.connect(_show_menu)
	menu.id_pressed.connect(func(index: int) -> void:
		var values: Array = _node.props[_spec.name].duplicate()
		values.append(menu.get_item_metadata(menu.get_item_index(index)))
		value_changed.emit(values))

func bind_value(node: SceneNode, document: SceneDocument, spec: PropertySpec, enabled: bool) -> void:
	_node = node
	_document = document
	_spec = spec
	var values: Array = node.props[spec.name]
	if $Rows.get_child_count() != values.size():
		_clear_rows()
		for index in values.size():
			var row := ROW.instantiate()
			$Rows.add_child(row)
			row.get_node("Up").pressed.connect(func() -> void: _move(index, index - 1))
			row.get_node("Down").pressed.connect(func() -> void: _move(index, index + 1))
			row.get_node("Remove").pressed.connect(func() -> void:
				var candidate: Array = _node.props[_spec.name].duplicate()
				candidate.remove_at(index)
				value_changed.emit(candidate))
	for index in values.size():
		var row := $Rows.get_child(index)
		row.get_node("Name").text = "%d. %s" % [index + 1, document.node(values[index]).props.name]
		row.get_node("Name").tooltip_text = values[index]
		row.get_node("Up").disabled = not enabled or index == 0
		row.get_node("Down").disabled = not enabled or index == values.size() - 1
		row.get_node("Remove").disabled = not enabled
	add_button.disabled = not enabled or values.size() == 100 or _available().is_empty()
	if not enabled: menu.hide()

func clear_binding() -> void:
	menu.hide()
	menu.clear()
	_clear_rows()
	_node = null
	_document = null
	add_button.disabled = true

func _clear_rows() -> void:
	for row in $Rows.get_children():
		$Rows.remove_child(row)
		row.queue_free()

func _available() -> PackedStringArray:
	var result := PackedStringArray()
	for id in _document.ids():
		if _document.node(id).type in _spec.targets and id not in _node.props[_spec.name]: result.append(id)
	return result

func _show_menu() -> void:
	menu.clear()
	for id in _available():
		menu.add_item(_document.node(id).props.name)
		menu.set_item_metadata(menu.item_count - 1, id)
	menu.reset_size()
	var transform := get_global_transform_with_canvas() if menu.is_embedded() else get_screen_transform()
	menu.position = Vector2i(transform * add_button.position + Vector2(0, add_button.size.y))
	menu.popup()

func _move(index: int, destination: int) -> void:
	var candidate: Array = _node.props[_spec.name].duplicate()
	var reference: String = candidate.pop_at(index)
	candidate.insert(destination, reference)
	value_changed.emit(candidate)
