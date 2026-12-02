## Fixed-order actions bind directly to the frozen model; only submissions copy values.
class_name ActionListEditor extends VBoxContainer

signal value_changed(value: Array)
signal input_rejected(code: String, message: String, path: String)
const ROW := preload("res://editor/ui/components/action_list_row.tscn")
@onready var add_button: Button = $Add
@onready var menu: PopupMenu = $Add/Menu
@onready var attack_row: VBoxContainer = $Attack
@onready var attack_values: Label = $Attack/Row/Values
var _node: SceneNode
var _spec: PropertySpec

func _ready() -> void:
	add_button.pressed.connect(func() -> void:
		menu.clear()
		for name in _available():
			menu.add_item(name)
			menu.set_item_metadata(menu.item_count - 1, name)
		menu.reset_size()
		var transform := get_global_transform_with_canvas() if menu.is_embedded() else get_screen_transform()
		menu.position = Vector2i(transform * add_button.position + Vector2(0, add_button.size.y))
		menu.popup())
	menu.id_pressed.connect(func(index: int) -> void:
		var name: String = menu.get_item_metadata(menu.get_item_index(index))
		var candidate: Array = _node.props[_spec.name].duplicate(true)
		candidate.append({"name": name} if name in ["destroy", "jump"] else {"name": name, "quota": 1})
		_emit(candidate))

func bind_value(node: SceneNode, document: SceneDocument, spec: PropertySpec, enabled: bool) -> void:
	_node = node
	_spec = spec
	bind_rule(document.node("map"))
	var values: Array = node.props[spec.name]
	var shown: Array = []
	for row in $Rows.get_children(): shown.append(row.get_node("Name").text)
	if shown != values.map(func(action: Dictionary) -> String: return action.name):
		_clear_rows()
		for index in values.size():
			var row := ROW.instantiate()
			$Rows.add_child(row)
			row.get_node("Quota").text_submitted.connect(func(_text: String) -> void: _submit(index))
			row.get_node("Quota").focus_exited.connect(func() -> void: _submit(index))
			row.get_node("Remove").pressed.connect(func() -> void:
				var candidate: Array = _node.props[_spec.name].duplicate(true)
				candidate.remove_at(index)
				_emit(candidate))
	for index in values.size():
		var row := $Rows.get_child(index)
		var action: Dictionary = values[index]
		var target_cost: bool = action.name in ["destroy", "jump"]
		row.get_node("Name").text = action.name
		row.get_node("Quota").visible = not target_cost
		row.get_node("Quota").editable = enabled and not target_cost
		if not target_cost: row.get_node("Quota").text = str(action.quota)
		row.get_node("Unit").visible = not target_cost
		row.get_node("TargetCost").visible = target_cost
		row.get_node("TargetCost").text = UiText.t("Set by jump") if action.name == "jump" else UiText.t("Set by target")
		row.get_node("Remove").disabled = not enabled or action.name == "wait"
	add_button.disabled = not enabled or _available().is_empty()

func bind_rule(map: SceneNode) -> void:
	attack_row.visible = map.props.interaction_rule == "fps"
	if attack_row.visible: attack_values.text = "%d quota · %d health" % [map.props.fps_attack_quota, map.props.fps_attack_damage]

func commit() -> void:
	for index in $Rows.get_child_count():
		if $Rows.get_child(index).get_node("Quota").has_focus(): _submit(index)

func clear_binding() -> void:
	menu.hide()
	menu.clear()
	_clear_rows()
	_node = null
	attack_row.hide()
	add_button.disabled = true

func _clear_rows() -> void:
	for row in $Rows.get_children():
		var edit: LineEdit = row.get_node("Quota")
		for signal_name in ["text_submitted", "focus_exited"]:
			for connection in edit.get_signal_connection_list(signal_name): edit.disconnect(signal_name, connection.callable)
		$Rows.remove_child(row)
		row.queue_free()

func _available() -> PackedStringArray:
	var names: Array = _node.props[_spec.name].map(func(action: Dictionary) -> String: return action.name)
	var result := PackedStringArray()
	for name in PropertySpec.ACTION_NAMES:
		if name not in names: result.append(name)
	return result

func _submit(index: int) -> void:
	var text: String = $Rows.get_child(index).get_node("Quota").text
	if text == str(_node.props[_spec.name][index].quota): return
	var parsed := StrictJson.parse(text)
	if not parsed.ok:
		input_rejected.emit("PROPERTY_TYPE", UiText.t("Action Quota must be an integer"), "[%d].quota" % index)
		return
	var candidate: Array = _node.props[_spec.name].duplicate(true)
	candidate[index].quota = parsed.value
	_emit(candidate)

func _emit(candidate: Array) -> void:
	var error := _spec.check_error(candidate)
	if error != null: input_rejected.emit(error.code, error.message, error.path)
	else: value_changed.emit(candidate)
