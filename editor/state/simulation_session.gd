## Editor pacing, mixed inputs and transport lifecycle; core owns the world/protocol.
class_name SimulationSession extends RefCounted

var kernel: Simulation:
	get: return protocol.kernel if protocol != null else _kernel
var protocol: SimulationProtocol
var server: SimulationServer
var paused := false
var finished := false
var listen_error := OK
var messages: Array[String] = []
var _kernel: Simulation
var _elapsed := 0.0
var _resume_after_reconnect := false

func _init(scene: Dictionary, port := 5577) -> void:
	if scene.nodes.any(func(node: Dictionary) -> bool: return node.type == "character" and node.properties.controller == "formatInput"):
		protocol = SimulationProtocol.new(scene, true)
		server = SimulationServer.new(protocol)
		listen_error = server.listen(port)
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

func network_status() -> String:
	if server == null: return ""
	var prefix := "端口 %d · " % server.port()
	if not server.connected(): return prefix + "等待连接"
	if not protocol.connection_started: return prefix + "已连接 · 等待 start"
	if not protocol.pending.is_empty():
		var names: Array = []
		for id in protocol.pending: names.append("「%s」" % kernel.properties(id).name)
		return prefix + "等待外部程序为%s决策" % "、".join(names)
	return prefix + "已连接"

func advance(delta: float) -> void:
	if server != null:
		var previous_kernel := kernel
		var ready := protocol.connection_started
		protocol.input_paused = paused
		server.poll()
		if server.disconnected:
			_resume_after_reconnect = not paused
			paused = true
			server.accept_reconnection()
			messages.append("外部程序已断开，运行已暂停；重新连接并发送 start 可继续。")
		if kernel != previous_kernel:
			paused = false
			_elapsed = 0.0
		if not ready and protocol.connection_started and _resume_after_reconnect:
			paused = false
			_resume_after_reconnect = false
		if protocol.ended or protocol.closed:
			finished = true
			return
		if server.connected(): server.send(protocol.request_due())
	if paused or not kernel.waiting.is_empty() or (protocol != null and not protocol.connection_started):
		_elapsed = 0.0
		return
	_elapsed += delta * 4 * Simulation.UNITS_PER_TICK
	var units := floori(_elapsed)
	_elapsed -= units
	kernel.advance_to(kernel.time + units)
	if not kernel.waiting.is_empty(): _elapsed = 0.0
	if server != null:
		var updates := protocol.request_due()
		if server.connected(): server.send(updates)
		if protocol.ended: finished = true

func submit(action: String) -> bool:
	return not paused and kernel.submit(current_actor(), action)

func stop() -> SimulationServer:
	if server == null: return null
	server.shutdown(protocol.finish())
	return server

func status() -> String:
	var state := "已暂停" if paused else ("运行中" if current_actor().is_empty() else "等待「%s」输入" % kernel.properties(current_actor()).name)
	return "tick %s · %s" % [Simulation.format_time(kernel.time), state]
