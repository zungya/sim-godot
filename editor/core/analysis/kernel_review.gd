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
	var actor_name: String = document.node(actor).props.name
	var index := 0
	var pending := false
	var failure := {}
	while true:
		var frame: Dictionary = await trace.capture(kernel, actor, task.checkpoint, true)
		if task.cancelled: return
		events.observe(kernel, frame)
		if deviation.is_empty() and forecast.differs(frame): deviation = {"time": kernel.time, "tick": kernel.time / 60.0}
		if not kernel.exists(actor):
			var action_name: String = plan[index - 1].name if pending else (plan[index].name if index < plan.size() else "")
			failure = _failure(index + (0 if pending else 1), kernel.time, "eliminated", "%s时，%s" % [_acting(actor_name, action_name), kernel.elimination(actor).message])
			break
		if pending and actor in kernel.waiting:
			var expected: Dictionary = plan[index - 1]
			var action := kernel.last_action(actor)
			var turn: bool = expected.get("turn", false)
			var intended_turn: bool = turn and not action.success and action.get("reason", "") == "blocked" and document.has(action.by) and document.node(action.by).type in [&"terrain", &"camera"] and kernel.properties(actor).facing == expected.name
			if (not action.success and not intended_turn) or kernel.time != expected.time or kernel.properties(actor).position != expected.to or (expected.has("source") and action.get("target", "") != expected.source):
				var details: Array[String] = []
				if not action.success and not intended_turn: details.append(action.message)
				if kernel.time != expected.time: details.append("预计在 tick %s 完成，实际在 tick %s 完成" % [_tick(expected.time), _tick(kernel.time)])
				if kernel.properties(actor).position != expected.to: details.append("预计到达格子 %s，实际位于 %s" % [expected.to, kernel.properties(actor).position])
				if expected.has("source") and action.get("target", "") != expected.source: details.append("预计目标为%s，实际目标为%s" % [_target(document, expected.source), _target(document, action.get("target", ""))])
				failure = _failure(index, kernel.time, "mismatch", _acting(actor_name, expected.name) + "：" + "；".join(details))
				break
			if turn: events.actions[-1].turn = true
			pending = false
		if actor in kernel.waiting:
			decisions.append({"index": index, "time": kernel.time, "position": kernel.properties(actor).position,
				"facing": kernel.properties(actor).facing, "removed": events.graph_removed()})
			if index == plan.size():
				if kernel.properties(actor).position != settings.goal: failure = _failure(index + 1, kernel.time, "goal", "「%s」结束路线后未到达终点格子 %s，实际位于 %s" % [actor_name, settings.goal, kernel.properties(actor).position])
				break
			if not kernel.submit(actor, plan[index].name):
				var reason := "该动作未在角色动作栏中登记"
				for choice: Dictionary in kernel.available_actions(actor):
					if choice.name == plan[index].name: reason = choice.reason
				failure = _failure(index + 1, kernel.time, "unavailable", _acting(actor_name, plan[index].name) + "不可用：" + reason)
				break
			index += 1
			pending = true
		if kernel.time >= settings.time_limit * 60:
			failure = _failure(index, kernel.time, "time_limit", _acting(actor_name, plan[index - 1].name) + "时超出时间上限（tick %s）" % _tick(settings.time_limit * 60))
			break
		if not await task.checkpoint(): return
		mark = Time.get_ticks_usec()
		kernel.advance_to(mini(kernel.next_time(), settings.time_limit * 60))
		task.record_kernel_step(Time.get_ticks_usec() - mark)
		if not await task.checkpoint(): return
	trace.horizon = settings.time_limit
	result = {"ok": failure.is_empty(), "failure": failure, "deviation": deviation, "consistent": deviation.is_empty()}
	if failure.is_empty():
		result.path = events.measured(kernel.time, settings.response_time)
		result.path.trace = trace.frames

func restart() -> Dictionary:
	var time: int = deviation.time if not deviation.is_empty() else result.failure.time
	var chosen: Dictionary = decisions[0]
	for decision: Dictionary in decisions:
		if decision.time < time or (deviation.is_empty() and result.failure.code == "unavailable" and decision.time == time): chosen = decision
	return chosen

static func _failure(step: int, time: int, code: String, reason: String) -> Dictionary:
	return {"step": maxi(1, step), "time": time, "tick": time / 60.0, "code": code, "reason": "第 %d 步（tick %s）：%s" % [maxi(1, step), _tick(time), reason]}

static func _tick(time: int) -> String:
	return str(time / 60) if time % 60 == 0 else String.num(time / 60.0, 6)

static func _target(document: SceneDocument, id: String) -> String:
	return "无目标" if id.is_empty() else "「%s」" % document.node(id).props.name

static func _acting(actor_name: String, action: String) -> String:
	var labels := {"up": "向上移动", "down": "向下移动", "left": "向左移动", "right": "向右移动", "wait": "等待",
		"destroy": "摧毁", "pick": "拾取", "jump": "跳跃", "attack": "攻击", "": "结束路线"}
	return "「%s」%s" % [actor_name, labels.get(action, "执行未登记的动作")]
