class_name AnalysisObjective extends RefCounted

static func key(mode: String, risk: int, time: int, settings: Dictionary) -> Array:
	if mode == "fastest" or (mode == "selected" and not settings.use_pd): return [time, risk]
	if mode in ["stealthiest", "weakest"] or (mode == "selected" and not settings.use_ticks): return [risk, time]
	return [settings.pd_weight * risk / AnalysisGraph.RISK_SCALE + settings.tick_weight * time / 60.0, time]

static func measured(mode: String, path: Dictionary, settings: Dictionary) -> Array:
	var chosen: Array = path.events
	if mode == "weakest": chosen = path.events.filter(func(event: Dictionary) -> bool: return event.timely)
	return key(mode, AnalysisGraph.risk_units(chosen), path.time, settings)

static func before(a: Array, b: Array) -> bool:
	return b.is_empty() or a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])
