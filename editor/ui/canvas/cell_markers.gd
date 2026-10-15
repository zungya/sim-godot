## Shape and label are metadata shared by committed markers and placement previews.
class_name CellMarkers extends RefCounted

static var _registry := {
	&"jump": {"start": {"label": "S", "shape": &"circle"}, "end": {"label": "E", "shape": &"circle"}},
	&"camera": {"position": {"label": "", "shape": &"camera"}},
	&"character": {"position": {"label": "", "shape": &"person"}},
	&"object": {"position": {"label": "", "shape": &"item"}},
}

static func at(type: StringName, property: String, cell: Vector2i, id := "") -> Dictionary:
	var marker: Dictionary = _registry[type][property].duplicate()
	marker.merge({"node_id": id, "property": property, "cell": cell, "facing": "up"})
	marker["color"] = Color("337ca9") if marker.shape == &"circle" else Color(NodeTypes.spec(type, "color").default, NodeTypes.spec(type, "opacity").default)
	if marker.shape == &"person": marker.facing = NodeTypes.spec(type, "facing").default
	return marker

static func for_node(node: SceneNode) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _registry.has(node.type): return result
	for property in _registry[node.type]:
		var marker := at(node.type, property, node.props[property], node.id)
		if marker.shape == &"person": marker.facing = node.props.facing
		if marker.shape != &"circle": marker.color = Color(node.props.color, node.props.opacity)
		result.append(marker)
	return result
