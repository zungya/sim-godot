## An address into a scene's cell set; it holds no copy of user data.
class_name CellTarget extends RefCounted

var node_id: String
var property: String
var kind: StringName = &"cells"

func _init(id: String, name: String) -> void:
	node_id = id
	property = name

static func for_node(node: SceneNode) -> CellTarget:
	if node == null: return null
	for spec in NodeTypes.props(node.type):
		if spec.kind == &"cells": return CellTarget.new(node.id, spec.name)
	return null

static func all_for_node(node: SceneNode) -> Array[CellTarget]:
	var result: Array[CellTarget] = []
	for spec in NodeTypes.props(node.type):
		if spec.kind == &"cells": result.append(CellTarget.new(node.id, spec.name))
	return result

func cells(document: SceneDocument) -> Dictionary:
	return document.node(node_id).props[property]
