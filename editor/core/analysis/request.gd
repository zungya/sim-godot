## The public input boundary. Coordinates are Vector2i and time is measured in ticks.
class_name AnalysisRequest extends RefCounted

static func parse(document: SceneDocument, options: Dictionary, rules: Variant, registry: AnalysisRules) -> Dictionary:
	var errors := registry.validate(document, rules)
	var value := {"intruder": "", "use_pd": true, "use_ticks": true, "pd_weight": 1.0,
		"tick_weight": 0.1, "response_time": 0, "waypoints": [], "time_limit": null, "strength": "medium"}
	for key in options:
		if key not in value and key not in ["start", "goal"]:
			errors.append(AnalysisRules.issue(str(key), "未知分析参数"))
	value.merge(options, true)
	if value.intruder is String and value.intruder.is_empty():
		var red: Array[String] = []
		for id in document.ids():
			var node := document.node(id)
			if node.type == &"character" and node.props.faction == "red": red.append(id)
		if red.size() == 1: value.intruder = red[0]
	if not value.intruder is String or not document.has(value.intruder) or document.node(value.intruder).type != &"character":
		errors.append(AnalysisRules.issue("intruder", "请选择一个有效入侵者"))
	else:
		if not value.has("start"): value.start = document.node(value.intruder).props.position
	for field in ["start", "goal"]:
		if not value.has(field) or not value[field] is Vector2i or not _inside(value[field], document.grid_size()):
			errors.append(AnalysisRules.issue(field, "请选择网格内的格子"))
	if value.has("start") and value.has("goal") and value.start is Vector2i and value.goal is Vector2i and value.start == value.goal:
		errors.append(AnalysisRules.issue("goal", "终点不能与起点相同"))
	for field in ["use_pd", "use_ticks"]:
		if not value[field] is bool: errors.append(AnalysisRules.issue(field, "路径参考必须为布尔值"))
	if value.use_pd is bool and value.use_ticks is bool and not value.use_pd and not value.use_ticks: errors.append(AnalysisRules.issue("use_pd", "至少勾选一项路径参考"))
	for field in ["pd_weight", "tick_weight"]:
		if (not value[field] is int and not value[field] is float) or not is_finite(float(value[field])) or value[field] <= 0 or value[field] > 1000:
			errors.append(AnalysisRules.issue(field, "权重必须大于 0 且不超过 1000"))
	if not value.response_time is int or value.response_time < 0 or value.response_time > 1000000:
		errors.append(AnalysisRules.issue("response_time", "响应时间必须为 0–1000000 的整数 tick"))
	if value.time_limit != null and (not value.time_limit is int or value.time_limit < 1 or value.time_limit > 100000):
		errors.append(AnalysisRules.issue("time_limit", "时间上限必须为空或 1–100000 的整数 tick"))
	if not value.strength is String or value.strength not in ["low", "medium", "high"]:
		errors.append(AnalysisRules.issue("strength", "搜索强度必须为 low、medium 或 high"))
	if not value.waypoints is Array:
		errors.append(AnalysisRules.issue("waypoints", "路线点必须为数组"))
	else:
		for index in value.waypoints.size():
			var point: Variant = value.waypoints[index]
			if not point is Vector2i or not _inside(point, document.grid_size()): errors.append(AnalysisRules.issue("waypoints[%d]" % index, "路线点必须在网格内"))
	return {"ok": errors.is_empty(), "diagnostics": errors, "value": value}

static func _inside(cell: Vector2i, size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y
