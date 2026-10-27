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
		if spec.kind == &"logic_rows": _freeze_logic(props[spec.name])
		elif spec.kind == &"behavior_tree": BehaviorTreeData.freeze(props[spec.name])
		elif spec.kind in [&"cells"]: props[spec.name].make_read_only()
		elif spec.kind in [&"cell_frames", &"key_values", &"action_list", &"route"]:
			for frame in props[spec.name]:
				if spec.kind == &"cell_frames": frame.cells.make_read_only()
				frame.make_read_only()
			props[spec.name].make_read_only()
	props.make_read_only()

static func _freeze_logic(value: Variant) -> void:
	if value is Array or value is Dictionary:
		for child in (value.values() if value is Dictionary else value): _freeze_logic(child)
		value.make_read_only()
