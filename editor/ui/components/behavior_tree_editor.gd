## A path identifies the selected node; every submission copies only at the form boundary.
class_name BehaviorTreeEditor extends VBoxContainer

signal value_changed(value: Dictionary)
signal input_rejected(code: String, message: String, path: String)
@onready var tree: Tree = $Tree
@onready var add_button: Button = $Operations/Add
@onready var wrap_button: Button = $Operations/Wrap
@onready var type_button: Button = $Type
@onready var template_button: Button = $Template
var _node: SceneNode
var _spec: PropertySpec
var _selection: Array = []
var _enabled := false
var _binding := false

func _ready() -> void:
	for button in [add_button, wrap_button, type_button, template_button]: button.pressed.connect(_show_menu.bind(button))
	for button in [add_button, wrap_button, type_button]: _configure_types(button)
	var templates: PopupMenu = template_button.get_node("Menu")
	for name: String in BehaviorTemplates.all(): templates.add_item(name)
	templates.index_pressed.connect(func(index: int) -> void:
		_selection = []
		_emit(BehaviorTemplates.all()[templates.get_item_text(index)]))
	tree.item_selected.connect(func() -> void:
		if _binding: return
		_selection = tree.get_selected().get_metadata(0)
		_refresh_parameters())
	$Operations/Remove.pressed.connect(_remove)
	$Order/Up.pressed.connect(func() -> void: _move(-1))
	$Order/Down.pressed.connect(func() -> void: _move(1))
	for field in ["Ticks", "Distance", "Cell/X", "Cell/Y"]:
		var control: LineEdit = $Parameters.get_node(NodePath(field))
		control.text_submitted.connect(func(_text: String) -> void: _submit(field))
		control.focus_exited.connect(func() -> void: _submit(field))
	for target in BehaviorTreePresentation.TARGET_NAMES: $Parameters/Target.add_item(target)
	$Parameters/Target.item_selected.connect(func(index: int) -> void:
		var candidate: Dictionary = _node.props[_spec.name].duplicate(true)
		var selected := _at(candidate, _selection)
		selected.target = BehaviorTreeData.TARGETS[index]
		if selected.target == "cell": selected["cell"] = Vector2i.ZERO
		else: selected.erase("cell")
		_emit(candidate))
	$Parameters/Key.add_item("last_enemy")
	for action in (PropertySpec.ACTION_NAMES + InteractionRules.action_names()): $Parameters/Action.add_item(action)
	$Parameters/Action.item_selected.connect(func(index: int) -> void:
		var candidate: Dictionary = _node.props[_spec.name].duplicate(true)
		_at(candidate, _selection).action = (PropertySpec.ACTION_NAMES + InteractionRules.action_names())[index]
		_emit(candidate))

func _configure_types(button: Button) -> void:
	var menu: PopupMenu = button.get_node("Menu")
	for group: String in BehaviorTreePresentation.GROUPS:
		if button == wrap_button and group not in ["Composites", "Decorators"]: continue
		var submenu: PopupMenu = menu.get_node(NodePath(group))
		menu.add_submenu_node_item(group, submenu)
		for type: String in BehaviorTreePresentation.GROUPS[group]:
			submenu.add_item(BehaviorTreePresentation.NAMES[type])
			submenu.set_item_metadata(submenu.item_count - 1, type)
		submenu.index_pressed.connect(func(index: int) -> void: _operate(button, submenu.get_item_metadata(index)))

func _show_menu(button: Button) -> void:
	var menu: PopupMenu = button.get_node("Menu")
	menu.reset_size()
	var transform := button.get_global_transform_with_canvas() if menu.is_embedded() else button.get_screen_transform()
	menu.position = Vector2i(transform * Vector2(0, button.size.y))
	menu.popup()

func bind_value(node: SceneNode, spec: PropertySpec, enabled: bool) -> void:
	if _node == null or _node.id != node.id: _selection = []
	_node = node
	_spec = spec
	_enabled = enabled
	_binding = true
	tree.clear()
	_fill(node.props[spec.name], null, [])
	if tree.get_selected() == null:
		_selection = []
		tree.get_root().select(0)
	tree.scroll_to_item(tree.get_selected())
	_binding = false
	_refresh_parameters()

func _fill(value: Dictionary, parent: TreeItem, path: Array) -> void:
	var item := tree.create_item(parent)
	item.set_text(0, BehaviorTreePresentation.summary(value))
	item.set_tooltip_text(0, value.type)
	item.set_metadata(0, path)
	if path == _selection: item.select(0)
	if value.type in BehaviorTreeData.BRANCHES:
		for index in value.children.size(): _fill(value.children[index], item, path + [index])

func _at(root: Dictionary, path: Array) -> Dictionary:
	var current := root
	for index: int in path: current = current.children[index]
	return current

func _refresh_parameters() -> void:
	_binding = true
	var selected := _at(_node.props[_spec.name], _selection)
	var fields: Array = BehaviorTreeData.PARAMETERS[selected.type]
	for control in $Parameters.get_children(): control.hide()
	$Parameters/Ticks.visible = "ticks" in fields
	$Parameters/Distance.visible = "max_distance" in fields
	$Parameters/Key.visible = "key" in fields
	$Parameters/Target.visible = "target" in fields
	$Parameters/Action.visible = "action" in fields
	$Parameters/Cell.visible = "target" in fields and selected.target == "cell"
	$Parameters/TicksTitle.visible = "ticks" in fields
	$Parameters/DistanceTitle.visible = "max_distance" in fields
	$Parameters/KeyTitle.visible = "key" in fields
	$Parameters/TargetTitle.visible = "target" in fields
	$Parameters/ActionTitle.visible = "action" in fields
	if "ticks" in fields: $Parameters/Ticks.text = str(selected.ticks)
	if "max_distance" in fields: $Parameters/Distance.text = str(selected.max_distance)
	if "target" in fields:
		$Parameters/Target.select(BehaviorTreeData.TARGETS.find(selected.target))
		if selected.target == "cell":
			$Parameters/Cell/X.text = str(selected.cell.x)
			$Parameters/Cell/Y.text = str(selected.cell.y)
	if "action" in fields: $Parameters/Action.select((PropertySpec.ACTION_NAMES + InteractionRules.action_names()).find(selected.action))
	for control in [$Parameters/Ticks, $Parameters/Distance, $Parameters/Cell/X, $Parameters/Cell/Y]: control.editable = _enabled
	for control in [$Parameters/Key, $Parameters/Target, $Parameters/Action]: control.disabled = not _enabled
	add_button.disabled = not _enabled or selected.type not in BehaviorTreeData.BRANCHES or (selected.type not in ["selector", "sequence"] and not selected.children.is_empty())
	wrap_button.disabled = not _enabled
	type_button.disabled = not _enabled
	type_button.text = UiText.t("Type: ") + BehaviorTreePresentation.NAMES[selected.type]
	template_button.disabled = not _enabled
	$Operations/Remove.disabled = not _enabled or _selection.is_empty()
	var index: int = -1 if _selection.is_empty() else _selection.back()
	var siblings: Array = [] if _selection.is_empty() else _at(_node.props[_spec.name], _selection.slice(0, -1)).children
	$Order/Up.disabled = not _enabled or index <= 0
	$Order/Down.disabled = not _enabled or index < 0 or index >= siblings.size() - 1
	if not _enabled: close_popups()
	_binding = false

func _operate(button: Button, type: String) -> void:
	var candidate: Dictionary = _node.props[_spec.name].duplicate(true)
	var selected := _at(candidate, _selection)
	var replacement := BehaviorTreePresentation.create(type)
	if button == add_button:
		selected.children.append(replacement)
		_selection = _selection + [selected.children.size() - 1]
	elif button == wrap_button:
		replacement.children.append(selected)
		candidate = _replace(candidate, replacement)
	else:
		if selected.type in BehaviorTreeData.BRANCHES and not selected.children.is_empty():
			if type not in BehaviorTreeData.BRANCHES or (type not in ["selector", "sequence"] and selected.children.size() > 1):
				input_rejected.emit("PROPERTY_RANGE", UiText.t("This type cannot retain the current children. Move or delete the children first."), _path())
				return
			replacement.children = selected.children
		candidate = _replace(candidate, replacement)
	_emit(candidate)

func _replace(root: Dictionary, replacement: Dictionary) -> Dictionary:
	if _selection.is_empty(): return replacement
	_at(root, _selection.slice(0, -1)).children[_selection.back()] = replacement
	return root

func _remove() -> void:
	var candidate: Dictionary = _node.props[_spec.name].duplicate(true)
	_at(candidate, _selection.slice(0, -1)).children.remove_at(_selection.back())
	_selection = _selection.slice(0, -1)
	_emit(candidate)

func _move(delta: int) -> void:
	var candidate: Dictionary = _node.props[_spec.name].duplicate(true)
	var siblings: Array = _at(candidate, _selection.slice(0, -1)).children
	var index: int = _selection.back()
	var selected: Dictionary = siblings.pop_at(index)
	siblings.insert(index + delta, selected)
	_selection[-1] = index + delta
	_emit(candidate)

func _path() -> String:
	var path := ""
	for index: int in _selection: path += ".children[%d]" % index
	return path

func _submit(field: String) -> void:
	var control: LineEdit = $Parameters.get_node(NodePath(field))
	if _binding or not control.editable: return
	var selected := _at(_node.props[_spec.name], _selection)
	var parameter: String = {"Ticks": "ticks", "Distance": "max_distance", "Cell/X": "cell", "Cell/Y": "cell"}[field]
	var axis := 0 if field == "Cell/X" else 1
	var current: int = selected.cell[axis] if parameter == "cell" else selected[parameter]
	if control.text == str(current): return
	var parsed := StrictJson.parse(control.text)
	if not parsed.ok:
		input_rejected.emit("PROPERTY_TYPE", UiText.t("Behavior tree parameters must be integers."), _path() + "." + parameter)
		return
	var json := BehaviorTreeData.ordered(_node.props[_spec.name], true)
	var edited := _at(json, _selection)
	if parameter == "cell": edited.cell[axis] = parsed.value
	else: edited[parameter] = parsed.value
	var decoded: Variant = _spec.decode(json)
	if decoded is PropertySpec.DecodeError: input_rejected.emit(decoded.code, decoded.message, decoded.path)
	else: value_changed.emit(decoded)

func _emit(candidate: Dictionary) -> void:
	var error := _spec.check_error(candidate)
	if error != null: input_rejected.emit(error.code, error.message, error.path)
	else: value_changed.emit(candidate)

func commit() -> void:
	for field in ["Ticks", "Distance", "Cell/X", "Cell/Y"]:
		if $Parameters.get_node(NodePath(field)).has_focus(): _submit(field)

func close_popups() -> void:
	for button in [add_button, wrap_button, type_button, template_button]: button.get_node("Menu").hide()
	for control in [$Parameters/Key, $Parameters/Target, $Parameters/Action]: control.get_popup().hide()

func clear_binding() -> void:
	close_popups()
	_enabled = false
	if _node != null: _refresh_parameters()
	_node = null
	tree.clear()
