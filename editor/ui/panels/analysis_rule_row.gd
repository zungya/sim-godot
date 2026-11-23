class_name AnalysisRuleRow extends VBoxContainer
signal submitted(row: Dictionary)
signal removed
var registry: AnalysisRules
var document: SceneDocument
var value: Dictionary
var _rendering := false
@onready var node_type: OptionButton = $Header/NodeType
@onready var kind: OptionButton = $Header/Kind
@onready var target: OptionButton = $Target
@onready var pd: LineEdit = $Probability/PD

func _ready() -> void:
	node_type.item_selected.connect(func(index: int) -> void:
		var type: String = node_type.get_item_metadata(index)
		var row := {"node_type": type, "type": registry.entries(type)[0].id, "target": registry.targets(document, type)[0].id, "pd": value.pd}
		submitted.emit(row))
	kind.item_selected.connect(func(index: int) -> void: _change("type", kind.get_item_metadata(index)))
	target.item_selected.connect(func(index: int) -> void: _change("target", target.get_item_metadata(index)))
	pd.text_submitted.connect(func(_text: String) -> void: _submit_pd())
	pd.focus_exited.connect(_submit_pd)
	$Header/Remove.pressed.connect(removed.emit)

func present(doc: SceneDocument, types: AnalysisRules, row: Dictionary, error: String) -> void:
	_rendering = true
	document = doc
	registry = types
	value = row
	node_type.clear()
	for type in registry.node_types(): _item(node_type, type, type)
	_select(node_type, row.node_type)
	kind.clear()
	for type: AnalysisRuleType in registry.entries(row.node_type): _item(kind, type.label, type.id)
	_select(kind, row.type)
	target.clear()
	for choice: Dictionary in registry.targets(doc, row.node_type): _item(target, choice.label, choice.id)
	if not _select(target, row.target):
		_item(target, "已失效：" + row.target, row.target)
		target.select(target.item_count - 1)
	pd.text = str(row.pd)
	$Invalid.text = error
	$Invalid.visible = not error.is_empty()
	_rendering = false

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
	if _rendering or pd.text == str(value.pd): return
	var parsed := StrictJson.parse(pd.text)
	_change("pd", parsed.value if parsed.ok else null)
