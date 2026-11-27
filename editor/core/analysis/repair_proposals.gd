## Native incident geometry and deterministic diversity penalties; never reported as PD.
class_name AnalysisRepairProposals extends RefCounted

static func incident(graph: AnalysisGraph, run: AnalysisKernelReview, forecast: AnalysisTimeline, sources: AnalysisDynamicRules, checkpoint: Callable) -> Dictionary:
	var cells := {}
	var records: Array = []
	var detected := {}
	for event: Dictionary in run.events.events:
		if event.kind in ["vision_enter", "camera_enter"]: detected[event.source] = event.time
	var impact: int = run.deviation.time if not run.deviation.is_empty() else run.trace.times[-1]
	var actual := run.trace.sample(impact)
	var expected := forecast.sample(impact)
	for source: Dictionary in sources.sources:
		var now: Dictionary = source.type.coverage(actual, source.node)
		var before: Dictionary = source.type.coverage(expected, source.node)
		var changed: bool = now != before
		if not changed and not detected.has(source.source): continue
		var time: int = detected.get(source.source, impact)
		var coverage: Dictionary = source.type.coverage(run.trace.sample(time), source.node)
		records.append({"source": source.source, "time": time, "deviation": changed})
		for cell: Vector2i in coverage:
			cells[graph.index(cell)] = true
			if not await checkpoint.call(): return {}
		if changed:
			for cell: Vector2i in now:
				cells[graph.index(cell)] = true
				if not await checkpoint.call(): return {}
	return {"cells": cells, "sources": records}

static func penalties(_graph: AnalysisGraph, coverage: Dictionary, used: Dictionary, index: int, checkpoint: Callable) -> Dictionary:
	var result := {}
	if index == 0: return result # Keep the unpenalized observed continuation among the proposals.
	for cell: int in coverage:
		result[cell] = (2 + index) * AnalysisGraph.RISK_SCALE
		if not await checkpoint.call(): return {}
	for cell: int in used:
		result[cell] = result.get(cell, 0) + index * AnalysisGraph.RISK_SCALE
		if not await checkpoint.call(): return {}
	return result

static func key(plan: Array) -> String:
	var canonical: Array = []
	for action: Dictionary in plan:
		var value := action.duplicate()
		value.erase("forecast_risk")
		canonical.append(value)
	return str(canonical)
