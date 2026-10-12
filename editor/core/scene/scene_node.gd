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

func value(path: String) -> Variant:
	var result: Variant = props
	for part in path.split("/"): result = result[part]
	return result
