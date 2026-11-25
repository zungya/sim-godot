## A fresh native run per candidate. Only verified runs may become reported paths.
class_name AnalysisKernelReview extends RefCounted
var result := {}
var trace := AnalysisTimeline.new()
var decisions: Array = []
var deviation := {}
var events: AnalysisKernelEvents

func run(scene: Dictionary, document: SceneDocument, settings: Dictionary, rules: Array, registry: AnalysisRules,
		sources: AnalysisDynamicRules, plan: Array, forecast: AnalysisTimeline, task) -> void:
	if not await task.checkpoint(true): return
	var mark := Time.get_ticks_usec()
	var kernel := Simulation.new(scene, PackedStringArray(["formatInput"]))
	task.record_kernel_init(Time.get_ticks_usec() - mark)
	if not await task.checkpoint(): return
	events = AnalysisKernelEvents.new(document, settings.intruder, rules, registry, sources)
	var actor: String = settings.intruder
	var index := 0
	var pending := false
	var failure := {}
	while true:
		var frame: Dictionary = await trace.capture(kernel, actor, task.checkpoint)
		if task.cancelled: return
		events.observe(kernel, frame)
		if deviation.is_empty() and forecast.differs(frame): deviation = {"time": kernel.time, "tick": kernel.time / 60.0}
		if not kernel.exists(actor):
			failure = _failure(index + (0 if pending else 1), kernel.time, "eliminated", "入侵者被淘汰：" + str(kernel.elimination(actor)))
			break
		if pending and actor in kernel.waiting:
			var expected: Dictionary = plan[index - 1]
			var action := kernel.last_action(actor)
			var turn: bool = expected.get("turn", false)
			var intended_turn: bool = turn and not action.success and action.get("reason", "") == "blocked" and document.has(action.by) and document.node(action.by).type in [&"terrain", &"camera"] and kernel.properties(actor).facing == expected.name
			if (not action.success and not intended_turn) or kernel.time != expected.time or kernel.properties(actor).position != expected.to or (expected.has("source") and action.get("target", "") != expected.source):
				failure = _failure(index, kernel.time, "mismatch", "动作结果与候选不符：" + str(action))
				break
			if turn: events.actions[-1].turn = true
			pending = false
		if actor in kernel.waiting:
			decisions.append({"index": index, "time": kernel.time, "position": kernel.properties(actor).position,
				"facing": kernel.properties(actor).facing, "removed": events.graph_removed()})
			if index == plan.size():
				if kernel.properties(actor).position != settings.goal: failure = _failure(index + 1, kernel.time, "goal", "候选未到达终点")
				break
			if not kernel.submit(actor, plan[index].name):
				var reason := "未登记该动作"
				for choice: Dictionary in kernel.available_actions(actor):
					if choice.name == plan[index].name: reason = choice.reason
				failure = _failure(index + 1, kernel.time, "unavailable", "动作不可用：%s（%s）" % [plan[index].name, reason])
				break
			index += 1
			pending = true
		if kernel.time >= settings.time_limit * 60:
			failure = _failure(index, kernel.time, "time_limit", "候选超出时间上限")
			break
		if not await task.checkpoint(): return
		mark = Time.get_ticks_usec()
		kernel.advance_to(mini(kernel.next_time(), settings.time_limit * 60))
		task.record_kernel_step(Time.get_ticks_usec() - mark)
		if not await task.checkpoint(): return
	trace.horizon = settings.time_limit
	result = {"ok": failure.is_empty(), "failure": failure, "deviation": deviation, "consistent": deviation.is_empty()}
	if failure.is_empty(): result.path = events.measured(kernel.time, settings.response_time)

func restart() -> Dictionary:
	var time: int = deviation.time if not deviation.is_empty() else result.failure.time
	var chosen: Dictionary = decisions[0]
	for decision: Dictionary in decisions:
		if decision.time < time or (deviation.is_empty() and result.failure.code == "unavailable" and decision.time == time): chosen = decision
	return chosen

static func _failure(step: int, time: int, code: String, reason: String) -> Dictionary:
	return {"step": maxi(1, step), "time": time, "tick": time / 60.0, "code": code, "reason": reason}
