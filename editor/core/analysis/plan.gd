## Candidate actions carry expected native completion times and positions.
class_name AnalysisPlan extends RefCounted
const WAIT := 7

static func duration(graph: AnalysisGraph, source: int, target: int, code: int, wait: int) -> int:
	if code < 4: return graph.moves[code]
	if code == AnalysisGraph.JUMP: return graph.jumps[graph.cell_of[source]][1]
	if code == AnalysisGraph.TURN: return graph.moves[graph.face_of[target]]
	if code == WAIT: return wait
	var ahead := graph.front(graph.cell_of[source], graph.face_of[source])
	return graph.breach[ahead][graph.stage_of[source]].cost

static func action(graph: AnalysisGraph, source: int, target: int, code: int, time: int, wait: int) -> Dictionary:
	var from := graph.cell_of[source]
	var to := graph.cell_of[target]
	var name: String
	if code < 4: name = AnalysisGraph.NAMES[code]
	elif code == AnalysisGraph.JUMP: name = "jump"
	elif code == AnalysisGraph.TURN: name = AnalysisGraph.NAMES[graph.face_of[target]]
	elif code == WAIT: name = "wait"
	else: name = "destroy"
	var result := {"name": name, "time": time + duration(graph, source, target, code, wait), "from": graph.cell(from), "to": graph.cell(to)}
	if code == AnalysisGraph.TURN: result.turn = true
	if code == AnalysisGraph.BREAK:
		var ahead := graph.front(from, graph.face_of[source])
		result.source = graph.breach[ahead][graph.stage_of[source]].source
		result.cell = graph.cell(ahead)
	return result

static func from_steps(graph: AnalysisGraph, start: int, steps: Array, checkpoint: Callable, time := 0, facing := -1) -> Array:
	var current := start
	if facing < 0: facing = graph.facing
	var removed := {}
	var result: Array = []
	for step: Array in steps:
		if not await checkpoint.call(): return []
		var next: int = step[0]
		var sequence: Array = graph.breach.get(next, [])
		var pending := sequence.filter(func(target: Dictionary) -> bool: return not removed.has([target.source, graph.cell(next)]))
		if graph.blocked.has(next) and not pending.is_empty():
			var direction := AnalysisGraph.MOVES.find(graph.cell(next) - graph.cell(current))
			if facing != direction:
				time += graph.moves[direction]
				result.append({"name": AnalysisGraph.NAMES[direction], "time": time, "from": graph.cell(current), "to": graph.cell(current), "turn": true, "forecast_risk": 0})
				facing = direction
			for target: Dictionary in pending:
				time += target.cost
				result.append({"name": "destroy", "time": time, "from": graph.cell(current), "to": graph.cell(current), "source": target.source, "cell": graph.cell(next), "forecast_risk": AnalysisGraph.risk_units(target.events)})
				removed[[target.source, graph.cell(next)]] = true
		if step[1] == AnalysisGraph.JUMP: time += graph.jumps[current][1]
		else:
			time += graph.moves[step[1]]
			facing = step[1]
		result.append({"name": "jump" if step[1] == AnalysisGraph.JUMP else AnalysisGraph.NAMES[step[1]], "time": time,
			"from": graph.cell(current), "to": graph.cell(next), "forecast_risk": AnalysisGraph.risk_units(graph.entered(current, next, removed))})
		current = next
	return result

static func from_label(graph: AnalysisGraph, pool: AnalysisLabelPool, label: int, checkpoint: Callable, time: int, wait: int) -> Array:
	var trail := PackedInt32Array()
	while pool.parent(label) >= 0:
		trail.append(label)
		label = pool.parent(label)
	trail.reverse()
	var result: Array = []
	for id in trail:
		if not await checkpoint.call(): return []
		var entry := action(graph, pool.state(pool.parent(id)), pool.state(id), pool.code(id), time, wait)
		time = entry.time
		result.append(entry)
	return result
