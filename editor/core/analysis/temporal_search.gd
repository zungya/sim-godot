## Bounded deterministic labels on (static action state, time), each with its own breach set.
class_name AnalysisTemporalSearch extends RefCounted
const WAIT := AnalysisPlan.WAIT
const INF_TIME := AnalysisSearch.UNREACHED
var graph: AnalysisGraph
var costs: AnalysisDynamicCosts
var settings: Dictionary
var width: int
var history := AnalysisBreachHistory.new()
var pool := AnalysisLabelPool.new()
var goals: Array = []
var weak: Array = []
var relaxed := 0
var _tables: Array[PackedInt32Array] = []
var _risks: Array[PackedInt64Array] = []
var _histories: Array[PackedInt32Array] = []
var _pending: Array[PackedByteArray] = []
var _active: Array[PackedInt32Array] = []
var _span: int
var _wait := 0
var _goal: int
var _bound: Dictionary
var _removed_of := {}
var _plain_risk := {}
var _penalties: Dictionary
var _start_time: int
var _seed: Dictionary
var _weak_limit := 3
var _indices := PackedInt32Array()

func run(value: AnalysisGraph, forecast: AnalysisDynamicCosts, options: Dictionary, retained: int, bound: Dictionary,
		seed: Dictionary, penalties: Dictionary, task, allowed_cells: Dictionary = {}, weak_limit := 3) -> void:
	_weak_limit = weak_limit
	graph = value
	costs = forecast
	settings = options
	width = retained
	_bound = bound
	_seed = seed
	_penalties = penalties
	_start_time = seed.time
	_goal = graph.index(settings.goal)
	for action: Dictionary in graph.actor.actions:
		if action.name == "wait": _wait = action.quota * 60 / graph.actor.quota
	var max_duration := _wait
	for cost in graph.cost: max_duration = maxi(max_duration, cost)
	_span = mini(costs.layers + 1, max_duration / costs.quantum + 1)
	var states := 0
	_indices.resize(graph.cell_of.size())
	_indices.fill(-1)
	for state in graph.cell_of.size():
		if allowed_cells.is_empty() or allowed_cells.has(graph.cell_of[state]):
			_indices[state] = states
			states += 1
		if state % 256 == 0 and not await task.checkpoint(): return
	for slot in _span:
		var table := PackedInt32Array()
		table.resize(states * width)
		table.fill(-1)
		_tables.append(table)
		var risk := PackedInt64Array()
		risk.resize(states * width)
		_risks.append(risk)
		var histories := PackedInt32Array()
		histories.resize(states * width)
		_histories.append(histories)
		var flags := PackedByteArray()
		flags.resize(states * width)
		_pending.append(flags)
		_active.append(PackedInt32Array())
		if not await task.checkpoint(): return
	for cell: int in graph.breach:
		var removed := {}
		for target: Dictionary in graph.breach[cell]: removed[[target.source, graph.cell(cell)]] = true
		_removed_of[cell] = removed
	var start := graph.index(seed.position)
	var source := graph.base[start * 4 + AnalysisGraph.NAMES.find(seed.facing)]
	var layer: int = seed.time / costs.quantum
	var slot := layer % _span
	var root := pool.add(source, -1, 255)
	_tables[slot][_indices[source] * width] = root
	_risks[slot][_indices[source] * width] = seed.risk
	_histories[slot][_indices[source] * width] = -1
	_active[slot].append(source)
	if not costs.occupied[layer].has(start) and _bound.to_go[start] != INF_TIME and _bound.to_go[start] <= settings.response_time * 60:
		var end: int = seed.time + _bound.to_go[start]
		var early: Array = seed.events.filter(func(event: Dictionary) -> bool: return event.time < end - settings.response_time * 60)
		_keep_weak(root, -1, -1, -1, 0, AnalysisGraph.risk_units(early), end)
	for at in range(layer, costs.layers + 1):
		slot = at % _span
		var table := _tables[slot]
		for state in _active[slot]:
			if not await task.checkpoint(): return
			var location := graph.cell_of[state]
			var stage := graph.stage_of[state]
			for k in width:
				var offset := _indices[state] * width + k
				var label := table[offset]
				if label < 0: break
				var risk := _risks[slot][offset]
				var h := _histories[slot][offset]
				var pending: bool = _pending[slot][offset] != 0
				if location == _goal and stage == 0:
					goals.append({"label": label, "time": at * costs.quantum, "risk": risk})
					continue
				if costs.occupied[at].has(location): continue
				for edge in range(graph.first[state], graph.first[state + 1]):
					var code := graph.via[edge]
					var target := graph.to[edge]
					if pending and code != AnalysisGraph.BREAK: continue
					if code == AnalysisGraph.TURN and history.contains(h, graph.front(location, graph.face_of[target])): continue
					if code == AnalysisGraph.BREAK and stage == 0 and history.contains(h, graph.front(location, graph.face_of[state])): continue
					var cleared := -1
					if code == AnalysisGraph.BREAK:
						var ahead := graph.front(location, graph.face_of[state])
						if graph.stage_of[target] == graph.breach[ahead].size(): cleared = ahead
					_relax(at, state, label, risk, h, target, graph.cost[edge], graph.risks[edge], code, code == AnalysisGraph.TURN, cleared)
				if stage == 0 and not pending and h >= 0:
					for direction in 4:
						var ahead := graph.front(location, direction)
						if ahead < 0 or graph.moves[direction] == 0 or not history.contains(h, ahead): continue
						_relax(at, state, label, risk, h, graph.base[ahead * 4 + direction], graph.moves[direction], _entry_risk(location, ahead), direction, false, -1)
					if graph.jumps.has(location) and history.contains(h, graph.jumps[location][0]):
						var ahead: int = graph.jumps[location][0]
						_relax(at, state, label, risk, h, graph.base[ahead * 4 + graph.face_of[state]], graph.jumps[location][1], _entry_risk(location, ahead), AnalysisGraph.JUMP, false, -1)
				if _wait > 0: _relax(at, state, label, risk, h, state, _wait, 0, WAIT, pending, -1)
		# Clearing costs active states × width; check the deadline like the other long loops.
		var active := _active[slot]
		for index in active.size():
			for k in width: table[_indices[active[index]] * width + k] = -1
			if index % 256 == 0 and not await task.checkpoint(): return
		_active[slot] = PackedInt32Array()
		task.update_progress(float(at - layer + 1) / (costs.layers - layer + 1))

func _relax(at: int, state: int, label: int, risk: int, h: int, target: int, duration: int, static_risk: int, code: int, pending: bool, cleared: int) -> void:
	if _indices[target] < 0: return
	var arrive := at + duration / costs.quantum
	if arrive > costs.layers: return
	var from := graph.cell_of[state]
	var to := graph.cell_of[target]
	if _bound.to_go[to] == INF_TIME or arrive * costs.quantum + _bound.to_go[to] > settings.time_limit * 60: return
	var dynamic := costs.edge(at, arrive, from, to)
	if dynamic < 0: return
	relaxed += 1
	var value: int = risk + static_risk + dynamic + (_penalties.get(to, 0) if from != to else 0)
	# PI boundary: no suffix event can be timely after reaching the response-time zone.
	var finish: int = arrive * costs.quantum + _bound.to_go[to]
	if _bound.to_go[to] <= settings.response_time * 60 and finish - at * costs.quantum > settings.response_time * 60:
		var cut: int = (finish - settings.response_time * 60) / costs.quantum
		var timely: int = risk + costs.before_cut(at, cut, from)
		_keep_weak(label, state, target, h, code, timely, finish)
	var slot := arrive % _span
	var table := _tables[slot]
	var offset := _indices[target] * width
	if width == 1:
		var old := table[offset]
		if old >= 0 and _risks[slot][offset] <= value: return
		if cleared >= 0: h = history.push(h, cleared)
		_store(slot, offset, target, old, label, code, h, value, pending)
		return
	if cleared >= 0: h = history.push(h, cleared)
	var free := -1
	var same := -1
	var worst := -1
	for k in width:
		var index := offset + k
		if table[index] < 0:
			free = index
			break
		if history.same(_histories[slot][index], h) and bool(_pending[slot][index]) == pending:
			same = index
			break
		if worst < 0 or _risks[slot][index] > _risks[slot][worst]: worst = index
	var chosen := same if same >= 0 else (free if free >= 0 else worst)
	if table[chosen] >= 0 and _risks[slot][chosen] <= value: return
	_store(slot, chosen, target, table[chosen], label, code, h, value, pending)

func _store(slot: int, index: int, state: int, old: int, parent: int, code: int, h: int, value: int, pending: bool) -> void:
	if old < 0:
		if index % width == 0: _active[slot].append(state)
		_tables[slot][index] = pool.add(state, parent, code)
	else: pool.replace(old, state, parent, code)
	_risks[slot][index] = value
	_histories[slot][index] = h
	_pending[slot][index] = 1 if pending else 0

func _entry_risk(from: int, to: int) -> int:
	var key := from * costs.count + to
	if not _plain_risk.has(key): _plain_risk[key] = AnalysisGraph.risk_units(graph.entered(from, to, _removed_of[to]))
	return _plain_risk[key]

func _keep_weak(label: int, state: int, target: int, h: int, code: int, risk: int, finish: int) -> void:
	var row := {"label": label, "state": state, "target": target, "history": h, "code": code, "risk": risk, "time": finish}
	var index := 0
	while index < weak.size() and not AnalysisObjective.before([risk, finish], [weak[index].risk, weak[index].time]): index += 1
	if index < _weak_limit:
		weak.insert(index, row)
		if weak.size() > _weak_limit: weak.resize(_weak_limit)

func plans(mode: String, count: int, task) -> Array:
	var ranked: Array = []
	for index in goals.size():
		if index % 128 == 0 and not await task.checkpoint(): return []
		var candidate: Dictionary = goals[index]
		var key := AnalysisObjective.key(mode, candidate.risk, candidate.time, settings)
		var at := 0
		while at < ranked.size() and not AnalysisObjective.before(key, AnalysisObjective.key(mode, ranked[at].risk, ranked[at].time, settings)): at += 1
		if at < count:
			ranked.insert(at, candidate)
			if ranked.size() > count: ranked.resize(count)
	var result: Array = []
	if mode == "weakest":
		for candidate: Dictionary in weak.slice(0, count):
			var plan := await AnalysisPlan.from_label(graph, pool, candidate.label, task.checkpoint, _start_time, _wait)
			if task.cancelled: return []
			var h: int = candidate.history
			var source := pool.state(candidate.label)
			var time: int = plan[-1].time if not plan.is_empty() else _start_time
			if candidate.target >= 0:
				var action := AnalysisPlan.action(graph, candidate.state, candidate.target, candidate.code, time, _wait)
				plan.append(action)
				time = action.time
				source = candidate.target
			var cell := graph.cell_of[source]
			var suffix: Array = []
			while cell != _goal and _bound.next[cell] != null:
				var next: Array = _bound.next[cell]
				suffix.append(next)
				cell = next[0]
			# The suffix is optimistic. Expand breaches once, including those in this prefix.
			var removed := {}
			while h >= 0:
				removed.merge(_removed_of[history.cells[h]])
				h = history.parents[h]
			var tail_graph := AnalysisGraph.new()
			await tail_graph.build(task.document, settings.intruder, task.rules, task.solver.registry, task.seed_removed.merged(removed, true), true, task.checkpoint)
			if task.cancelled: return []
			var tail := await AnalysisPlan.from_steps(tail_graph, graph.cell_of[source], suffix, task.checkpoint, time, graph.face_of[source])
			plan.append_array(tail)
			result.append(plan)
		if not result.is_empty(): return result
	# Goal labels also give a safe fallback for heuristic weakest candidates.
	for candidate: Dictionary in ranked:
		if result.size() >= count: break
		var plan := await AnalysisPlan.from_label(graph, pool, candidate.label, task.checkpoint, _start_time, _wait)
		if task.cancelled: return []
		if plan not in result: result.append(plan)
	return result
