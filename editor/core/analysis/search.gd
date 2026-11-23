## Reverse shortest times and deterministic A* over static action states.
class_name AnalysisSearch extends RefCounted

const UNREACHED := 1 << 60

class Heap extends RefCounted:
	var keys := PackedFloat64Array()
	var ties := PackedInt64Array()
	var items := PackedInt32Array()

	func is_empty() -> bool:
		return items.is_empty()

	func _before(a: int, b: int) -> bool:
		return keys[a] < keys[b] or (keys[a] == keys[b] and ties[a] < ties[b])

	func _swap(a: int, b: int) -> void:
		var key := keys[a]
		keys[a] = keys[b]
		keys[b] = key
		var tie := ties[a]
		ties[a] = ties[b]
		ties[b] = tie
		var item := items[a]
		items[a] = items[b]
		items[b] = item

	func push(key: float, tie: int, item: int) -> void:
		keys.append(key)
		ties.append(tie)
		items.append(item)
		var index := items.size() - 1
		while index > 0:
			var parent := (index - 1) / 2
			if not _before(index, parent): break
			_swap(index, parent)
			index = parent

	func pop() -> int:
		var top := items[0]
		var last := items.size() - 1
		_swap(0, last)
		keys.resize(last)
		ties.resize(last)
		items.resize(last)
		var index := 0
		while true:
			var left := 2 * index + 1
			if left >= last: break
			var child := left
			if left + 1 < last and _before(left + 1, left): child = left + 1
			if not _before(child, index): break
			_swap(child, index)
			index = child
		return top

static func reverse(graph: AnalysisGraph, goal: int, source := -1) -> Dictionary:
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
	var heap := Heap.new()
	for face in 4:
		var state := graph.base[goal * 4 + face]
		to_go[state] = 0
		heap.push(0.0, 0, state)
	while not heap.is_empty():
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

static func search(graph: AnalysisGraph, source: int, goal: int, risk_weight: float, time_weight: float, to_go: PackedInt64Array, opening: int) -> Dictionary:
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
	var heap := Heap.new()
	var guided := goal >= 0
	totals[source] = opening
	best[source] = risk_weight * opening / AnalysisGraph.RISK_SCALE
	times[source] = 0
	heap.push(best[source], 0, source)
	var reached := -1
	while not heap.is_empty():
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

static func steps(graph: AnalysisGraph, inbound: PackedInt32Array, state: int) -> Array:
	var steps: Array = []
	while inbound[state] >= 0:
		var edge := inbound[state]
		if graph.via[edge] <= AnalysisGraph.JUMP: steps.append([graph.cell_of[graph.to[edge]], int(graph.via[edge])])
		state = graph.from[edge]
	steps.reverse()
	return steps

static func follow(graph: AnalysisGraph, next: PackedInt32Array, state: int) -> Array:
	var steps: Array = []
	while next[state] >= 0:
		var edge := next[state]
		if graph.via[edge] <= AnalysisGraph.JUMP: steps.append([graph.cell_of[graph.to[edge]], int(graph.via[edge])])
		state = graph.to[edge]
	return steps

static func loopless(start: int, steps: Array) -> Array:
	var result: Array = []
	var kept := {start: 0}
	for step: Array in steps:
		var cell: int = step[0]
		if kept.has(cell):
			var size: int = kept[cell]
			while result.size() > size: kept.erase(result.pop_back()[0])
		else:
			result.append(step)
			kept[cell] = result.size()
	return result

## Lowest PI: cheapest prefix to the first state within the response time of the goal, then the fastest way in.
static func weakest(graph: AnalysisGraph, source: int, start: int, response: int, back: Dictionary) -> Array:
	var to_go: PackedInt64Array = back.to_go
	var next: PackedInt32Array = back.next
	if to_go[source] <= response: return follow(graph, next, source)
	var forward := search(graph, source, -1, 1.0, 0.0, to_go, AnalysisGraph.risk_units(graph.entered(-1, start)))
	var times: PackedInt64Array = forward.times
	var totals: PackedInt64Array = forward.risks
	var best_risk := UNREACHED
	var best_time := UNREACHED
	var chosen := -1
	for edge in graph.to.size():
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
	var steps := steps(graph, forward.inbound, graph.from[chosen])
	if graph.via[chosen] <= AnalysisGraph.JUMP: steps.append([graph.cell_of[graph.to[chosen]], int(graph.via[chosen])])
	steps.append_array(follow(graph, next, graph.to[chosen]))
	return loopless(start, steps)
