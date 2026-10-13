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
	var cells: Dictionary = tx.node(id).props.cells.duplicate(true)
	for cell in remove: cells.erase(cell)
	for cell in add: cells[cell] = true
	tx.set_value(id, "cells", cells)

static func resize_grid(tx: SceneTransaction, columns: int, rows: int) -> void:
	tx.set_value("grid", "columns", columns)
	tx.set_value("grid", "rows", rows)
	var view := tx.preview()
	var size := view.grid_size()
	for id in view.ids():
		var item := view.node(id)
		if item.type != &"terrain": continue
		var cells: Dictionary = item.props.cells.duplicate(true)
		for cell in cells.keys():
			if not TerrainRules.contains(size, cell): cells.erase(cell)
		tx.set_value(id, "cells", cells)
