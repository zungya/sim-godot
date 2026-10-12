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
	var node := tx.node(id)
	if kind.is_empty() or node.props.kind_attributes.has(kind): return
	var attributes: Dictionary = node.props.kind_attributes.duplicate(true)
	attributes[kind] = TerrainPresets.kind_attributes(kind)
	tx.set_value(id, "kind_attributes", attributes)

static func set_kind_attribute(tx: SceneTransaction, id: String, field: String, value: Variant) -> void:
	var node := tx.node(id)
	tx.set_value(id, "kind_attributes/" + node.props.kind + "/" + field, value)

static func edit_cells(tx: SceneTransaction, id: String, add: Array[Vector2i], remove: Array[Vector2i]) -> void:
	var size := tx.grid_size()
	var cells: Dictionary = tx.node(id).props.cells.duplicate(true)
	for cell in remove:
		if TerrainRules.contains(size, cell): cells.erase(cell)
	for cell in add:
		if TerrainRules.contains(size, cell): cells[cell] = true
	tx.set_value(id, "cells", cells)

static func resize_grid(tx: SceneTransaction, columns: int, rows: int) -> void:
	tx.set_value("grid", "columns", columns)
	tx.set_value("grid", "rows", rows)
