## Derived reverse references and registered templates for the selected entity.
class_name NodeRulesGroup extends VBoxContainer

@onready var create_button: Button = $Create
@onready var menu: PopupMenu = $Create/Menu
var _context: EditorContext
var _references: Array[Dictionary] = []

func _ready() -> void:
	create_button.pressed.connect(func() -> void:
		menu.reset_size()
		var transform := create_button.get_global_transform_with_canvas() if menu.is_embedded() else create_button.get_screen_transform()
		menu.position = Vector2i(transform * Vector2(0, create_button.size.y))
		menu.popup())
	menu.index_pressed.connect(func(index: int) -> void:
		var template: Dictionary = menu.get_item_metadata(index)
		var source := _context.selected_node()
		var row := LogicPresentation.create(LogicTypes.find(template.category, template.type), _context.active.document, {template.parameter: source.id})
		var added := PackedStringArray()
		var errors := _context.edit(UiText.t("New rule"), func(tx: SceneTransaction) -> void:
			added.append(SceneOps.add_rule(tx, source.props.name + "·" + template.label, template.category, row)))
		if errors.is_empty(): _context.select(added[0]))

func bind(context: EditorContext) -> void:
	_context = context

func refresh() -> void:
	menu.hide()
	menu.clear()
	var node := _context.selected_node()
	if node == null:
		hide()
		return
	var templates := LogicPresentation.templates(node)
	var references := LogicPresentation.references(_context.active.document, node.id)
	visible = not templates.is_empty() or not references.is_empty()
	var addresses: Array = references.map(func(reference: Dictionary) -> Array: return [reference.id, reference.path])
	var previous: Array = _references.map(func(reference: Dictionary) -> Array: return [reference.id, reference.path])
	if addresses != previous:
		for child in $References.get_children():
			$References.remove_child(child)
			child.queue_free()
		for reference in references:
			var button: Button = $ReferenceTemplate.duplicate()
			$References.add_child(button)
			button.show()
			button.pressed.connect(func() -> void: _context.select(reference.id))
	_references = references
	for index in references.size():
		var button: Button = $References.get_child(index)
		button.text = references[index].label
		button.tooltip_text = references[index].label + "\n" + references[index].path
	for template in templates:
		menu.add_item(template.label)
		menu.set_item_metadata(menu.item_count - 1, template)
		var entry := LogicTypes.find(template.category, template.type)
		var available := not LogicPresentation.create(entry, _context.active.document, {template.parameter: node.id}).is_empty()
		menu.set_item_disabled(menu.item_count - 1, not available)
	create_button.visible = not templates.is_empty()
	create_button.disabled = not _context.can_edit()

func reference_buttons() -> Array[Node]:
	return $References.get_children()
