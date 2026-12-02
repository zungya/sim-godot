## Public, nonmutating Analyse core. Settings and results are caller-owned memory.
class_name SceneAnalysis extends RefCounted

var registry: AnalysisRules

func _init(rules := AnalysisRules.new()) -> void:
	registry = rules

func analyse(document: SceneDocument, options: Dictionary, rules: Variant = [], cache: AnalysisTimelineCache = null) -> Dictionary:
	return create_task(document, options, rules, cache, false).run()

func custom_route(document: SceneDocument, options: Dictionary, rules: Variant = [], cache: AnalysisTimelineCache = null) -> Dictionary:
	return create_task(document, options, rules, cache, true).run()

static func standing(graph: AnalysisGraph, settings: Dictionary) -> Array[Diagnostic]:
	var errors: Array[Diagnostic] = []
	for field in ["start", "goal"]:
		if graph.blocked.has(graph.index(settings[field])): errors.append(AnalysisRules.issue(field, "The cell is blocked and cannot be occupied"))
	for index in settings.waypoints.size():
		if graph.blocked.has(graph.index(settings.waypoints[index])): errors.append(AnalysisRules.issue("waypoints[%d]" % index, "A waypoint is blocked"))
	return errors

func create_task(document: SceneDocument, options: Dictionary, rules: Variant = [], cache: AnalysisTimelineCache = null, custom_only := false) -> AnalysisTask:
	return AnalysisTask.new(self, document, options, rules, cache if cache != null else AnalysisTimelineCache.new(), custom_only)
