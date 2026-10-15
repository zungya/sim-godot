## Wall-clock pacing is separate from the exact simulation timeline.
class_name SimulationSession extends RefCounted

var kernel: Simulation
var paused := false
var _elapsed := 0.0

func _init(scene: Dictionary) -> void:
	kernel = Simulation.new(scene)

func current_actor() -> String:
	return "" if kernel.waiting.is_empty() else kernel.waiting[0]

func advance(delta: float) -> void:
	if paused or not current_actor().is_empty():
		_elapsed = 0.0
		return
	_elapsed += delta * 4 * Simulation.UNITS_PER_TICK
	var units := floori(_elapsed)
	_elapsed -= units
	kernel.advance_to(kernel.time + units)
	if not current_actor().is_empty(): _elapsed = 0.0

func submit(action: String) -> bool:
	return not paused and kernel.submit(current_actor(), action)

func status() -> String:
	var state := "已暂停" if paused else ("运行中" if current_actor().is_empty() else "等待「%s」输入" % kernel.properties(current_actor()).name)
	return "tick %s · %s" % [Simulation.format_time(kernel.time), state]
