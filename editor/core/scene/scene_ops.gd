class_name SceneOps extends RefCounted

static func set_visible(tx: SceneTransaction, id: String, value: bool) -> void:
	tx.set_value(id, "visible", value)

static func rename(tx: SceneTransaction, id: String, name: String) -> void:
	tx.set_value(id, "name", name.strip_edges())

static func add_node(tx: SceneTransaction, parent: String, type: StringName) -> String:
	var node := tx.add_node(parent, type)
	return "" if node == null else node.id

static func set_terrain_kind(tx: SceneTransaction, id: String, kind: String) -> void:
	if not tx.set_value(id, "kind", kind): return
	if kind.is_empty(): return
	var attributes := TerrainPresets.kind_attributes(kind)
	for name in attributes: tx.set_value(id, name, attributes[name])

static func edit_cells(tx: SceneTransaction, id: String, add: Array[Vector2i], remove: Array[Vector2i]) -> void:
	edit_cell_target(tx, CellTarget.new(id, "cells"), add, remove)

static func edit_cell_target(tx: SceneTransaction, target: CellTarget, add: Array[Vector2i], remove: Array[Vector2i]) -> void:
	var cells: Dictionary = tx.node(target.node_id).props[target.property].duplicate(true)
	for cell in remove: cells.erase(cell)
	for cell in add: cells[cell] = true
	tx.set_value(target.node_id, target.property, cells)

static func resize_grid(tx: SceneTransaction, columns: int, rows: int) -> void:
	tx.set_value("grid", "columns", columns)
	tx.set_value("grid", "rows", rows)
	var view := tx.preview()
	var size := view.grid_size()
	for id in view.ids():
		var item := view.node(id)
		for target in CellTarget.all_for_node(item):
			if target.kind != &"cells": continue
			var cells: Dictionary = target.cells(view).duplicate(true)
			for cell in cells.keys():
				if not CellShapes.contains(size, cell): cells.erase(cell)
			tx.set_value(id, target.property, cells)

static func place_node(tx: SceneTransaction, parent: String, type: StringName, points: Array[Vector2i]) -> String:
	var node := tx.add_node(parent, type)
	if node == null: return ""
	var index := 0
	for spec in NodeTypes.props(type):
		if spec.kind != &"cell": continue
		tx.set_value(node.id, spec.name, points[index])
		index += 1
	return node.id

static func delete_node(tx: SceneTransaction, id: String) -> void:
	tx.remove_node(id)
