## Visible point markers are registered separately from cell-set fills.
class_name CellMarkers extends RefCounted

static var _registry := {
	&"jump": {"start": "S", "end": "E"},
	&"camera": {"position": "camera"},
}

static func for_node(node: SceneNode) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _registry.has(node.type): return result
	for property in _registry[node.type]:
		result.append({"node_id": node.id, "property": property, "cell": node.props[property], "label": _registry[node.type][property]})
	return result
