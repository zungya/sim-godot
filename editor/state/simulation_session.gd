## Editor pacing, mixed inputs and the panel link lifecycle; core owns the world/protocol.
class_name SimulationSession extends RefCounted

var kernel: Simulation:
	get: return protocol.kernel if protocol != null else _kernel
var protocol: SimulationProtocol
## Only formatInput scenes attach to the panel; local runs have no link.
var link: SimulationLink
var paused := false
var finished := false
## Set when the link fails or ends the run, so the editor can say why.
var failure := ""
## Whether the panel accepted this run; a failure before that refuses the run instead of ending it.
var attached := false
var _kernel: Simulation
var _elapsed := 0.0

## Whether an exported scene attaches to the panel: only one with a formatInput role does.
static func uses_panel(scene: Dictionary) -> bool:
	return scene.nodes.any(func(node: Dictionary) -> bool: return node.type == "character" and node.properties.controller == "formatInput")

func _init(scene: Dictionary, port := 5577) -> void:
	if uses_panel(scene):
		protocol = SimulationProtocol.new(scene, true)
		link = SimulationLink.new(protocol, port)
	else: _kernel = Simulation.new(scene)

func current_actor() -> String:
	for id in kernel.waiting:
		if kernel.properties(id).controller == "directInput": return id
	return ""

func focus_actor() -> String:
	var direct := current_actor()
	if not direct.is_empty(): return direct
	if protocol != null and not protocol.pending.is_empty(): return protocol.pending[0]
	return ""

func link_status() -> String:
	if link == null: return ""
	if not link.accepted(): return "正在接入面板…"
	if not protocol.started: return "已接入面板 · 等待开始"
	if not protocol.pending.is_empty():
		var names: Array = []
		for id in protocol.pending: names.append("「%s」" % kernel.properties(id).name)
		return "等待回复：" + "、".join(names)
	return "已接入面板"

func advance(delta: float) -> void:
	if link != null:
		var previous_kernel := kernel
		protocol.input_paused = paused
		link.poll()
		attached = attached or link.accepted()
		if link.state in [SimulationLink.State.BUSY, SimulationLink.State.CLOSED]:
			failure = link.reason
			finished = true
			return
		if kernel != previous_kernel:
			paused = false
			_elapsed = 0.0
		if protocol.ended or protocol.closed:
			finished = true
			return
		if link.accepted(): link.send(protocol.request_due())
	if paused or not kernel.waiting.is_empty() or (protocol != null and not protocol.started):
		_elapsed = 0.0
		return
	_elapsed += delta * 4 * Simulation.UNITS_PER_TICK
	var units := floori(_elapsed)
	_elapsed -= units
	kernel.advance_to(kernel.time + units)
	if not kernel.waiting.is_empty(): _elapsed = 0.0
	if link != null:
		link.send(protocol.request_due())
		if protocol.ended: finished = true

func submit(action: String) -> bool:
	return not paused and kernel.submit(current_actor(), action)

## Returns a link that still has to write the editor's ended message before it closes.
func stop() -> SimulationLink:
	if link == null: return null
	if not link.accepted():
		link.close()
		return null
	link.shutdown(protocol.finish())
	return null if link.ended() else link

func status() -> String:
	var state := "已暂停" if paused else ("运行中" if current_actor().is_empty() else "等待「%s」输入" % kernel.properties(current_actor()).name)
	return "tick %s · %s" % [Simulation.format_time(kernel.time), state]
