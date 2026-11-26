## Project-manifest input codec. Geometry, references and relationships are checked only at analysis time.
class_name AnalysisSettings extends RefCounted
const FIELDS := ["intruder", "start", "goal", "waypoints", "use_pd", "use_ticks", "pd_weight", "tick_weight", "response_time", "time_limit", "strength", "rules"]
const RULE_FIELDS := ["node_type", "target", "type", "pd"]

static func defaults() -> Dictionary:
	return {"intruder": "", "start": null, "goal": null, "waypoints": [], "use_pd": true, "use_ticks": true,
		"pd_weight": 1.0, "tick_weight": 0.1, "response_time": 0, "time_limit": null, "strength": "medium", "rules": []}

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
		else: result[key] = float(inputs[key]) if key in ["pd_weight", "tick_weight"] else inputs[key]
	return result

static func decode(value: Variant) -> Dictionary:
	var issues: Array[Diagnostic] = []
	if not _keys(value, FIELDS, "", issues): return {"ok": false, "value": defaults(), "diagnostics": issues}
	if not value.intruder is String: _issue(issues, "intruder", "入侵者必须是字符串。")
	for key in ["start", "goal"]:
		if value[key] != null: _cell(value[key], key, issues)
	if not value.waypoints is Array: _issue(issues, "waypoints", "路线点必须是数组。")
	else:
		for index in value.waypoints.size(): _cell(value.waypoints[index], "waypoints[%d]" % index, issues)
	for key in ["use_pd", "use_ticks"]:
		if not value[key] is bool: _issue(issues, key, "路径参考必须是布尔值。")
	for key in ["pd_weight", "tick_weight"]: _number(value[key], key, 0.0, 1000.0, true, issues)
	_integer(value.response_time, "response_time", 0, 1000000, issues)
	if value.time_limit != null: _integer(value.time_limit, "time_limit", 1, 100000, issues)
	if not value.strength is String or value.strength not in ["low", "medium", "high"]: _issue(issues, "strength", "搜索强度必须是 low、medium 或 high。")
	if not value.rules is Array: _issue(issues, "rules", "PD 规则必须是数组。")
	else:
		for index in value.rules.size():
			var path := "rules[%d]" % index
			var row: Variant = value.rules[index]
			if not _keys(row, RULE_FIELDS, path, issues): continue
			for key in ["node_type", "target", "type"]:
				if not row[key] is String: _issue(issues, path + "." + key, "规则标识必须是字符串。")
			_number(row.pd, path + ".pd", 0.0, 1.0, false, issues)
	if not issues.is_empty(): return {"ok": false, "value": defaults(), "diagnostics": issues}
	# Canonical field order, coordinate representation and numeric types on both IO boundaries.
	return {"ok": true, "value": pack(options(value), value.rules), "diagnostics": issues}

static func _keys(value: Variant, fields: Array, path: String, issues: Array[Diagnostic]) -> bool:
	if not value is Dictionary:
		_issue(issues, path, "分析设置必须是对象。" if path.is_empty() else "PD 规则必须是对象。")
		return false
	var before := issues.size()
	for key in value:
		if key not in fields: _issue(issues, _field(path, str(key)), "未知分析设置字段：" + str(key))
	for key in fields:
		if not value.has(key): _issue(issues, _field(path, key), "缺少分析设置字段：" + key)
	return before == issues.size()

static func _cell(value: Variant, path: String, issues: Array[Diagnostic]) -> void:
	if not value is Array or value.size() != 2:
		_issue(issues, path, "格坐标必须是含两个整数的数组。")
		return
	for index in 2: _integer(value[index], path + "[%d]" % index, -2147483648, 2147483647, issues)

static func _integer(value: Variant, path: String, low: int, high: int, issues: Array[Diagnostic]) -> void:
	if not value is int or value < low or value > high: _issue(issues, path, "必须是 %d–%d 的整数。" % [low, high])

static func _number(value: Variant, path: String, low: float, high: float, exclusive: bool, issues: Array[Diagnostic]) -> void:
	if (not value is int and not value is float) or not is_finite(float(value)) or value < low or value > high or (exclusive and value == low):
		_issue(issues, path, "权重必须大于 0 且不超过 1000。" if exclusive else "PD 必须是 0–1 的有限数值。")

static func _field(path: String, key: String) -> String:
	return key if path.is_empty() else path + "." + key

static func _issue(issues: Array[Diagnostic], path: String, message: String) -> void:
	issues.append(Diagnostic.create("ANALYSIS_SETTINGS", message, "", path))
