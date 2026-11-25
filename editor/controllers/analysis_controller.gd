## Coordinates temporary settings and the core; the panel only presents state and intents.
class_name AnalysisController extends Node

var context: EditorContext
var panel: AnalysisPanel
var solver := SceneAnalysis.new()

func setup(value: EditorContext, view: AnalysisPanel) -> void:
	context = value
	panel = view
	panel.option_requested.connect(set_option)
	panel.rule_requested.connect(set_rule)
	panel.rule_type_requested.connect(set_rule_type)
	panel.run_requested.connect(run)
	panel.tool_requested.connect(begin_tool)
	panel.load_route_requested.connect(load_route)
	panel.clear_route_requested.connect(func() -> void: set_route([]))
	panel.row_requested.connect(func(index: int) -> void:
		context.active.analysis.selected = index
		context.analysis_changed.emit())
	context.analysis_point_requested.connect(set_point)
	context.analysis_remove_requested.connect(remove_point)
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		session.analysis.invalidate()
		if session == context.active: context.analysis_changed.emit())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		session.analysis.invalidate()
		if session == context.active: context.analysis_changed.emit())

func set_active(active: bool) -> void:
	context.analysis_active = active
	if not active and String(context.tool).begins_with("analysis_"): context.set_tool(&"select")
	context.analysis_changed.emit()

func _ready_document() -> bool:
	return context.active != null and not context.active.is_broken() and context.can_edit()

func _refuse(message: String) -> void:
	context.active.analysis.notice = message
	context.notice.emit(message)
	context.analysis_changed.emit()

func _may_analyse() -> bool:
	if not _ready_document(): return false
	if not context.active.drafts.is_empty():
		_refuse("当前地图有未应用的 Script 草稿，请先应用或放弃草稿再分析。")
		return false
	return true

func set_option(field: String, value: Variant) -> void:
	if not _ready_document(): return
	var state := context.active.analysis
	var candidate := state.options.duplicate(true)
	candidate[field] = value
	var parsed := AnalysisRequest.parse(context.active.document, candidate, [], solver.registry)
	var errors: Array = parsed.diagnostics.filter(func(issue: Diagnostic) -> bool:
		if issue.field == field: return true
		if field in ["use_pd", "use_ticks"] and issue.field == "use_pd": return true
		return field == "start" and issue.field == "goal" and value is Vector2i and candidate.has("goal") and value == candidate.goal)
	if not errors.is_empty():
		_refuse(errors[0].message)
		return
	if field in ["start", "goal"] and not _standable(parsed.value, [value]): return
	state.options = candidate
	state.clear_results()
	state.notice = "设置已更新，请开始分析。"
	context.analysis_changed.emit()

func set_rule(index: int, row: Dictionary) -> void:
	if not _ready_document(): return
	var state := context.active.analysis
	var candidate: Array = state.rules.duplicate(true)
	if row.is_empty(): candidate.remove_at(index)
	elif index < 0: candidate.append(row)
	else: candidate[index] = row
	var errors := solver.registry.validate(context.active.document, candidate)
	# Allow repairing/removing one stale rule while others still refer to deleted nodes.
	var own := candidate.size() - 1 if index < 0 else index
	var prefix := "rules[%d]" % own
	for issue in errors:
		if not row.is_empty() and (issue.field == prefix or issue.field.begins_with(prefix + ".") or not issue.field.ends_with(".target")):
			_refuse(issue.message)
			return
	state.rules = candidate
	state.clear_results()
	state.notice = "PD 规则已更新，请开始分析。"
	context.analysis_changed.emit()

func run() -> void:
	if not _may_analyse(): return
	var state := context.active.analysis
	var options := state.options.duplicate(true)
	options.waypoints = []
	var result := solver.analyse(context.active.document, options, state.rules)
	state.clear_results()
	if not result.ok:
		_refuse(result.diagnostics[0].message + "（" + result.diagnostics[0].field + "）")
		return
	state.paths = result.paths
	state.ignored_rules = result.ignored_rules
	state.notice = "分析完成。" if result.ignored_rules.is_empty() else "分析完成；%d 条同阵营检测规则未生效。" % result.ignored_rules.size()
	state.show_custom = not state.options.waypoints.is_empty()
	if state.show_custom: _custom()
	context.analysis_changed.emit()

func _custom() -> void:
	var state := context.active.analysis
	var result := solver.custom_route(context.active.document, state.options, state.rules)
	state.custom = result.path if result.ok else {}
	state.custom_error = "" if result.ok else result.diagnostics[0].message + "（" + result.diagnostics[0].field + "）"

func begin_tool(field: String) -> void:
	if _ready_document() and context.analysis_active: context.set_tool(StringName("analysis_" + field))

func set_point(field: String, cell: Vector2i, index: int) -> void:
	if not _ready_document(): return
	if field != "route":
		set_option(field, cell)
		return
	var points: Array = context.active.analysis.options.waypoints.duplicate()
	if index < 0: points.append(cell)
	else: points[index] = cell
	set_route(points)

func set_route(points: Array) -> void:
	if not _may_analyse(): return
	var state := context.active.analysis
	var options := state.options.duplicate(true)
	options.waypoints = points
	var parsed := AnalysisRequest.parse(context.active.document, options, [], solver.registry)
	for issue: Diagnostic in parsed.diagnostics:
		if issue.field.begins_with("waypoints"):
			_refuse(issue.message)
			return
	if not points.is_empty() and not _standable(parsed.value, points): return
	state.options.waypoints = points
	state.custom = {}
	state.custom_error = ""
	state.show_custom = not points.is_empty() and options.has("goal")
	if points.is_empty():
		if not state.stale: state.notice = "路线已清空。"
	elif not options.has("goal"):
		state.notice = "路线点已保存，请先选择终点。"
	elif state.stale:
		state.notice = "路线已更新，结果已过期，请重新分析。"
	else:
		_custom()
		state.notice = "自定义路线已更新。" if state.custom_error.is_empty() else "自定义路线不可通行，其他搜索结果保留。"
		var rows := state.rows()
		for index in rows.size():
			if "custom" in rows[index].labels: state.selected = index
	if state.selected >= state.rows().size(): state.selected = 0
	context.analysis_changed.emit()

func remove_point(index: int) -> void:
	var points: Array = context.active.analysis.options.waypoints.duplicate()
	points.remove_at(index)
	set_route(points)

func load_route() -> void:
	if not _may_analyse(): return
	var parsed := AnalysisRequest.parse(context.active.document, context.active.analysis.options, [], solver.registry)
	if not context.active.document.has(parsed.value.intruder):
		_refuse("请先选择入侵者。")
		return
	var points: Array = []
	for entry: Dictionary in context.active.document.node(parsed.value.intruder).props.route: points.append(entry.cell)
	set_route(points)

func _standable(options: Dictionary, points: Array) -> bool:
	if not context.active.document.has(options.intruder):
		_refuse("请先选择入侵者。")
		return false
	var graph := AnalysisGraph.new(context.active.document, options.intruder, [], solver.registry, {}, false)
	for cell: Vector2i in points:
		if graph.blocked.has(graph.index(cell)):
			_refuse("格子被障碍占据，不能放置分析点。")
			return false
	return true

func set_rule_type(index: int, node_type: String) -> void:
	if not _ready_document(): return
	var state := context.active.analysis
	if state.rules[index].node_type == node_type: return
	var row := solver.registry.new_rule(context.active.document, state.rules, node_type, index)
	if row.is_empty():
		_refuse("该节点类型的静态规则组合已全部占用。")
		return
	row.pd = state.rules[index].pd
	set_rule(index, row)
