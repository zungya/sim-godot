## Public, nonmutating Analyse core. Settings and results are caller-owned memory.
class_name SceneAnalysis extends RefCounted

var registry: AnalysisRules

func _init(rules := AnalysisRules.new()) -> void:
	registry = rules

func analyse(document: SceneDocument, options: Dictionary, rules: Variant = [], cache: AnalysisTimelineCache = null) -> Dictionary:
	var request := AnalysisRequest.parse(document, options, rules, registry)
	if not request.ok: return request
	var settings: Dictionary = request.value
	var dynamic := AnalysisDynamicRules.new(document, settings.intruder, rules, registry)
	if not dynamic.sources.is_empty(): return create_task(document, options, rules, cache, false).run()
	var graph := AnalysisGraph.new(document, settings.intruder, rules, registry)
	var diagnostics := _standing(graph, settings)
	if not diagnostics.is_empty(): return {"ok": false, "diagnostics": diagnostics}
	var start := graph.index(settings.start)
	var goal := graph.index(settings.goal)
	var source := graph.base[start * 4 + graph.facing]
	var back := AnalysisSearch.reverse(graph, goal)
	if back.to_go[source] == AnalysisSearch.UNREACHED:
		return {"ok": false, "diagnostics": [AnalysisRules.issue("goal", "起点无法到达终点")]}
	var paths: Array = []
	var modes := [["fastest", 0.0, 1.0], ["stealthiest", 1.0, 0.0]]
	if settings.use_pd and settings.use_ticks: modes.push_front(["selected", settings.pd_weight, settings.tick_weight])
	for mode: Array in modes:
		var found := AnalysisSearch.search(graph, source, goal, mode[1], mode[2], back.to_go, AnalysisGraph.risk_units(graph.entered(-1, start)))
		var steps := AnalysisSearch.loopless(start, AnalysisSearch.steps(graph, found.inbound, found.reached))
		_append(paths, mode[0], AnalysisPath.measure(AnalysisPath.execute(graph, start, steps), settings.response_time))
	if not settings.use_pd or not settings.use_ticks:
		var label := "fastest" if settings.use_ticks else "stealthiest"
		var selected: Dictionary
		for path: Dictionary in paths:
			if label in path.labels: selected = path
		selected.labels.push_front("selected")
		paths.erase(selected)
		paths.push_front(selected)
	var weakest := AnalysisSearch.weakest(graph, source, start, settings.response_time * 60, back)
	_append(paths, "weakest", AnalysisPath.measure(AnalysisPath.execute(graph, start, weakest), settings.response_time))
	if not settings.waypoints.is_empty():
		var custom := custom_route(document, options, rules)
		if not custom.ok: return custom
		_append(paths, "custom", custom.path)
	return {"ok": true, "diagnostics": [], "paths": paths, "ignored_rules": graph.ignored_rules + dynamic.ignored}

func custom_route(document: SceneDocument, options: Dictionary, rules: Variant = [], cache: AnalysisTimelineCache = null) -> Dictionary:
	var request := AnalysisRequest.parse(document, options, rules, registry)
	if not request.ok: return request
	var settings: Dictionary = request.value
	var dynamic := AnalysisDynamicRules.new(document, settings.intruder, rules, registry)
	if not dynamic.sources.is_empty(): return create_task(document, options, rules, cache, true).run()
	var graph := AnalysisGraph.new(document, settings.intruder, rules, registry)
	var errors := _standing(graph, settings)
	if not errors.is_empty(): return {"ok": false, "diagnostics": errors}
	var state := AnalysisPath.execute(graph, graph.index(settings.start), [])
	var combined := state.duplicate(true)
	var current: Vector2i = settings.start
	var removed_count := 0
	var points: Array = settings.waypoints.duplicate()
	points.append(settings.goal)
	for index in points.size():
		if state.removed.size() != removed_count:
			graph = AnalysisGraph.new(document, settings.intruder, rules, registry, state.removed)
			removed_count = state.removed.size()
		var start := graph.index(current)
		var goal := graph.index(points[index])
		var source := graph.base[start * 4 + state.facing]
		var back := AnalysisSearch.reverse(graph, goal, source)
		if back.to_go[source] == AnalysisSearch.UNREACHED:
			return {"ok": false, "diagnostics": [AnalysisRules.issue("segments[%d]" % index, "自定义路线第 %d 段无法通行" % (index + 1))]}
		var steps := AnalysisSearch.follow(graph, back.next, source)
		state = AnalysisPath.execute(graph, start, steps, state)
		combined.time = state.time
		combined.cells.append_array(state.cells.slice(1))
		combined.actions.append_array(state.actions)
		combined.events.append_array(state.events)
		combined.steps += state.steps
		combined.destructions += state.destructions
		current = points[index]
	return {"ok": true, "diagnostics": [], "path": AnalysisPath.measure(combined, settings.response_time), "ignored_rules": graph.ignored_rules + dynamic.ignored}

static func _standing(graph: AnalysisGraph, settings: Dictionary) -> Array[Diagnostic]:
	var errors: Array[Diagnostic] = []
	for field in ["start", "goal"]:
		if graph.blocked.has(graph.index(settings[field])): errors.append(AnalysisRules.issue(field, "格子被障碍占据，不能站立"))
	for index in settings.waypoints.size():
		if graph.blocked.has(graph.index(settings.waypoints[index])): errors.append(AnalysisRules.issue("waypoints[%d]" % index, "路线点被障碍占据"))
	return errors

static func _append(paths: Array, label: String, path: Dictionary) -> void:
	for previous: Dictionary in paths:
		if previous.actions == path.actions:
			previous.labels.append(label)
			return
	path["labels"] = [label]
	paths.append(path)

func create_task(document: SceneDocument, options: Dictionary, rules: Variant = [], cache: AnalysisTimelineCache = null, custom_only := false) -> AnalysisTask:
	return AnalysisTask.new(self, document, options, rules, cache if cache != null else AnalysisTimelineCache.new(), custom_only)

static func standing(graph: AnalysisGraph, settings: Dictionary) -> Array[Diagnostic]:
	return _standing(graph, settings)
