## Compare native objective keys, never substitute average PD for a route's objective.
class_name AnalysisObjectiveComparison extends RefCounted

static func classify(medium: Dictionary, high: Dictionary) -> String:
	if not medium.ok and not high.ok: return "neither"
	if not medium.ok: return "high_only"
	if not high.ok: return "medium_only"
	if AnalysisObjective.before(high.objective, medium.objective): return "better"
	if AnalysisObjective.before(medium.objective, high.objective): return "worse"
	return "same"

static func summarize(rows: Array) -> Dictionary:
	var result := {}
	for mode: String in AnalysisTask.MODES:
		var counts := {"better": [], "same": [], "worse": [], "high_only": [], "medium_only": [], "neither": [], "changes": [], "both": 0}
		for index in rows.size():
			var medium: Dictionary = rows[index].medium.paths[mode]
			var high: Dictionary = rows[index].high.paths[mode]
			var kind := classify(medium, high)
			counts[kind].append(index + 1)
			if medium.ok and high.ok: counts.both += 1
			if kind in ["better", "high_only", "worse", "medium_only"]:
				counts.changes.append({"map": index + 1, "kind": kind, "medium": medium, "high": high})
		counts["improved"] = counts.better.size() + counts.high_only.size()
		counts["improvement_rate"] = counts.improved / float(counts.both) if counts.both > 0 else (1.0 if counts.improved > 0 else 0.0)
		result[mode] = counts
	return result
