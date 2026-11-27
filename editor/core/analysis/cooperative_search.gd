## Cooperative equivalents for dynamic-task preparation; original static search remains unchanged.
class_name AnalysisCooperativeSearch extends RefCounted
const UNREACHED := AnalysisSearch.UNREACHED

static func reverse(graph: AnalysisGraph, goal: int, source: int, checkpoint: Callable) -> Dictionary:
	var states := graph.cell_of.size()
	var to_go := PackedInt64Array()
	to_go.resize(states)
	to_go.fill(UNREACHED)
	var next := PackedInt32Array()
	next.resize(states)
	next.fill(-1)
	var done := PackedByteArray()
	done.resize(states)
	done.fill(0)
	var heap := AnalysisSearch.Heap.new()
	for face in 4:
		var state := graph.base[goal * 4 + face]
		to_go[state] = 0
		heap.push(0.0, 0, state)
	var iterations := 0
	while not heap.is_empty():
		iterations += 1
		if iterations % 64 == 0 and not await checkpoint.call(): return {}
		var v := heap.pop()
		if done[v] != 0: continue
		done[v] = 1
		if v == source: break
		for index in range(graph.rfirst[v], graph.rfirst[v + 1]):
			var edge := graph.redge[index]
			var u := graph.from[edge]
			if done[u] != 0: continue
			var value := to_go[v] + graph.cost[edge]
			if value < to_go[u]:
				to_go[u] = value
				next[u] = edge
				heap.push(float(value), 0, u)
	return {"to_go": to_go, "next": next}

static func search(graph: AnalysisGraph, source: int, goal: int, risk_weight: float, time_weight: float, to_go: PackedInt64Array, opening: int, checkpoint: Callable) -> Dictionary:
	var states := graph.cell_of.size()
	var best := PackedFloat64Array()
	best.resize(states)
	best.fill(INF)
	var totals := PackedInt64Array()
	totals.resize(states)
	var times := PackedInt64Array()
	times.resize(states)
	times.fill(UNREACHED)
	var inbound := PackedInt32Array()
	inbound.resize(states)
	inbound.fill(-1)
	var done := PackedByteArray()
	done.resize(states)
	done.fill(0)
	var heap := AnalysisSearch.Heap.new()
	var guided := goal >= 0
	totals[source] = opening
	best[source] = risk_weight * opening / AnalysisGraph.RISK_SCALE
	times[source] = 0
	heap.push(best[source], 0, source)
	var reached := -1
	var iterations := 0
	while not heap.is_empty():
		iterations += 1
		if iterations % 64 == 0 and not await checkpoint.call(): return {}
		var u := heap.pop()
		if done[u] != 0: continue
		done[u] = 1
		if graph.cell_of[u] == goal and graph.stage_of[u] == 0:
			reached = u
			break
		for edge in range(graph.first[u], graph.first[u + 1]):
			var v := graph.to[edge]
			if done[v] != 0 or to_go[v] == UNREACHED: continue
			var risk := totals[u] + graph.risks[edge]
			var arrive := times[u] + graph.cost[edge]
			# Recompute from path totals; never accumulate weighted floating edge costs.
			var value := risk_weight * risk / AnalysisGraph.RISK_SCALE + time_weight * arrive / 60.0
			if value < best[v] or (value == best[v] and arrive < times[v]):
				best[v] = value
				totals[v] = risk
				times[v] = arrive
				inbound[v] = edge
				var estimate := risk_weight * risk / AnalysisGraph.RISK_SCALE + time_weight * (arrive + (to_go[v] if guided else 0)) / 60.0
				heap.push(estimate, arrive, v)
	return {"best": best, "risks": totals, "times": times, "inbound": inbound, "reached": reached}

## Lowest PI: cheapest prefix to the first state within the response time of the goal, then the fastest way in.
static func weakest(graph: AnalysisGraph, source: int, start: int, response: int, back: Dictionary, checkpoint: Callable) -> Array:
	var to_go: PackedInt64Array = back.to_go
	var next: PackedInt32Array = back.next
	if to_go[source] <= response: return AnalysisSearch.follow(graph, next, source)
	var forward: Dictionary = await search(graph, source, -1, 1.0, 0.0, to_go, AnalysisGraph.risk_units(graph.entered(-1, start)), checkpoint)
	if forward.is_empty(): return []
	var times: PackedInt64Array = forward.times
	var totals: PackedInt64Array = forward.risks
	var best_risk := UNREACHED
	var best_time := UNREACHED
	var chosen := -1
	for edge in graph.to.size():
		if edge % 128 == 0 and not await checkpoint.call(): return []
		var u := graph.from[edge]
		var c := graph.to[edge]
		if times[u] == UNREACHED or to_go[c] > response: continue
		var risk := totals[u]
		var arrive := times[u] + graph.cost[edge] + to_go[c]
		if risk < best_risk or (risk == best_risk and arrive < best_time):
			best_risk = risk
			best_time = arrive
			chosen = edge
	if chosen < 0: return []
	var steps := AnalysisSearch.steps(graph, forward.inbound, graph.from[chosen])
	if graph.via[chosen] <= AnalysisGraph.JUMP: steps.append([graph.cell_of[graph.to[chosen]], int(graph.via[chosen])])
	steps.append_array(AnalysisSearch.follow(graph, next, graph.to[chosen]))
	return AnalysisSearch.loopless(start, steps)

## Optimistic cell distances admit already-cleared breaches. Exact for no-breach forecasts.
static func optimistic(graph: AnalysisGraph, goal: int, checkpoint: Callable, allowed_cells: Dictionary = {}) -> Dictionary:
	var count := graph.size.x * graph.size.y
	var distances := PackedInt64Array()
	distances.resize(count)
	distances.fill(UNREACHED)
	var next: Array = []
	next.resize(count)
	var jumps := {}
	for cell: int in graph.jumps:
		var target: int = graph.jumps[cell][0]
		if not jumps.has(target): jumps[target] = []
		jumps[target].append(cell)
	var heap := AnalysisSearch.Heap.new()
	distances[goal] = 0
	heap.push(0, 0, goal)
	var done := PackedByteArray()
	done.resize(count)
	var iterations := 0
	while not heap.is_empty():
		iterations += 1
		if iterations % 64 == 0 and not await checkpoint.call(): return {}
		var target := heap.pop()
		if done[target]: continue
		done[target] = 1
		if graph.blocked.has(target) and not graph.breach.has(target): continue
		for direction in 4:
			if graph.moves[direction] == 0: continue
			var from := graph.front(target, direction ^ 1)
			if not allowed_cells.is_empty() and not allowed_cells.has(from): continue
			if from < 0 or (graph.blocked.has(from) and not graph.breach.has(from)): continue
			var value := distances[target] + graph.moves[direction]
			if value < distances[from]:
				distances[from] = value
				next[from] = [target, direction]
				heap.push(float(value), 0, from)
		for from: int in jumps.get(target, []):
			if not allowed_cells.is_empty() and not allowed_cells.has(from): continue
			var value: int = distances[target] + graph.jumps[from][1]
			if value < distances[from]:
				distances[from] = value
				next[from] = [target, AnalysisGraph.JUMP]
				heap.push(float(value), 0, from)
	return {"to_go": distances, "next": next}
