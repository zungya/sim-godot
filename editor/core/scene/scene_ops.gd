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
	var cells: Dictionary = target.cells(tx.preview()).duplicate(true)
	for cell in remove: cells.erase(cell)
	for cell in add: cells[cell] = true
	set_target_cells(tx, target, cells)

static func resize_grid(tx: SceneTransaction, columns: int, rows: int) -> void:
	tx.set_value("grid", "columns", columns)
	tx.set_value("grid", "rows", rows)
	var view := tx.preview()
	var size := view.grid_size()
	for id in view.ids():
		var item := view.node(id)
		var frame_updates := {}
		for target in CellTarget.all_for_node(item):
			if target.kind != &"cells": continue
			var cells: Dictionary = target.cells(view).duplicate(true)
			for cell in cells.keys():
				if not CellShapes.contains(size, cell): cells.erase(cell)
			if target.frame_index < 0: tx.set_value(id, target.property, cells)
			else:
				if not frame_updates.has(target.property): frame_updates[target.property] = item.props[target.property].duplicate(true)
				frame_updates[target.property][target.frame_index].cells = cells
		for property in frame_updates: tx.set_value(id, property, frame_updates[property])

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

static func set_target_cells(tx: SceneTransaction, target: CellTarget, cells: Dictionary) -> void:
	if target.frame_index < 0:
		tx.set_value(target.node_id, target.property, cells)
	else:
		var frames: Array = tx.node(target.node_id).props[target.property].duplicate(true)
		frames[target.frame_index].cells = cells
		tx.set_value(target.node_id, target.property, frames)

static func add_frame(tx: SceneTransaction, id: String, property: String) -> void:
	var frames: Array = tx.node(id).props[property].duplicate(true)
	frames.append({"ticks": 1, "cells": {}})
	tx.set_value(id, property, frames)

static func remove_frame(tx: SceneTransaction, id: String, property: String, index: int) -> void:
	var frames: Array = tx.node(id).props[property].duplicate(true)
	frames.remove_at(index)
	tx.set_value(id, property, frames)

static func move_frame(tx: SceneTransaction, id: String, property: String, index: int, destination: int) -> void:
	var frames: Array = tx.node(id).props[property].duplicate(true)
	var frame: Dictionary = frames.pop_at(index)
	frames.insert(destination, frame)
	tx.set_value(id, property, frames)

static func frame_ticks(tx: SceneTransaction, id: String, property: String, index: int, ticks: Variant) -> void:
	var frames: Array = tx.node(id).props[property].duplicate(true)
	frames[index].ticks = ticks
	tx.set_value(id, property, frames)

static func set_unique_value(tx: SceneTransaction, id: String, property: String, value: Variant) -> void:
	var source := tx.node(id)
	var previous: int = source.props[property]
	var view := tx.preview()
	for other_id in view.ids():
		var other := view.node(other_id)
		if other_id != id and other.type == source.type and other.props[property] == value:
			tx.set_value(other_id, property, previous)
			break
	tx.set_value(id, property, value)

static func add_rule(tx: SceneTransaction, base_name: String, property: String, row: Dictionary) -> String:
	var used := {}
	var view := tx.preview()
	for id in view.ids():
		var item := view.node(id)
		if NodeTypes.has_prop(item.type, "name"): used[item.props.name.to_lower()] = true
	var name := base_name.left(256)
	var number := 2
	while used.has(name.to_lower()):
		var suffix := " (%d)" % number
		name = base_name.left(256 - suffix.length()) + suffix
		number += 1
	var rule := tx.add_node(NodeTypes.item_parent(&"rule"), &"rule")
	if rule == null: return ""
	tx.set_value(rule.id, "name", name)
	tx.set_value(rule.id, property, [row])
	return rule.id

static func set_signal_fields(tx: SceneTransaction, id: String, property: String, fields: Array, origins: PackedInt32Array) -> void:
	var payload_field := NodeTypes.signal_declaration(tx.node(id).type, property)
	if not tx.set_value(id, payload_field.keys_from, fields): return
	var view := tx.preview()
	for source in view.ids():
		var node := view.node(source)
		if node.type != &"rule": continue
		for spec in NodeTypes.props(node.type):
			if spec.kind != &"logic_rows": continue
			var candidate: Array = node.props[spec.name].duplicate(true)
			for row: Dictionary in candidate:
				if row.has("payload") and row.target == id: row.payload.merge(SignalFields.synchronize(payload_field.name, fields, row.payload[payload_field.name], origins), true)
			if candidate != node.props[spec.name]: tx.set_value(source, spec.name, candidate)

static func set_signal_target(tx: SceneTransaction, id: String, property: String, index: int, target: String) -> void:
	var candidate: Array = tx.node(id).props[property].duplicate(true)
	var channel := tx.node(target)
	var payload := {}
	for field in NodeTypes.signal_payload(channel.type):
		payload.merge(SignalFields.payload(field.name, channel.props[field.keys_from], candidate[index].payload[field.name]))
	candidate[index].payload = payload
	candidate[index].target = target
	tx.set_value(id, property, candidate)

static func create_signal_target(tx: SceneTransaction, id: String, property: String, index: int, type: StringName) -> void:
	var channel := tx.add_node(NodeTypes.item_parent(type), type)
	if channel != null: set_signal_target(tx, id, property, index, channel.id)
