class_name SceneNode extends RefCounted

var id: String
var type: StringName
var parent: String
var props: Dictionary
var revision: int

func clone() -> SceneNode:
	var copy := SceneNode.new()
	copy.id = id
	copy.type = type
	copy.parent = parent
	copy.props = props.duplicate(true)
	copy.revision = revision
	return copy

func freeze() -> void:
	for spec in NodeTypes.props(type):
		if spec.kind == &"behavior_tree": BehaviorTreeData.freeze(props[spec.name])
		elif spec.kind in [&"cells", &"node_refs"]: props[spec.name].make_read_only()
		elif spec.kind in [&"cell_frames", &"key_values", &"signal_list", &"action_list", &"route"]:
			for frame in props[spec.name]:
				if spec.kind == &"cell_frames": frame.cells.make_read_only()
				elif spec.kind == &"signal_list": frame.payload.make_read_only()
				frame.make_read_only()
			props[spec.name].make_read_only()
	props.make_read_only()
