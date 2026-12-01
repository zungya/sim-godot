## Project-manifest input codec. Geometry, references and relationships are checked only at analysis time.
class_name AnalysisSettings extends RefCounted
const FIELDS := ["intruder", "start", "goal", "waypoints", "risk_cost", "response_time", "time_limit", "strength", "rules"]
const RULE_FIELDS := ["node_type", "target", "type", "pd"]

static func defaults() -> Dictionary:
	return {"intruder": "", "start": null, "goal": null, "waypoints": [], "risk_cost": 10.0, "response_time": 0, "time_limit": null, "strength": "medium", "rules": []}

static func options(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	result.erase("rules")
	for key in ["start", "goal"]:
		if value[key] == null: result.erase(key)
		else: result[key] = Vector2i(value[key][0], value[key][1])
	result.waypoints = value.waypoints.map(func(cell: Array) -> Vector2i: return Vector2i(cell[0], cell[1]))
	return result

static func pack(inputs: Dictionary, rules: Array) -> Dictionary:
	var result := defaults()
	for key in FIELDS:
		if key in ["start", "goal"]:
			if inputs.has(key): result[key] = [inputs[key].x, inputs[key].y]
		elif key == "waypoints": result[key] = inputs.waypoints.map(func(cell: Vector2i) -> Array: return [cell.x, cell.y])
		elif key == "rules":
			for row: Dictionary in rules: result.rules.append({"node_type": row.node_type, "target": row.target, "type": row.type, "pd": float(row.pd)})
		else: result[key] = float(inputs[key]) if key == "risk_cost" else inputs[key]
	return result

static func decode(value: Variant) -> Dictionary:
	var issues: Array[Diagnostic] = []
	if not _keys(value, FIELDS, "", issues): return {"ok": false, "value": defaults(), "diagnostics": issues}
	if not value.intruder is String: _issue(issues, "intruder", "intruder must be a string.")
	for key in ["start", "goal"]:
		if value[key] != null: _cell(value[key], key, issues)
	if not value.waypoints is Array: _issue(issues, "waypoints", "waypoints must be an array.")
	else:
		for index in value.waypoints.size(): _cell(value.waypoints[index], "waypoints[%d]" % index, issues)
	_number(value.risk_cost, "risk_cost", 0.0, 100000.0, true, issues)
	_integer(value.response_time, "response_time", 0, 1000000, issues)
	if value.time_limit != null: _integer(value.time_limit, "time_limit", 1, 100000, issues)
	if not value.strength is String or value.strength not in ["low", "medium", "high"]: _issue(issues, "strength", "strength must be low, medium or high.")
	if not value.rules is Array: _issue(issues, "rules", "PD rules must be an array.")
	else:
		for index in value.rules.size():
			var path := "rules[%d]" % index
			var row: Variant = value.rules[index]
			if not _keys(row, RULE_FIELDS, path, issues): continue
			for key in ["node_type", "target", "type"]:
				if not row[key] is String: _issue(issues, path + "." + key, "Rule identifiers must be strings.")
			_number(row.pd, path + ".pd", 0.0, 1.0, false, issues)
	if not issues.is_empty(): return {"ok": false, "value": defaults(), "diagnostics": issues}
	# Canonical field order, coordinate representation and numeric types on both IO boundaries.
	return {"ok": true, "value": pack(options(value), value.rules), "diagnostics": issues}

static func _keys(value: Variant, fields: Array, path: String, issues: Array[Diagnostic]) -> bool:
	if not value is Dictionary:
		_issue(issues, path, "Analysis settings must be an object." if path.is_empty() else "PD rule must be an object.")
		return false
	var before := issues.size()
	for key in value:
		if key not in fields: _issue(issues, _field(path, str(key)), "Unknown analysis setting field: " + str(key))
	for key in fields:
		if not value.has(key): _issue(issues, _field(path, key), "Missing analysis setting field: " + key)
	return before == issues.size()

static func _cell(value: Variant, path: String, issues: Array[Diagnostic]) -> void:
	if not value is Array or value.size() != 2:
		_issue(issues, path, "Cell coordinates must be an array of two integers.")
		return
	for index in 2: _integer(value[index], path + "[%d]" % index, -2147483648, 2147483647, issues)

static func _integer(value: Variant, path: String, low: int, high: int, issues: Array[Diagnostic]) -> void:
	if not value is int or value < low or value > high: _issue(issues, path, "Must be an integer from %d to %d." % [low, high])

static func _number(value: Variant, path: String, low: float, high: float, exclusive: bool, issues: Array[Diagnostic]) -> void:
	if (not value is int and not value is float) or not is_finite(float(value)) or value < low or value > high or (exclusive and value == low):
		_issue(issues, path, "risk_cost must be greater than 0 and at most 100000." if exclusive else "PD must be a finite number from 0 to 1.")

static func _field(path: String, key: String) -> String:
	return key if path.is_empty() else path + "." + key

static func _issue(issues: Array[Diagnostic], path: String, message: String) -> void:
	issues.append(Diagnostic.create("ANALYSIS_SETTINGS", message, "", path))
