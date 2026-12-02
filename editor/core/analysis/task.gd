## Single-driver analysis: cooperative step() or a dedicated worker; UI reads only snapshot().
class_name AnalysisTask extends RefCounted
signal resumed
const HIGH_WIDTH := 8
const HIGH_TOP := 5
const HIGH_ROUNDS := 5
const HIGH_PROPOSALS := 5
const MODES := ["selected", "fastest", "stealthiest", "weakest"]
var document: SceneDocument
var rules: Variant
var solver
var settings := {}
var result := {}
var done := false
var cancelled := false
var phase := "pending"
var progress := 0.0
var timings := {"preplay": 0, "search": 0, "review": 0, "prepare": 0}
var max_step_usec := 0
var max_non_kernel_step_usec := 0
var max_analysis_step_usec := 0
var max_analysis_step_phase := ""
var max_step_phase := ""
var max_kernel_usec := 0
var max_init_usec := 0
var repair_round := 0
var review_count := 0
var search_count := 0
var seed_removed := {}
var _mutex := Mutex.new()
var _cancel_requested := false
var _next_control_poll := 0
var _unread_phases: Array = []
var _published := {"phase": "pending", "progress": 0.0, "repair_round": 0, "time_limit": null, "done": false, "cancelled": false, "result": {}}
var _options: Dictionary
var _cache: AnalysisTimelineCache
var _custom_only: bool
var _started := false
var _deadline := 0
var _clock := 0
var _category := "prepare"
var _kernel_in_slice := 0
var _init_in_slice := 0
var _range := Vector2.ZERO
var _sources: AnalysisDynamicRules
var _graph: AnalysisGraph
var _timeline: AnalysisTimeline
var _scene: Dictionary
var _costs: AnalysisDynamicCosts
var _best := {}
var _latest := {}
var _verified := {}
var _failures: Array = []
var _repair_log: Array = []
var _corrections := {"selected": 0, "fastest": 0, "stealthiest": 0, "weakest": 0}
var _warnings: Array[String] = []
var _warning_texts: Array = []
var _reused := false
var _scale := 0
var _retained := 1
var _max_limit := 0
var _corridor: AnalysisCorridor
var _domain := {}
var _wait_fallback := false

func _init(owner, doc: SceneDocument, options: Dictionary, values: Variant, cache: AnalysisTimelineCache, custom_only: bool) -> void:
	solver = owner
	document = doc
	_options = options.duplicate(true)
	rules = values.duplicate(true) if values is Array else values
	_cache = cache
	_custom_only = custom_only

func run() -> Dictionary:
	while not done: step()
	return result

func step(budget_usec := 12000) -> void:
	assert(budget_usec > 0)
	if done: return
	_mutex.lock()
	cancelled = cancelled or _cancel_requested
	_mutex.unlock()
	if cancelled and not _started:
		done = true
		phase = "cancelled"
		_publish()
		return
	var start := Time.get_ticks_usec()
	var start_phase := phase
	_deadline = start + maxi(1, budget_usec * 2 / 3)
	_clock = start
	_kernel_in_slice = 0
	_init_in_slice = 0
	if not _started:
		_started = true
		_work()
	else: resumed.emit()
	var elapsed := Time.get_ticks_usec() - start
	if elapsed > max_step_usec:
		max_step_usec = elapsed
		max_step_phase = start_phase + " -> " + phase
	max_non_kernel_step_usec = maxi(max_non_kernel_step_usec, elapsed - _kernel_in_slice)
	var ordinary := elapsed - _kernel_in_slice - _init_in_slice
	if ordinary > max_analysis_step_usec:
		max_analysis_step_usec = ordinary
		max_analysis_step_phase = start_phase + " -> " + phase
	if cancelled:
		result = {}
		done = true
		phase = "cancelled"
	_publish()

func cancel() -> void:
	if done: return
	cancelled = true
	if _started: step()
	else:
		done = true
		phase = "cancelled"
	_publish()

## Thread-safe, does not resume the coroutine or touch driver-owned state.
func request_cancel() -> void:
	_mutex.lock()
	_cancel_requested = true
	_mutex.unlock()

func snapshot() -> Dictionary:
	_mutex.lock()
	var value := _published.duplicate()
	value["phases"] = _unread_phases.duplicate()
	_unread_phases.clear()
	_mutex.unlock()
	return value

func _publish() -> void:
	_mutex.lock()
	cancelled = cancelled or _cancel_requested
	if phase != _published.phase: _unread_phases.append({"phase": phase, "round": repair_round})
	_published = {"phase": phase, "progress": progress, "repair_round": repair_round,
		"time_limit": settings.time_limit if not settings.is_empty() else null,
		"done": done, "cancelled": cancelled, "result": result if done else {}}
	_mutex.unlock()

func checkpoint(force := false) -> bool:
	_account()
	if cancelled: return false
	var now := Time.get_ticks_usec()
	if force or now >= _next_control_poll or now >= _deadline:
		_next_control_poll = now + 1000
		_publish()
		if cancelled: return false
	if force or now >= _deadline:
		_clock = 0
		await resumed
		_clock = Time.get_ticks_usec()
	return not cancelled

func update_progress(fraction: float) -> void:
	var value := maxf(progress, lerpf(_range.x, _range.y, fraction))
	if value == progress: return
	progress = value
	_publish()

func record_kernel_step(usec: int) -> void:
	max_kernel_usec = maxi(max_kernel_usec, usec)
	_kernel_in_slice += usec

func record_kernel_init(usec: int) -> void:
	max_init_usec = maxi(max_init_usec, usec)
	_init_in_slice += usec

func _phase(name: String, category: String, first: float, last: float) -> void:
	_account()
	phase = name
	_category = category
	_range = Vector2(first, last)
	progress = maxf(progress, first)
	_publish()

func _account() -> void:
	if _clock != 0:
		var now := Time.get_ticks_usec()
		timings[_category] += now - _clock
		_clock = now

func _finish(value: Dictionary) -> void:
	_account()
	result = value
	done = true
	phase = "complete"
	progress = 1.0
	_publish()

func _work() -> void:
	var request := AnalysisRequest.parse(document, _options, rules, solver.registry)
	if not request.ok:
		_finish(request)
		return
	settings = request.value
	_sources = AnalysisDynamicRules.new(document, settings.intruder, rules, solver.registry)
	if _sources.sources.is_empty():
		await _static()
		return
	var back := await _prepare()
	if cancelled or done: return
	await _preplay()
	if cancelled or done: return
	await _search_domain(back)
	if cancelled: return
	await _build_costs()
	if cancelled: return
	if _custom_only:
		await _custom_result()
		return
	await _candidates(back)
	if cancelled: return
	await _append_custom()
	if cancelled: return
	_complete_routes()

func _prepare() -> Dictionary:
	_phase("prepare", "prepare", 0.0, 0.08)
	_graph = AnalysisGraph.new()
	await _graph.build(document, settings.intruder, rules, solver.registry, {}, true, checkpoint)
	if cancelled: return {}
	var standing: Array = solver.standing(_graph, settings)
	if not standing.is_empty():
		_finish({"ok": false, "diagnostics": standing})
		return {}
	var back: Dictionary = await AnalysisCooperativeSearch.reverse(_graph, _graph.index(settings.goal), -1, checkpoint)
	if cancelled: return {}
	var source := _graph.base[_graph.index(settings.start) * 4 + _graph.facing]
	if back.to_go[source] == AnalysisSearch.UNREACHED:
		_finish({"ok": false, "diagnostics": [AnalysisRules.issue("goal", "Static topology produced no candidate route. Check passability")]})
		return {}
	if settings.time_limit == null: settings.time_limit = ceili(2.0 * back.to_go[source] / 60.0)
	_scale = _graph.cell_of.size() * (settings.time_limit * _graph.actor.quota + 1)
	_max_limit = mini(100000, maxi(0, (30000000 / _graph.cell_of.size() - 1) / _graph.actor.quota))
	_retained = maxi(1, mini(HIGH_WIDTH, 80000000 / _scale))
	if _retained < HIGH_WIDTH and settings.strength == "high" and _scale <= 30000000: _warning("High retention reduced to %d by the 80 million state limit.", [_retained])
	_phase("prepare:review_copy", "prepare", 0.0, 0.08)
	if not await checkpoint(true): return {}
	var copy := AnalysisSceneCopy.review(document, settings.intruder, settings.start)
	if not copy.ok:
		_finish(copy)
		return {}
	_scene = SceneExport.encode(copy.document)
	return back

func _preplay() -> void:
	_phase("preplay", "preplay", 0.08, 0.25)
	_timeline = _cache.lookup(document, settings.intruder, settings.time_limit)
	_reused = _timeline != null
	if _timeline == null:
		_phase("prepare:preplay_copy", "preplay", 0.08, 0.25)
		if not await checkpoint(true): return
		var copy := AnalysisSceneCopy.preplay(document, settings.intruder)
		if not copy.ok:
			_finish(copy)
			return
		var projection := SceneExport.encode(copy.document)
		if not await checkpoint(true): return
		_phase("preplay", "preplay", 0.08, 0.25)
		var mark := Time.get_ticks_usec()
		var kernel := Simulation.new(projection, PackedStringArray())
		record_kernel_init(Time.get_ticks_usec() - mark)
		_timeline = AnalysisTimeline.new()
		_timeline.horizon = settings.time_limit
		while true:
			await _timeline.capture(kernel, "", checkpoint)
			if cancelled: return
			update_progress(float(kernel.time) / (settings.time_limit * 60))
			if kernel.time >= settings.time_limit * 60: break
			if not await checkpoint(): return
			mark = Time.get_ticks_usec()
			kernel.advance_to(mini(kernel.next_time(), settings.time_limit * 60))
			record_kernel_step(Time.get_ticks_usec() - mark)
			if not await checkpoint(): return
		_cache.store(document, settings.intruder, _timeline)

func _search_domain(back: Dictionary) -> void:
	_phase("forecast", "search", 0.25, 0.32)
	if not _custom_only and (settings.strength == "low" or (settings.strength in ["medium", "high"] and _scale > 30000000)):
		_phase(settings.strength + ":corridor", "search", 0.25, 0.32)
		_corridor = AnalysisCorridor.new()
		await _corridor.build(_graph, settings, _sources, _timeline, back, settings.strength != "low", self)
		if cancelled: return
		_domain = _corridor.cells
		_wait_fallback = _domain.is_empty()
		if settings.strength == "high" and not _wait_fallback:
			_retained = maxi(1, mini(HIGH_WIDTH, 80000000 / _corridor.scale))
			if _retained < HIGH_WIDTH: _warning("High corridor retention reduced to %d by the 80 million state limit.", [_retained])
		if _wait_fallback:
			_warning("Even radius 0 with one route exceeds 30 million temporal states; falling back to Low wait insertion. Shorten the time limit.")
		elif settings.strength != "low" or _corridor.attempts.size() > 1:
			_warning("%s corridor%s: radius %d, %d routes, %d cells, %d temporal states; candidates require kernel review.", [TextMessage.make({"low": "Low", "medium": "Medium wide", "high": "High wide"}[settings.strength]), TextMessage.make(" narrowed" if _corridor.attempts.size() > 1 else ""), _corridor.radius, _corridor.route_count, _domain.size(), _corridor.scale])

func _build_costs() -> void:
	_costs = AnalysisDynamicCosts.new()
	await _costs.build(document, settings, _sources, _timeline, self, _scale > 30000000 and _domain.is_empty(), _domain)
	if cancelled: return

func _custom_result() -> void:
	var custom := await _custom_plan()
	if cancelled: return
	if not custom.ok:
		_finish(custom)
		return
	var checked: AnalysisKernelReview = await _review("custom", custom.plan, _timeline, 0.32, 0.99)
	if cancelled: return
	var value := _metadata()
	value.ok = checked.result.ok
	if checked.result.ok:
		value.path = checked.result.path
		value.verification = {"consistent": checked.result.consistent, "deviation": checked.deviation, "corrections": 0}
	else: value.diagnostics = [AnalysisRules.issue("actions[%d]" % (checked.result.failure.step - 1), checked.result.failure.text)]
	_finish(value)

func _candidates(back: Dictionary) -> void:
	if _corridor != null and not _wait_fallback:
		await _level("low" if settings.strength == "low" else "medium", 1, 1, 0 if settings.strength == "low" else 2, 0.32, 0.73 if settings.strength == "high" else 0.99)
		if cancelled: return
		if settings.strength == "high":
			await _level("high", _retained, HIGH_TOP, HIGH_ROUNDS, 0.73, 0.99)
			if cancelled: return
	else:
		_phase("low:static", "search", 0.32, 0.37)
		var routes: Dictionary = await _static_routes(back)
		if cancelled: return
		var low_end := 0.99 if settings.strength == "low" or _scale > 30000000 else 0.48
		for index in MODES.size():
			var mode: String = MODES[index]
			_phase("low:waits:" + mode, "search", 0.37, low_end)
			var plan := await AnalysisWaitInsertion.run(_graph, routes[mode], _costs, settings, mode, self)
			if cancelled: return
			await _review(mode, plan, _timeline, 0.37, low_end)
			if cancelled: return
		if settings.strength != "low" and _scale <= 30000000:
			await _level("medium", 1, 1, 2, 0.48, 0.73 if settings.strength == "high" else 0.99)
			if cancelled: return
			if settings.strength == "high":
				await _level("high", _retained, HIGH_TOP, HIGH_ROUNDS, 0.73, 0.99)
				if cancelled: return

func _append_custom() -> void:
	if not settings.waypoints.is_empty():
		var custom := await _custom_plan()
		if cancelled: return
		if custom.ok: await _review("custom", custom.plan, _timeline, 0.99, 0.995)
		else: _failures.append({"mode": "custom", "step": custom.step, "time": custom.time, "tick": custom.time / 60.0, "code": "segment", "reason": custom.diagnostics[0].message, "text": custom.diagnostics[0].text})

func _complete_routes() -> void:
	var value := _metadata()
	value.paths = []
	for mode: String in MODES + ["custom"]:
		if not _best.has(mode): continue
		var chosen: Dictionary = _best[mode]
		var run: AnalysisKernelReview = chosen.run
		var path: Dictionary = run.result.path.duplicate()
		var verification: Dictionary = chosen.verification.duplicate(true)
		path.verification = {mode: verification}
		var merged := false
		for previous: Dictionary in value.paths:
			if previous.actions == path.actions:
				previous.labels.append(mode)
				previous.verification[mode] = verification
				merged = true
				break
		if not merged:
			path.labels = [mode]
			value.paths.append(path)
	value.ok = not value.paths.is_empty()
	if not value.ok: value.diagnostics = [AnalysisRules.issue("time_limit", "No kernel-reviewed route found within the limit. Increase the time limit or search strength.")]
	_finish(value)

func _metadata() -> Dictionary:
	var value := {"ok": true, "diagnostics": [], "dynamic": true, "strength": settings.strength, "time_limit": settings.time_limit,
		"preplay_reused": _reused, "scale": _scale, "retained": _retained if settings.strength == "high" else 1, "max_time_limit": _max_limit,
		"search_skipped": _wait_fallback if _corridor != null else _scale > 30000000, "warnings": _warnings, "warning_texts": _warning_texts, "failures": _failures,
		"corrections": _corrections, "repair_log": _repair_log, "ignored_rules": _graph.ignored_rules + _sources.ignored}
	if _corridor != null:
		value["corridor"] = _corridor.metadata()
		value.corridor["level"] = settings.strength
		value.corridor["wait_fallback"] = _wait_fallback
	return value

func _static_routes(back: Dictionary) -> Dictionary:
	var source := _graph.base[_graph.index(settings.start) * 4 + _graph.facing]
	var result := {}
	var weights := AnalysisObjective.coefficients(settings.risk_cost)
	for mode: String in ["fastest", "stealthiest", "selected"]:
		var risk: float = weights[0] if mode == "selected" else (1.0 if mode == "stealthiest" else 0.0)
		var time: float = weights[1] if mode == "selected" else (1.0 if mode == "fastest" else 0.0)
		var found: Dictionary = await AnalysisCooperativeSearch.search(_graph, source, _graph.index(settings.goal), risk, time, back.to_go, AnalysisGraph.risk_units(_graph.entered(-1, _graph.index(settings.start))), checkpoint)
		if cancelled: return {}
		var steps := AnalysisSearch.loopless(_graph.index(settings.start), AnalysisSearch.steps(_graph, found.inbound, found.reached))
		result[mode] = await AnalysisPlan.from_steps(_graph, _graph.index(settings.start), steps, checkpoint)
		if cancelled: return {}
	var weak: Array = await AnalysisCooperativeSearch.weakest(_graph, source, _graph.index(settings.start), settings.response_time * 60, back, checkpoint)
	if cancelled: return {}
	result.weakest = await AnalysisPlan.from_steps(_graph, _graph.index(settings.start), weak, checkpoint)
	return result

func _level(level: String, width: int, top: int, rounds: int, first: float, last: float) -> void:
	var seed := {"position": settings.start, "facing": _graph.actor.facing, "time": 0,
		"risk": AnalysisGraph.risk_units(_graph.entered(-1, _graph.index(settings.start))) + _costs.opening(_graph.index(settings.start)), "events": []}
	var plans: Dictionary = await _search_plans(_graph, _costs, seed, {}, width, top, first, last, level)
	if cancelled: return
	for mode: String in MODES:
		repair_round = 0
		var run: AnalysisKernelReview
		for plan: Array in plans[mode]:
			var checked: AnalysisKernelReview = await _review(mode, plan, _timeline, first, last)
			if cancelled: return
			if run == null or (checked.result.ok and (not run.result.ok or AnalysisObjective.before(AnalysisObjective.measured(mode, checked.result.path, settings), AnalysisObjective.measured(mode, run.result.path, settings)))): run = checked
		if run == null: run = _latest.get(mode)
		await _repair_level(mode, run, level, rounds, first, last)
		if cancelled: return
	repair_round = 0
	seed_removed = {}

func _repair_level(mode: String, run: AnalysisKernelReview, level: String, rounds: int, first: float, last: float) -> void:
	while run != null and (not run.result.ok or not run.result.consistent) and _corrections[mode] < rounds:
		_corrections[mode] += 1
		repair_round = _corrections[mode]
		var restart := run.restart()
		var prefix: Array = run.events.actions.slice(0, restart.index)
		var early := run.events.events.filter(func(event: Dictionary) -> bool: return event.time <= restart.time)
		var seed_fix := {"position": restart.position, "facing": restart.facing, "time": restart.time,
			"risk": AnalysisGraph.risk_units(early), "events": early}
		seed_removed = restart.removed
		var repair_graph := AnalysisGraph.new()
		_phase("repair:%s:%d" % [mode, _corrections[mode]], "search", first, last)
		await repair_graph.build(document, settings.intruder, rules, solver.registry, seed_removed, true, checkpoint)
		if cancelled: return
		var observed := _timeline.corrected(run.trace)
		if level == "high":
			run = await _high_repairs(mode, run, repair_graph, observed, seed_fix, prefix, first, last)
			if cancelled: return
			continue
		var methods := ["observed"]
		var next_run: AnalysisKernelReview
		for method: String in methods:
			var forecast := _costs
			var penalties := {}
			if method == "observed":
				forecast = AnalysisDynamicCosts.new()
				await forecast.build(document, settings, _sources, observed, self, false, _domain)
				if cancelled: return
			else: penalties[repair_graph.index(restart.position)] = 4 * AnalysisGraph.RISK_SCALE
			var record := {"mode": mode, "round": _corrections[mode], "method": method, "restart_step": restart.index + 1, "time": restart.time, "retained": 1, "outcome": "no_candidate"}
			_repair_log.append(record)
			var suffixes: Dictionary = await _search_plans(repair_graph, forecast, seed_fix, penalties, 1, 1, first, last, "repair:" + method, mode)
			if cancelled: return
			if suffixes[mode].is_empty(): continue
			var checked: AnalysisKernelReview = await _review(mode, prefix + suffixes[mode][0], observed if method == "observed" else _timeline, first, last, _corrections[mode])
			if cancelled: return
			record.outcome = "verified" if checked.result.ok else "failed"
			record.consistent = checked.result.consistent
			if next_run == null or (checked.result.ok and (not next_run.result.ok or AnalysisObjective.before(AnalysisObjective.measured(mode, checked.result.path, settings), AnalysisObjective.measured(mode, next_run.result.path, settings)))): next_run = checked
		if next_run == null: break
		run = next_run

func _high_repairs(mode: String, previous: AnalysisKernelReview, graph: AnalysisGraph, observed: AnalysisTimeline, seed: Dictionary, prefix: Array, first: float, last: float) -> AnalysisKernelReview:
	var incident := await AnalysisRepairProposals.incident(graph, previous, _timeline, _sources, checkpoint)
	if cancelled: return null
	var corrected := AnalysisDynamicCosts.new()
	await corrected.build(document, settings, _sources, observed, self, false, _domain)
	if cancelled: return null
	var used := {}
	var distinct := {}
	var next_run: AnalysisKernelReview
	# Bounded proposals; each search retains one history. Deduplicate before native review.
	for index in HIGH_PROPOSALS:
		var method := "observed" if index % 2 == 0 else "penalized_original"
		var penalties := await AnalysisRepairProposals.penalties(graph, incident.cells, used, index, checkpoint)
		if cancelled: return null
		var record := {"mode": mode, "round": _corrections[mode], "method": method, "restart_step": prefix.size() + 1,
			"time": seed.time, "retained": 1, "proposal": index + 1, "outcome": "no_candidate",
			"sources": incident.sources, "coverage_cells": incident.cells.size(), "penalty_cells": penalties.size()}
		_repair_log.append(record)
		var forecast := corrected if method == "observed" else _costs
		var suffixes: Dictionary = await _search_plans(graph, forecast, seed, penalties, 1, 1, first, last, "repair:" + method, mode)
		if cancelled: return null
		if suffixes[mode].is_empty(): continue
		var suffix: Array = suffixes[mode][0]
		var key := AnalysisRepairProposals.key(suffix)
		for action: Dictionary in suffix:
			used[graph.index(action.to)] = true
		if distinct.has(key):
			record.outcome = "duplicate"
			continue
		distinct[key] = true
		var checked: AnalysisKernelReview = await _review(mode, prefix + suffix, observed if method == "observed" else _timeline, first, last, _corrections[mode])
		if cancelled: return null
		record.outcome = "verified" if checked.result.ok else "failed"
		record.consistent = checked.result.consistent
		if next_run == null or (checked.result.ok and (not next_run.result.ok or AnalysisObjective.before(AnalysisObjective.measured(mode, checked.result.path, settings), AnalysisObjective.measured(mode, next_run.result.path, settings)))): next_run = checked
	return next_run

func _search_plans(graph: AnalysisGraph, costs: AnalysisDynamicCosts, seed: Dictionary, penalties: Dictionary, width: int, top: int, first: float, last: float, name: String, only_mode := "") -> Dictionary:
	_phase(name + ":search", "search", first, last)
	var bound: Dictionary = await AnalysisCooperativeSearch.optimistic(graph, graph.index(settings.goal), checkpoint, _domain)
	if cancelled: return {}
	var search := AnalysisTemporalSearch.new()
	search_count += 1
	await search.run(graph, costs, settings, width, bound, seed, penalties, self, _domain, maxi(3, top) if name == "high" else 3)
	if cancelled: return {}
	var result := {}
	for mode: String in (MODES if only_mode.is_empty() else [only_mode]):
		result[mode] = await search.plans(mode, top, self)
		if cancelled: return {}
	return result

func _review(mode: String, plan: Array, forecast: AnalysisTimeline, first: float, last: float, correction_round := 0) -> AnalysisKernelReview:
	_phase("review:%s:%d" % [mode, review_count + 1], "review", first, last)
	var canonical: Array = []
	for action: Dictionary in plan:
		var item := action.duplicate()
		item.erase("forecast_risk")
		canonical.append(item)
	var key := str(canonical) + str(forecast.get_instance_id())
	var run: AnalysisKernelReview
	var candidate: Dictionary
	if _verified.has(key):
		candidate = _verified[key]
		run = candidate.run
	else:
		run = AnalysisKernelReview.new()
		review_count += 1
		await run.run(_scene, document, settings, rules, solver.registry, _sources, plan, forecast, self)
		if cancelled: return run
		candidate = {"run": run, "verification": {"consistent": run.result.consistent, "deviation": run.deviation,
			"corrections": correction_round, "source_mode": mode, "review": review_count}}
		_verified[key] = candidate
	_latest[mode] = run
	if not run.result.ok:
		var failure: Dictionary = run.result.failure.duplicate()
		failure.mode = mode
		failure.actions = plan
		_failures.append(failure)
	else:
		# Every successful native run competes for every automatic objective, including custom runs.
		for target: String in MODES + (["custom"] if mode == "custom" else []):
			if not _best.has(target) or AnalysisObjective.before(AnalysisObjective.measured(target, run.result.path, settings), AnalysisObjective.measured(target, _best[target].run.result.path, settings)):
				_best[target] = candidate
	return run

func _custom_plan() -> Dictionary:
	var graph := _graph
	var current: Vector2i = settings.start
	var facing: int = graph.facing
	var time := 0
	var removed := {}
	var plan: Array = []
	var points: Array = settings.waypoints.duplicate()
	points.append(settings.goal)
	for index in points.size():
		if not removed.is_empty():
			graph = AnalysisGraph.new()
			await graph.build(document, settings.intruder, rules, solver.registry, removed, true, checkpoint)
			if cancelled: return {}
		var source := graph.base[graph.index(current) * 4 + facing]
		var back: Dictionary = await AnalysisCooperativeSearch.reverse(graph, graph.index(points[index]), source, checkpoint)
		if cancelled: return {}
		if back.to_go[source] == AnalysisSearch.UNREACHED:
			return {"ok": false, "step": plan.size() + 1, "time": time, "diagnostics": [AnalysisRules.issue("segments[%d]" % index, TextMessage.make("Custom route segment %d has no static candidate", [index + 1]))]}
		var segment := await AnalysisPlan.from_steps(graph, graph.index(current), AnalysisSearch.follow(graph, back.next, source), checkpoint, time, facing)
		if cancelled: return {}
		for action: Dictionary in segment:
			if action.name == "destroy": removed[[action.source, action.cell]] = true
			if action.name in AnalysisGraph.NAMES: facing = AnalysisGraph.NAMES.find(action.name)
			plan.append(action)
			time = action.time
		current = points[index]
	return {"ok": true, "plan": plan}

## Shared static implementation for stepped, threaded and synchronous entry points.
func _static() -> void:
	_phase("static:prepare", "prepare", 0.0, 0.1)
	_graph = AnalysisGraph.new()
	await _graph.build(document, settings.intruder, rules, solver.registry, {}, true, checkpoint)
	if cancelled: return
	var errors: Array = solver.standing(_graph, settings)
	if not errors.is_empty():
		_finish({"ok": false, "diagnostics": errors})
		return
	if _custom_only:
		var custom := await _static_custom()
		if not cancelled: _finish(custom)
		return
	var start := _graph.index(settings.start)
	var goal := _graph.index(settings.goal)
	var source := _graph.base[start * 4 + _graph.facing]
	var back := await AnalysisCooperativeSearch.reverse(_graph, goal, -1, checkpoint)
	if cancelled: return
	if back.to_go[source] == AnalysisSearch.UNREACHED:
		_finish({"ok": false, "diagnostics": [AnalysisRules.issue("goal", "Start cannot reach goal")]})
		return
	var paths: Array = []
	var weights := AnalysisObjective.coefficients(settings.risk_cost)
	var modes := [["selected", weights[0], weights[1]], ["fastest", 0.0, 1.0], ["stealthiest", 1.0, 0.0]]
	for index in modes.size():
		var mode: Array = modes[index]
		_phase("static:search", "search", 0.1 + 0.2 * index, 0.3 + 0.2 * index)
		var found := await AnalysisCooperativeSearch.search(_graph, source, goal, mode[1], mode[2], back.to_go, AnalysisGraph.risk_units(_graph.entered(-1, start)), checkpoint)
		if cancelled: return
		var steps := AnalysisSearch.loopless(start, AnalysisSearch.steps(_graph, found.inbound, found.reached))
		_append_static(paths, mode[0], AnalysisPath.measure(AnalysisPath.execute(_graph, start, steps), settings.response_time))
	var weakest := await AnalysisCooperativeSearch.weakest(_graph, source, start, settings.response_time * 60, back, checkpoint)
	if cancelled: return
	_append_static(paths, "weakest", AnalysisPath.measure(AnalysisPath.execute(_graph, start, weakest), settings.response_time))
	if not settings.waypoints.is_empty():
		var custom := await _static_custom()
		if cancelled: return
		if not custom.ok:
			_finish(custom)
			return
		_append_static(paths, "custom", custom.path)
	_finish({"ok": true, "diagnostics": [], "paths": paths, "ignored_rules": _graph.ignored_rules + _sources.ignored})

func _static_custom() -> Dictionary:
	var graph := _graph
	var state := AnalysisPath.execute(graph, graph.index(settings.start), [])
	var combined := state.duplicate(true)
	var current: Vector2i = settings.start
	var removed_count := 0
	var points: Array = settings.waypoints.duplicate()
	points.append(settings.goal)
	for index in points.size():
		if not await checkpoint(): return {}
		if state.removed.size() != removed_count:
			graph = AnalysisGraph.new()
			await graph.build(document, settings.intruder, rules, solver.registry, state.removed, true, checkpoint)
			if cancelled: return {}
			removed_count = state.removed.size()
		var start := graph.index(current)
		var goal := graph.index(points[index])
		var source := graph.base[start * 4 + state.facing]
		var back := await AnalysisCooperativeSearch.reverse(graph, goal, source, checkpoint)
		if cancelled: return {}
		if back.to_go[source] == AnalysisSearch.UNREACHED:
			return {"ok": false, "diagnostics": [AnalysisRules.issue("segments[%d]" % index, TextMessage.make("Custom route segment %d is blocked", [index + 1]))]}
		var steps := AnalysisSearch.follow(graph, back.next, source)
		state = AnalysisPath.execute(graph, start, steps, state)
		combined.time = state.time
		combined.cells.append_array(state.cells.slice(1))
		combined.actions.append_array(state.actions)
		combined.events.append_array(state.events)
		combined.steps += state.steps
		combined.destructions += state.destructions
		current = points[index]
	return {"ok": true, "diagnostics": [], "path": AnalysisPath.measure(combined, settings.response_time), "ignored_rules": graph.ignored_rules + _sources.ignored}

func _append_static(paths: Array, label: String, path: Dictionary) -> void:
	for previous: Dictionary in paths:
		if previous.actions == path.actions:
			previous.labels.append(label)
			return
	path["labels"] = [label]
	paths.append(path)

## Drop large driver-owned buffers on the worker before it retires, never on a UI frame.
func release_workspace() -> void:
	assert(done)
	_graph = null
	_costs = null
	_sources = null
	_timeline = null
	_scene = {}
	_best = {}
	_latest = {}
	_verified = {}
	_corridor = null
	_domain = {}
	_failures = []
	_repair_log = []

func _warning(id: String, args: Array = []) -> void:
	var text := TextMessage.make(id, args)
	_warning_texts.append(text)
	_warnings.append(TextMessage.english(text))
