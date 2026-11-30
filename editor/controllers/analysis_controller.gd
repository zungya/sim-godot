## Coordinates per-map settings and the core; the panel only presents state and intents.
class_name AnalysisController extends Node

var context: EditorContext
var panel: AnalysisPanel
var solver := SceneAnalysis.new()
var worker := AnalysisWorker.new()
var _snapshot_document: SceneDocument
var _task: AnalysisTask
var _session: DocumentSession
var _main_result := {}
var _custom_job := false
var _last_frame := -1
var _project_root := ""

func setup(value: EditorContext, view: AnalysisPanel) -> void:
	context = value
	panel = view
	panel.option_requested.connect(set_option)
	panel.rule_requested.connect(set_rule)
	panel.rule_type_requested.connect(set_rule_type)
	panel.run_requested.connect(run)
	panel.cancel_requested.connect(cancel)
	panel.tool_requested.connect(begin_tool)
	panel.load_route_requested.connect(load_route)
	panel.clear_route_requested.connect(func() -> void: set_route([]))
	panel.row_requested.connect(func(index: int) -> void:
		if not _ready_document(): return
		context.active.analysis.selected = index
		context.analysis_changed.emit())
	context.analysis_point_requested.connect(set_point)
	context.analysis_remove_requested.connect(remove_point)
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		var was_running := session == _session
		if was_running: _cancel("地图已修改，分析已取消。")
		session.analysis.invalidate()
		if was_running: session.analysis.notice = "地图已修改，分析已取消；结果已过期。" if session.analysis.stale else "地图已修改，分析已取消，请开始分析。"
		if session == context.active: context.analysis_changed.emit())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		var was_running := session == _session
		if was_running: _cancel("地图已重新加载，分析已取消。")
		session.analysis.invalidate()
		if was_running: session.analysis.notice = "地图已重新加载，分析已取消；结果已过期。" if session.analysis.stale else "地图已重新加载，分析已取消，请开始分析。"
		if session == context.active: context.analysis_changed.emit())

	context.active_document_changed.connect(func() -> void:
		if _session != null and context.active != _session: _cancel("已切换地图，分析已取消。"))
	context.project_changed.connect(func() -> void:
		if _session != null: _cancel("项目已关闭，分析已取消。" if context.project_root.is_empty() else ("项目已重新加载，分析已取消。" if context.project_root == _project_root else "项目已切换，分析已取消。"))
		if context.project_root.is_empty(): worker.shutdown())
	context.simulation_changed.connect(func() -> void:
		if context.simulation != null: _cancel("已开始运行，分析已取消。"))

func _exit_tree() -> void:
	_cancel("分析已取消。", false)
	worker.shutdown()

func _process(_delta: float) -> void:
	_advance()

func cancel() -> void:
	_cancel("分析已取消，设置已保留。")

func _cancel(message: String, notify := true) -> void:
	if _task == null: return
	worker.cancel()
	_session.analysis.running = false
	_session.analysis.phase = ""
	_session.analysis.progress = 0.0
	_session.analysis.clear_results()
	_session.analysis.notice = message
	_task = null
	_session = null
	_snapshot_document = null
	_project_root = ""
	_main_result = {}
	if notify:
		context.notice.emit(message)
		context.analysis_changed.emit()

func _advance() -> void:
	if _task == null:
		worker.collect()
		return
	if _last_frame == Engine.get_process_frames(): return
	_last_frame = Engine.get_process_frames()
	var active_task := _task
	var snapshot := worker.poll()
	var state := _session.analysis
	state.phase = ("自定义 · " if _custom_job else "") + _phase_text(snapshot.phase, snapshot.repair_round)
	var recent := {}
	for entry: Dictionary in snapshot.phases:
		if entry.phase == "preplay": recent["preplay"] = "预演"
		elif entry.phase.begins_with("review:"): recent["review"] = _phase_text(entry.phase, entry.round)
		elif entry.phase.begins_with("repair:"): recent["repair"] = _phase_text(entry.phase, entry.round)
	if not recent.is_empty(): state.phase += " · 已过：" + "、".join(recent.values())
	state.progress = snapshot.progress if _main_result.is_empty() else 0.85 + 0.15 * snapshot.progress
	if not _custom_job and not state.options.waypoints.is_empty(): state.progress *= 0.85
	if state.options.time_limit == null and snapshot.time_limit != null: state.auto_time_limit = snapshot.time_limit
	context.analysis_progress_changed.emit()
	if _task != active_task: return
	if not snapshot.done: return
	var result: Dictionary = snapshot.result
	worker.complete()
	_task = null
	if _custom_job:
		_finish_custom(result)
	else:
		_main_result = result
		if result.ok and state.show_custom: _custom()
		else: _finish()

func _phase_text(value: String, round: int) -> String:
	if value.begins_with("review:"): return "复核第 %s 条" % value.get_slice(":", 2) + (" · 修正第 %d 轮" % round if round > 0 else "")
	if value.begins_with("repair:"): return "修正第 %d 轮" % round
	if value == "preplay": return "预演"
	if value == "prepare:preplay_copy": return "预演 · 准备"
	if value in ["pending", "static:prepare"] or value.begins_with("prepare"): return "准备"
	if value == "complete": return "完成"
	return "搜索"

func _finish() -> void:
	var state := _session.analysis
	if not _main_result.is_empty():
		state.outcome = _main_result.duplicate()
		state.outcome.erase("paths")
		state.paths = _main_result.get("paths", [])
		state.ignored_rules = _main_result.get("ignored_rules", [])
		if not _main_result.ok:
			state.notice = _main_result.diagnostics[0].message
		elif _main_result.get("dynamic", false):
			state.notice = "动态分析完成 · %d tick · %s强度 · %s。" % [_main_result.time_limit, {"low": "低", "medium": "中", "high": "高"}[_main_result.strength], "已复用预演缓存" if _main_result.preplay_reused else "预演已生成"]
		else: state.notice = "分析完成。"
		if _main_result.ok: state.notice += " " + panel.route_summary(state.paths)
		if not state.ignored_rules.is_empty(): state.notice += " %d 处规则未生效，详见规则与结果说明。" % state.ignored_rules.size()
	else:
		state.notice = "自定义路线已更新。" if state.custom_error.is_empty() else "自定义路线不可通行，其他搜索结果保留。"
	state.running = false
	state.phase = ""
	state.progress = 1.0
	_session = null
	_snapshot_document = null
	_project_root = ""
	_main_result = {}
	context.analysis_changed.emit()

func _finish_custom(result: Dictionary) -> void:
	var state := _session.analysis
	var path: Dictionary = result.path.duplicate() if result.ok else {}
	if result.ok and result.has("verification"): path.verification = {"custom": result.verification}
	state.custom = path
	state.custom_error = "" if result.ok else result.diagnostics[0].message
	if _main_result.is_empty():
		var rows := state.rows()
		for index in rows.size():
			if "custom" in rows[index].labels: state.selected = index
	_finish()

func set_active(active: bool) -> void:
	context.analysis_active = active
	context.analysis_mode_changed.emit()
	if active:
		context.cancel_placement()
		context.set_tool(&"select")
	if not active and String(context.tool).begins_with("analysis_"): context.set_tool(&"select")
	context.analysis_changed.emit()

func _ready_document() -> bool:
	return context.active != null and not context.active.is_broken() and context.simulation == null and not context.active.analysis.running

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
		return field == "start" and issue.field == "goal" and value is Vector2i and candidate.has("goal") and value == candidate.goal)
	if not errors.is_empty():
		_refuse(errors[0].message)
		return
	if field == "risk_cost": candidate.risk_cost = float(value)
	if field in ["start", "goal"] and not _standable(parsed.value, [value]): return
	if field in ["intruder", "start", "goal"]: state.auto_time_limit = 0
	state.options = candidate
	state.clear_results()
	state.notice = "设置已更新，请开始分析。"
	context.documents_changed.emit()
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
	if row.is_empty() or index < 0 or row.type != state.rules[index].type or row.target != state.rules[index].target: state.auto_time_limit = 0
	state.rules = candidate
	state.clear_results()
	state.notice = "PD 规则已更新，请开始分析。"
	context.documents_changed.emit()
	context.analysis_changed.emit()

func run() -> void:
	if not _may_analyse(): return
	panel.commit_pending()
	var state := context.active.analysis
	var options := state.options.duplicate(true)
	options.waypoints = []
	state.clear_results()
	state.show_custom = not state.options.waypoints.is_empty()
	state.running = true
	state.progress = 0.0
	state.phase = "准备"
	state.notice = "正在分析，完成前不显示部分结果。"
	_session = context.active
	_project_root = context.project_root
	_custom_job = false
	_main_result = {}
	_snapshot_document = _session.document.overlay({}, [])
	_task = solver.create_task(_snapshot_document, options, state.rules, state.cache)
	worker.start(_task)
	context.analysis_changed.emit()
	_advance()

func _custom() -> void:
	if _session == null:
		_session = context.active
		_project_root = context.project_root
	var state := _session.analysis
	_snapshot_document = _session.document.overlay({}, [])
	state.running = true
	state.progress = 0.85 if not _main_result.is_empty() else 0.0
	state.phase = "自定义 · 准备"
	state.notice = "正在复核自定义路线。"
	_custom_job = true
	_task = solver.create_task(_snapshot_document, state.options, state.rules, state.cache, true)
	worker.start(_task)
	context.analysis_changed.emit()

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
	if state.selected >= state.rows().size(): state.selected = 0
	context.documents_changed.emit()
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
	var row := solver.registry.new_rule(context.active.document, state.rules, node_type, index, true)
	if row.is_empty():
		_refuse("该节点类型的规则组合已全部占用。")
		return
	row.pd = state.rules[index].pd
	set_rule(index, row)

func set_breakpoint(time: int, index := -1) -> void:
	if context.active == null: return
	var state := context.active.analysis
	var path := state.selected_path()
	if path.is_empty() or time < 0 or time > path.time: return
	state.cursor_time = time
	state.breakpoint_entry = index
	context.analysis_breakpoint_changed.emit()

func set_show_steps(enabled: bool) -> void:
	if context.active == null: return
	context.active.analysis.show_steps = enabled
	context.active.analysis.breakpoint_entry = -1
