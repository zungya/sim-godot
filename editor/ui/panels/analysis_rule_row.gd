class_name AnalysisRuleRow extends VBoxContainer
signal submitted(row: Dictionary)
signal type_requested(node_type: String)
signal removed
var registry: AnalysisRules
var document: SceneDocument
var value: Dictionary
var _rendering := false
@onready var node_type: OptionButton = $Header/NodeType
@onready var kind: OptionButton = $Kind
@onready var target: OptionButton = $Target
@onready var pd: LineEdit = $Probability/PD

func _ready() -> void:
	node_type.item_selected.connect(func(index: int) -> void: type_requested.emit(node_type.get_item_metadata(index)))
	kind.item_selected.connect(func(index: int) -> void: _change("type", kind.get_item_metadata(index)))
	target.item_selected.connect(func(index: int) -> void: _change("target", target.get_item_metadata(index)))
	pd.text_submitted.connect(func(_text: String) -> void: _submit_pd())
	pd.focus_exited.connect(_submit_pd)
	$Header/Remove.pressed.connect(removed.emit)

func present(doc: SceneDocument, types: AnalysisRules, row: Dictionary, error: String, locked := false) -> void:
	_rendering = true
	document = doc
	registry = types
	value = row
	node_type.clear()
	for type in registry.node_types(true): _item(node_type, type, type)
	_select(node_type, row.node_type)
	kind.clear()
	for type: AnalysisRuleType in registry.entries(row.node_type, true): _item(kind, type.label, type.id)
	_select(kind, row.type)
	target.clear()
	for choice: Dictionary in registry.targets(doc, row.node_type): _item(target, choice.label, choice.id)
	if not _select(target, row.target):
		_item(target, UiText.t("Invalid: ") + row.target, row.target)
		target.select(target.item_count - 1)
	for button: OptionButton in [node_type, kind, target]:
		button.disabled = locked
		button.tooltip_text = button.text
	pd.editable = not locked
	$Header/Remove.disabled = locked
	pd.text = str(row.pd)
	$Invalid.text = error
	$Invalid.visible = not error.is_empty()
	pd.set_block_signals(false)
	_rendering = false

func commit() -> bool:
	var pending := not _rendering and pd.editable and pd.text != str(value.pd)
	_submit_pd()
	return pending

func clear_binding() -> void:
	pd.set_block_signals(true)
	pd.release_focus()

func _item(button: OptionButton, text: String, key: String) -> void:
	button.add_item(text)
	button.set_item_metadata(button.item_count - 1, key)

func _select(button: OptionButton, key: String) -> bool:
	for index in button.item_count:
		if button.get_item_metadata(index) == key:
			button.select(index)
			return true
	return false

func _change(field: String, content: Variant) -> void:
	var row := value.duplicate()
	row[field] = content
	submitted.emit(row)

func _submit_pd() -> void:
	if _rendering or not pd.editable or pd.text == str(value.pd): return
	var parsed := StrictJson.parse(pd.text)
	_change("pd", parsed.value if parsed.ok else null)
