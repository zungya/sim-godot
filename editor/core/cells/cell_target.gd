## An address into a scene's cell set; it holds no copy of user data.
class_name CellTarget extends RefCounted

var node_id: String
var property: String
var frame_index := -1
var kind: StringName = &"cells"
var node_type: StringName

func _init(id: String, name: String, target_kind: StringName = &"cells", frame := -1, type: StringName = &"") -> void:
	node_id = id
	property = name
	kind = target_kind
	frame_index = frame
	node_type = type

static func for_node(node: SceneNode) -> CellTarget:
	if node == null: return null
	for spec in NodeTypes.props(node.type):
		if spec.kind in [&"cells", &"cell"]: return CellTarget.new(node.id, spec.name, spec.kind, -1, node.type)
	return null

static func all_for_node(node: SceneNode, include_frames := true) -> Array[CellTarget]:
	var result: Array[CellTarget] = []
	for spec in NodeTypes.props(node.type):
		if spec.kind in [&"cells", &"cell"]: result.append(CellTarget.new(node.id, spec.name, spec.kind, -1, node.type))
		elif include_frames and spec.kind == &"cell_frames":
			for index in node.props[spec.name].size(): result.append(CellTarget.new(node.id, spec.name, &"cells", index, node.type))
	return result

func field() -> String:
	return "properties." + property + ("[%d].cells" % frame_index if frame_index >= 0 else "")

func cells(document: SceneDocument) -> Dictionary:
	var value: Variant = document.node(node_id).props[property]
	if frame_index >= 0: return value[frame_index].cells
	return {value: true} if kind == &"cell" else value
