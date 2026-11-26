## Read-only projection of a successful route. Times use the kernel's 1/60 tick units.
class_name AnalysisPlayback extends RefCounted

const ACTIONS := {"up": "向上", "down": "向下", "left": "向左", "right": "向右", "jump": "跳跃", "destroy": "破坏", "wait": "等待", "pick": "拾取", "attack": "攻击"}

static func entries(document: SceneDocument, path: Dictionary, rules: Array, every_step: bool) -> Array:
	var result: Array = [{"time": 0, "kind": "start", "text": "起点 · %s" % path.cells[0]}]
	var registry := AnalysisRules.new()
	for index in path.events.size():
		var event: Dictionary = path.events[index]
		result.append({"time": event.time, "kind": "pd", "text": "%s · %s · pd %s · %s%s" % [document.node(event.source).props.name,
			registry.find(rules[event.rule].type).label, event.pd, "及时" if event.timely else "不及时", " · CDP" if path.cdp == index else ""]})
	var destructions := {}
	var previous := 0
	var wait: Dictionary = {}
	for index in path.actions.size():
		var action: Dictionary = path.actions[index]
		if action.name == "wait":
			if wait.is_empty(): wait = {"time": previous, "end": action.time, "cell": action.from}
			else: wait.end = action.time
		elif not wait.is_empty():
			_wait_entry(result, wait)
			wait = {}
		if action.name == "destroy":
			destructions[[action.time, action.source, action.cell]] = true
			result.append({"time": action.time, "kind": "destroy", "text": "破坏「%s」 · %s" % [document.node(action.source).props.name, action.cell]})
		if every_step: result.append({"time": action.time, "kind": "step", "text": "第 %d 步 · %s · %s" % [index + 1, ACTIONS[action.name], action.to]})
		previous = action.time
	if not wait.is_empty(): _wait_entry(result, wait)
	if path.has("trace"):
		for frame: Dictionary in path.trace:
			for change: Dictionary in frame.display.destroyed:
				var key := [change.time, change.source, change.cell]
				if destructions.has(key): continue
				destructions[key] = true
				result.append({"time": change.time, "kind": "destroy", "text": "破坏「%s」 · %s" % [document.node(change.source).props.name, change.cell]})
	var deviations := {}
	for info: Dictionary in path.get("verification", {}).values():
		if not info.deviation.is_empty(): deviations[info.deviation.time] = true
	for time: int in deviations: result.append({"time": time, "kind": "deviation", "text": "与预演存在偏差 · 显示实际内核轨迹"})
	result.append({"time": path.time, "kind": "goal", "text": "到达终点 · %s" % path.cells[-1]})
	for index in result.size(): result[index].order = index
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time or (a.time == b.time and a.order < b.order))
	return result

static func _wait_entry(entries: Array, wait: Dictionary) -> void:
	entries.append({"time": wait.time, "kind": "wait", "text": "等待 %s tick · 至 tick %s · %s" % [(wait.end - wait.time) / 60.0, wait.end / 60.0, wait.cell]})

static func sample(document: SceneDocument, intruder: String, path: Dictionary, time: int) -> Dictionary:
	if path.has("trace"):
		var frames: Array = path.trace
		var low := 0
		var high := frames.size()
		while low + 1 < high:
			var mid := (low + high) / 2
			if frames[mid].time <= time: low = mid
			else: high = mid
		var frame: Dictionary = frames[low]
		return {"time": time, "dynamic": true, "intruder": intruder, "position": frame.display.intruder.position,
			"facing": frame.display.intruder.facing, "characters": frame.characters, "cameras": frame.cameras,
			"present": frame.display.present, "cells": frame.display.cells, "open": frame.display.open, "destroyed": frame.display.destroyed}
	var position: Vector2i = path.cells[0]
	var facing: String = document.node(intruder).props.facing
	var present := {}
	var cells := {}
	for id in document.ids():
		present[id] = true
		var node := document.node(id)
		if node.type == &"terrain": cells[id] = node.props.cells.duplicate()
	for action: Dictionary in path.actions:
		if action.time > time: break
		position = action.to
		if action.name in ["up", "down", "left", "right"]: facing = action.name
		if action.name == "destroy":
			if cells.has(action.source): cells[action.source].erase(action.cell)
			else: present.erase(action.source)
	return {"time": time, "dynamic": false, "intruder": intruder, "position": position, "facing": facing,
		"characters": {}, "cameras": {}, "present": present, "cells": cells, "open": {}}
