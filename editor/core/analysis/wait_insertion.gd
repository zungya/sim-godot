## One deterministic fixed-route candidate per mode. Only waits are inserted; no failed moves.
class_name AnalysisWaitInsertion extends RefCounted

static func run(graph: AnalysisGraph, route: Array, costs: AnalysisDynamicCosts, settings: Dictionary, mode: String, task) -> Array:
	var wait := 0
	for action: Dictionary in graph.actor.actions:
		if action.name == "wait": wait = action.quota * 60 / graph.actor.quota
	var result: Array = []
	var time := 0
	var previous := 0
	var remaining: int = route[-1].time if not route.is_empty() else 0
	for entry: Dictionary in route:
		var duration: int = entry.time - previous
		previous = entry.time
		remaining -= duration
		var from := graph.index(entry.from)
		var to := graph.index(entry.to)
		var chosen := -1
		var best: Array = []
		var delay := 0
		while time + delay + duration + remaining <= settings.time_limit * 60:
			if not await task.checkpoint(): return []
			var a := time / costs.quantum
			var b := (time + delay) / costs.quantum
			var c := (time + delay + duration) / costs.quantum
			var waiting := costs.edge(a, b, from, from)
			if waiting < 0: break
			var moving := costs.edge(b, c, from, to)
			if moving >= 0:
				var risk: int = waiting + moving + entry.forecast_risk
				var value := AnalysisObjective.key(mode, risk, time + delay + duration, settings)
				if AnalysisObjective.before(value, best):
					best = value
					chosen = delay
				if waiting + moving == 0 or mode == "fastest" or (mode == "selected" and not settings.use_pd): break
			if wait == 0: break
			delay += wait
		if chosen < 0: chosen = 0 # The verifier reports the actual failed step; higher levels may repair it.
		for ignored in (chosen / wait if wait > 0 else 0):
			time += wait
			result.append({"name": "wait", "time": time, "from": entry.from, "to": entry.from})
		var copy := entry.duplicate()
		time += duration
		copy.time = time
		result.append(copy)
	return result
