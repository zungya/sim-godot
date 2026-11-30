class_name AnalysisObjective extends RefCounted

static func key(mode: String, risk: int, time: int, settings: Dictionary) -> Array:
	if mode == "fastest": return [time, risk]
	if mode in ["stealthiest", "weakest"]: return [risk, time]
	var ticks: float = 1.0 / settings.risk_cost
	if ticks > 1e280: return [settings.risk_cost * risk / AnalysisGraph.RISK_SCALE + time / 60.0, time]
	return [1.0 * risk / AnalysisGraph.RISK_SCALE + ticks * time / 60.0, time]

static func measured(mode: String, path: Dictionary, settings: Dictionary) -> Array:
	var chosen: Array = path.events
	if mode == "weakest": chosen = path.events.filter(func(event: Dictionary) -> bool: return event.timely)
	return key(mode, AnalysisGraph.risk_units(chosen), path.time, settings)

static func before(a: Array, b: Array) -> bool:
	return b.is_empty() or a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])

static func coefficients(risk_cost: float) -> Array:
	# Default 1 / 10 keeps the former 0.1 coefficient bit-for-bit.
	var ticks := 1.0 / risk_cost
	# Extremely small valid inputs can overflow reciprocal × integer time.
	# Use the equivalent tick + risk_cost × risk normalization in that case.
	return [risk_cost, 1.0] if ticks > 1e280 else [1.0, ticks]
