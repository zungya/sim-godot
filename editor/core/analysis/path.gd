## Replay cell steps and compute probability metrics in exact kernel time units.
class_name AnalysisPath extends RefCounted

static func execute(graph: AnalysisGraph, start: int, steps: Array, state: Dictionary = {}) -> Dictionary:
	var current := start
	var time: int = state.get("time", 0)
	var facing: int = state.get("facing", graph.facing)
	var removed: Dictionary = state.get("removed", {}).duplicate()
	var actions: Array = []
	var events: Array = []
	var cells: Array = [graph.cell(start)]
	if state.is_empty(): _collect(graph.entered(-1, start), time, graph.cell(start), events)
	var destructions := 0
	for step: Array in steps:
		var next: int = step[0]
		var direction: int = step[1]
		var sequence: Array = graph.breach.get(next, [])
		var pending := sequence.filter(func(target: Dictionary) -> bool: return not removed.has([target.source, graph.cell(next)]))
		if graph.blocked.has(next) and not pending.is_empty():
			var breach_direction: int = AnalysisGraph.MOVES.find(graph.cell(next) - graph.cell(current))
			if facing != breach_direction:
				time += graph.moves[breach_direction]
				actions.append({"name": AnalysisGraph.NAMES[breach_direction], "time": time, "from": graph.cell(current), "to": graph.cell(current)})
				facing = breach_direction
			for target: Dictionary in pending:
				time += target.cost
				actions.append({"name": "destroy", "time": time, "from": graph.cell(current), "to": graph.cell(current), "source": target.source, "cell": graph.cell(next)})
				_collect(target.events, time, graph.cell(next), events)
				removed[[target.source, graph.cell(next)]] = true
				destructions += 1
		if direction == AnalysisGraph.JUMP:
			time += graph.jumps[current][1]
			actions.append({"name": "jump", "time": time, "from": graph.cell(current), "to": graph.cell(next)})
		else:
			time += graph.moves[direction]
			facing = direction
			actions.append({"name": AnalysisGraph.NAMES[direction], "time": time, "from": graph.cell(current), "to": graph.cell(next)})
		_collect(graph.entered(current, next, removed), time, graph.cell(next), events)
		current = next
		cells.append(graph.cell(next))
	return {"time": time, "facing": facing, "removed": removed, "cells": cells, "actions": actions,
		"events": events, "destructions": destructions, "steps": steps.size()}

static func _collect(source: Array, time: int, cell: Vector2i, events: Array) -> void:
	for event: Dictionary in source:
		events.append({"rule": event.rule, "source": event.source, "kind": event.kind, "time": time,
			"tick": time / 60.0, "cell": cell, "pd": event.pd})

static func measure(run: Dictionary, response: int) -> Dictionary:
	var events: Array = run.events.duplicate(true)
	var miss := 1.0
	var timely_miss := 1.0
	var risk := 0.0
	var cdp: Variant = null
	for index in events.size():
		var event: Dictionary = events[index]
		event["remaining_ticks"] = (run.time - event.time) / 60.0
		event["timely"] = response * 60 < run.time - event.time
		miss *= 1.0 - event.pd
		risk += -log(1.0 - minf(event.pd, 1.0 - 1e-9))
		if event.timely:
			timely_miss *= 1.0 - event.pd
			cdp = index
	return {"time": run.time, "ticks": run.time / 60.0, "pd": 1.0 - miss, "pi": 1.0 - timely_miss,
		"cdp": cdp, "risk": risk, "events": events, "actions": run.actions, "cells": run.cells,
		"steps": run.steps, "destructions": run.destructions}
