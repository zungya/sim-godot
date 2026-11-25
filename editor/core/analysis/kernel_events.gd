## All reported measurements come from actual kernel records and completed-world observations.
class_name AnalysisKernelEvents extends RefCounted
var document: SceneDocument
var intruder: String
var rules: Array
var registry: AnalysisRules
var dynamic: AnalysisDynamicRules
var events: Array = []
var actions: Array = []
var cells: Array = []
var steps := 0
var destructions := 0
var removed := {}
var opened := {}
var _cursor := 0
var _world_cursor := 0
var _inside := {}
var _detectors := {}
var _position: Vector2i

func _init(doc: SceneDocument, actor: String, values: Array, types: AnalysisRules, sources: AnalysisDynamicRules) -> void:
	document = doc
	intruder = actor
	rules = values
	registry = types
	dynamic = sources
	for source: Dictionary in sources.sources:
		if source.type.phase != "detector": continue
		if not _detectors.has(source.source): _detectors[source.source] = []
		_detectors[source.source].append(source)

func observe(kernel: Simulation, frame: Dictionary) -> void:
	var position: Vector2i = kernel.properties(intruder).position
	if cells.is_empty():
		_position = position
		cells.append(position)
		_entry(kernel, null, position)
	for record: Dictionary in kernel.events(intruder, _cursor):
		if record.kind == "action":
			var action := {"name": record.action, "time": record.time, "from": _position, "to": position}
			if record.action == "destroy" and record.success:
				var cell: Vector2i = record.cell if record.has("cell") else kernel.properties(record.target).position
				action.source = record.target
				action.cell = cell
				destructions += 1
				for index: int in registry.resolve(document.node(record.target), rules):
					var type := registry.find(rules[index].type)
					if not type.dynamic and type.event == "destroy": _append(index, record.target, type.event, record.time, cell)
			if position != _position:
				_entry(kernel, _position, position)
				steps += 1
				cells.append(position)
			actions.append(action)
			_position = position
		for source: Dictionary in _detectors.get(record.get("source_id", ""), []):
			if source.type.matches_event(record, source.node):
				_append(source.rule, source.source, source.type.event, record.time, _position)
	_cursor = kernel.event_count(intruder)
	if kernel.exists(intruder):
		for index in dynamic.sources.size():
			var source: Dictionary = dynamic.sources[index]
			if source.type.phase == "detector": continue
			var now: bool = source.type.coverage(frame, source.node).has(position)
			if now and not _inside.get(index, false): _append(source.rule, source.source, source.type.event, kernel.time, position)
			_inside[index] = now
	# The restart graph must reflect every actual destruction, including guards and logic doors.
	for index in range(_world_cursor, kernel.world_events.size()):
		var record: Dictionary = kernel.world_events[index]
		if record.kind == "action" and record.action == "destroy" and record.success:
			var cell: Vector2i = record.cell if record.has("cell") else kernel.properties(record.target).position
			removed[[record.target, cell]] = true
		elif record.kind in ["open", "close"]:
			for id in document.ids():
				var node := document.node(id)
				if node.type == &"terrain" and not node.props.kind.is_empty():
					if kernel.is_open_terrain(id): opened[id] = true
					else: opened.erase(id)
	_world_cursor = kernel.world_events.size()

func graph_removed() -> Dictionary:
	var result := removed.duplicate()
	for id: String in opened:
		for cell: Vector2i in document.node(id).props.cells: result[[id, cell]] = true
	return result

func measured(time: int, response: int) -> Dictionary:
	return AnalysisPath.measure({"time": time, "actions": actions, "events": events, "cells": cells,
		"steps": steps, "destructions": destructions}, response)

func _entry(kernel: Simulation, before: Variant, position: Vector2i) -> void:
	for id in document.ids():
		var node := document.node(id)
		if node.type not in [&"terrain", &"area", &"detection"]: continue
		if node.type == &"terrain" and node.props.kind.is_empty(): continue
		if node.type == &"detection" and node.props.faction == document.node(intruder).props.faction: continue
		var geometry: Dictionary = kernel.properties(id).cells
		if not geometry.has(position): continue
		for index: int in registry.resolve(node, rules):
			var type := registry.find(rules[index].type)
			if not type.dynamic and type.event != "destroy" and type.accepts_entry(before != null and geometry.has(before)):
				_append(index, id, type.event, kernel.time, position)

func _append(index: int, source: String, kind: String, time: int, cell: Vector2i) -> void:
	events.append({"rule": index, "source": source, "kind": kind, "time": time,
		"tick": time / 60.0, "cell": cell, "pd": float(rules[index].pd)})
