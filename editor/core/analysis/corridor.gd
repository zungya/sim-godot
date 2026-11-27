## Deterministic static proposals and compact time-search domains from native preplay.
class_name AnalysisCorridor extends RefCounted
var exposure := PackedFloat64Array()
var routes: Array = []
var cells := {}
var radius := 0
var route_count := 0
var states := 0
var scale := 0
var attempts: Array = []
var _exposure_unit := 1.0

func build(graph: AnalysisGraph, settings: Dictionary, sources: AnalysisDynamicRules, timeline: AnalysisTimeline, back: Dictionary, wide: bool, task) -> void:
	exposure.resize(graph.size.x * graph.size.y)
	var operations := 0
	var samples := 0
	for frame: Dictionary in timeline.frames:
		if frame.time > settings.time_limit * 60: break
		samples += 1
		for source: Dictionary in sources.sources:
			for cell: Vector2i in source.type.coverage(frame, source.node):
				exposure[graph.index(cell)] += source.pd
				operations += 1
				if operations % 128 == 0 and not await task.checkpoint(): return
		if not await task.checkpoint(): return
	_exposure_unit = 1.0 / samples
	var start := graph.base[graph.index(settings.start) * 4 + graph.facing]
	var found: Dictionary = await AnalysisCooperativeSearch.search(graph, start, graph.index(settings.goal), 0.0, 1.0, back.to_go, 0, task.checkpoint)
	if task.cancelled: return
	var fastest := AnalysisSearch.loopless(graph.index(settings.start), AnalysisSearch.steps(graph, found.inbound, found.reached))
	routes.append(await AnalysisPlan.from_steps(graph, graph.index(settings.start), fastest, task.checkpoint))
	if task.cancelled: return
	var used := {}
	var count := 4 if wide else 3
	for trial in count - 1:
		for plan: Array in routes:
			for action: Dictionary in plan:
				used[graph.index(action.from)] = true
				used[graph.index(action.to)] = true
		var plan := await _proposal(graph, settings, back, used if trial > 0 else {}, task)
		if task.cancelled: return
		if plan not in routes: routes.append(plan)
	var choices := [[6, 4], [4, 4], [3, 3], [2, 3], [1, 2], [0, 1]] if wide else [[3, 3], [2, 3], [1, 3], [1, 2], [0, 2], [0, 1]]
	for choice: Array in choices:
		radius = choice[0]
		route_count = mini(choice[1], routes.size())
		cells = {}
		for route: Array in routes.slice(0, route_count):
			for action: Dictionary in route:
				for origin: Vector2i in [action.from, action.to]:
					for y in range(maxi(0, origin.y - radius), mini(graph.size.y, origin.y + radius + 1)):
						for x in range(maxi(0, origin.x - radius), mini(graph.size.x, origin.x + radius + 1)):
							if absi(x - origin.x) + absi(y - origin.y) > radius: continue
							var location := graph.index(Vector2i(x, y))
							if not graph.blocked.has(location) or graph.breach.has(location): cells[location] = true
				if not await task.checkpoint(): return
		cells[graph.index(settings.start)] = true
		cells[graph.index(settings.goal)] = true
		states = 0
		for state in graph.cell_of.size():
			if cells.has(graph.cell_of[state]): states += 1
			if state % 256 == 0 and not await task.checkpoint(): return
		scale = states * (settings.time_limit * graph.actor.quota + 1)
		attempts.append({"radius": radius, "routes": route_count, "cells": cells.size(), "states": states, "scale": scale})
		if scale <= 30000000: return
	cells = {}

func metadata() -> Dictionary:
	return {"radius": radius, "routes": route_count, "cells": cells.size(), "states": states, "scale": scale, "attempts": attempts}

func _proposal(graph: AnalysisGraph, settings: Dictionary, back: Dictionary, used: Dictionary, task) -> Array:
	var count := graph.cell_of.size()
	var best := PackedFloat64Array()
	best.resize(count)
	best.fill(INF)
	var inbound := PackedInt32Array()
	inbound.resize(count)
	inbound.fill(-1)
	var done := PackedByteArray()
	done.resize(count)
	var source := graph.base[graph.index(settings.start) * 4 + graph.facing]
	var goal := graph.index(settings.goal)
	var heap := AnalysisSearch.Heap.new()
	best[source] = 0.0
	heap.push(0.0, 0, source)
	var reached := -1
	var iterations := 0
	var separation := 1.0
	for value in exposure: separation = maxf(separation, value * _exposure_unit + 1.0)
	while not heap.is_empty():
		iterations += 1
		if iterations % 64 == 0 and not await task.checkpoint(): return []
		var state := heap.pop()
		if done[state] != 0: continue
		done[state] = 1
		if graph.cell_of[state] == goal and graph.stage_of[state] == 0:
			reached = state
			break
		for edge in range(graph.first[state], graph.first[state + 1]):
			var target := graph.to[edge]
			if done[target] != 0 or back.to_go[target] == AnalysisSearch.UNREACHED: continue
			var location := graph.cell_of[target]
			var enter := graph.cell_of[state] != location
			var penalty := exposure[location] * _exposure_unit + (separation if used.has(location) else 0.0) if enter else 0.0
			var cost := best[state] + graph.cost[edge] + 60.0 * (graph.risks[edge] / float(AnalysisGraph.RISK_SCALE) + penalty)
			if cost < best[target]:
				best[target] = cost
				inbound[target] = edge
				heap.push(cost + back.to_go[target], 0, target)
	var steps := AnalysisSearch.loopless(graph.index(settings.start), AnalysisSearch.steps(graph, inbound, reached))
	return await AnalysisPlan.from_steps(graph, graph.index(settings.start), steps, task.checkpoint)
