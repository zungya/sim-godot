## An address into a scene's cell set; it holds no copy of user data.
class_name CellTarget extends RefCounted

var node_id: String
var property: String
var kind: StringName = &"cells"

func _init(id: String, name: String, target_kind: StringName = &"cells") -> void:
	node_id = id
	property = name
	kind = target_kind

static func for_node(node: SceneNode) -> CellTarget:
	if node == null: return null
	for spec in NodeTypes.props(node.type):
		if spec.kind in [&"cells", &"cell"]: return CellTarget.new(node.id, spec.name, spec.kind)
	return null

static func all_for_node(node: SceneNode) -> Array[CellTarget]:
	var result: Array[CellTarget] = []
	for spec in NodeTypes.props(node.type):
		if spec.kind in [&"cells", &"cell"]: result.append(CellTarget.new(node.id, spec.name, spec.kind))
	return result

func cells(document: SceneDocument) -> Dictionary:
	var value: Variant = document.node(node_id).props[property]
	return {value: true} if kind == &"cell" else value
