## Full-scene validation and gesture previews share the same occupancy query.
class_name CellOccupancy extends RefCounted

static func layer_bits(node: SceneNode) -> int:
	var layer := NodeTypes.spec(node.type, "collision_layer")
	if layer == null: return 0
	var independent := NodeTypes.spec(node.type, "independent_occupy")
	if independent == null: return 0
	for spec in [layer, independent]:
		if not spec.requires.is_empty() and node.props[spec.requires] == "": return 0
	return occupancy_bits(node.props[independent.name], node.props[layer.name])

static func occupancy_bits(independent: bool, layer: int) -> int:
	return layer if independent else 0

static func shared_bits(first: int, second: int) -> int:
	return first & second

static func conflict(doc: SceneDocument, target: CellTarget, cells: Dictionary) -> Dictionary:
	if target.frame_index >= 0: return {}
	var bits := layer_bits(doc.node(target.node_id))
	if bits == 0: return {}
	# Preserve document order when a stroke hits several different occupants.
	for entry in _occupants(doc, target.node_id):
		for cell in cells:
			if not entry.cells.has(cell): continue
			var shared := _shared(cell, bits, entry)
			if not shared.is_empty(): return shared
	return {}

static func overlaps(doc: SceneDocument) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var occupied := {}
	var reported := {}
	for occupant in _occupants(doc):
		var target: CellTarget = occupant.target
		for cell in occupant.cells:
			if not occupied.has(cell): occupied[cell] = []
			for entry in occupied[cell]:
				var pair: String = entry.target.node_id + ":" + target.node_id
				if entry.target.node_id == target.node_id or reported.has(pair): continue
				var shared := _shared(cell, occupant.bits, entry)
				if shared.is_empty(): continue
				reported[pair] = true
				result.append({"target": target, "conflict": shared})
				result.append({"target": entry.target, "conflict": _shared(cell, entry.bits, occupant)})
			occupied[cell].append(occupant)
	return result

static func _occupants(doc: SceneDocument, excluded := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in doc.ids():
		if id == excluded: continue
		var node := doc.node(id)
		var bits := layer_bits(node)
		if bits == 0: continue
		for target in CellTarget.all_for_node(node, false):
			result.append({"target": target, "bits": bits, "name": node.props.name, "cells": target.cells(doc)})
	return result

static func _shared(cell: Vector2i, bits: int, entry: Dictionary) -> Dictionary:
	bits = shared_bits(bits, entry.bits)
	if bits == 0: return {}
	var layer := 1
	while (bits & 1) == 0:
		bits >>= 1
		layer += 1
	return {"cell": cell, "layer": layer, "other_id": entry.target.node_id, "other_name": entry.name}
