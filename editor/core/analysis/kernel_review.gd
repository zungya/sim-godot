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
			failure = _failure(index + (0 if pending else 1), kernel.time, "eliminated", TextMessage.make("While %s, %s", [_acting(actor_name, action_name), TextMessage.source(kernel.elimination(actor).message)]))
			break
		if pending and actor in kernel.waiting:
			var expected: Dictionary = plan[index - 1]
			var action := kernel.last_action(actor)
			var turn: bool = expected.get("turn", false)
			var intended_turn: bool = turn and not action.success and action.get("reason", "") == "blocked" and document.has(action.by) and document.node(action.by).type in [&"terrain", &"camera"] and kernel.properties(actor).facing == expected.name
			if (not action.success and not intended_turn) or kernel.time != expected.time or kernel.properties(actor).position != expected.to or (expected.has("source") and action.get("target", "") != expected.source):
				var details: Array = []
				if not action.success and not intended_turn: details.append(TextMessage.source(action.message))
				if kernel.time != expected.time: details.append(TextMessage.make("Expected completion at tick %s; completed at tick %s", [_tick(expected.time), _tick(kernel.time)]))
				if kernel.properties(actor).position != expected.to: details.append(TextMessage.make("Expected cell %s; actual cell %s", [expected.to, kernel.properties(actor).position]))
				if expected.has("source") and action.get("target", "") != expected.source: details.append(TextMessage.make("Expected target %s; actual target %s", [_target(document, expected.source), _target(document, action.get("target", ""))]))
				failure = _failure(index, kernel.time, "mismatch", TextMessage.make("%s: %s", [_acting(actor_name, expected.name), TextMessage.join(details, "; ")]))
				break
			if turn: events.actions[-1].turn = true
			pending = false
		if actor in kernel.waiting:
			decisions.append({"index": index, "time": kernel.time, "position": kernel.properties(actor).position,
				"facing": kernel.properties(actor).facing, "removed": events.graph_removed()})
			if index == plan.size():
				if kernel.properties(actor).position != settings.goal: failure = _failure(index + 1, kernel.time, "goal", TextMessage.make("\"%s\" finished its route without reaching goal cell %s; actual cell %s", [actor_name, settings.goal, kernel.properties(actor).position]))
				break
			if not kernel.submit(actor, plan[index].name):
				var reason := "The action is not registered in the character's Action list"
				for choice: Dictionary in kernel.available_actions(actor):
					if choice.name == plan[index].name: reason = choice.reason
				failure = _failure(index + 1, kernel.time, "unavailable", TextMessage.make("%s unavailable: %s", [_acting(actor_name, plan[index].name), TextMessage.source(reason)]))
				break
			index += 1
			pending = true
		if kernel.time >= settings.time_limit * 60:
			failure = _failure(index, kernel.time, "time_limit", TextMessage.make("%s exceeded the time limit (tick %s)", [_acting(actor_name, plan[index - 1].name), _tick(settings.time_limit * 60)]))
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

static func _failure(step: int, time: int, code: String, reason: Dictionary) -> Dictionary:
	var text := TextMessage.make("Step %d (tick %s): %s", [maxi(1, step), _tick(time), reason])
	return {"step": maxi(1, step), "time": time, "tick": time / 60.0, "code": code, "reason": TextMessage.english(text), "text": text}

static func _tick(time: int) -> String:
	return str(time / 60) if time % 60 == 0 else String.num(time / 60.0, 6)

static func _target(document: SceneDocument, id: String) -> Dictionary:
	return TextMessage.make("no target") if id.is_empty() else TextMessage.make("\"%s\"", [document.node(id).props.name])

static func _acting(actor_name: String, action: String) -> Dictionary:
	var labels := {"up": "moving up", "down": "moving down", "left": "moving left", "right": "moving right", "wait": "waiting",
		"destroy": "destroying", "pick": "picking up", "jump": "jumping", "attack": "attacking", "": "finishing the route"}
	return TextMessage.make("\"%s\" %s", [actor_name, TextMessage.make(labels.get(action, "performing an unregistered action"))])
