## Message/state machine only. The host drives networking and advance().
class_name SimulationProtocol extends RefCounted

const NAME := "sim-protocol"
const VERSION := 1
var kernel: Simulation
var controlled: PackedStringArray = []
var pending: PackedStringArray = []
var episode := 0
var started := false
var ended := false
var closed := false
var _scene: Dictionary
var _world_state := false
var _world_cursor := 0
var _agent_cursors: Dictionary = {}
var _last_requests: Dictionary = {}

func _init(scene: Dictionary) -> void:
	_scene = scene.duplicate(true)
	kernel = Simulation.new(_scene, ["formatInput"])
	for id in kernel.actors:
		if kernel.properties(id).controller == "formatInput": controlled.append(id)

func hello() -> Dictionary:
	return {"type": "hello", "protocol": NAME, "version": VERSION, "units_per_tick": Simulation.UNITS_PER_TICK,
		"scene": _scene.duplicate(true), "controlled": Array(controlled)}

static func encode(message: Dictionary) -> String:
	return JSON.stringify(message, "", false, true) + "\n"

static func error(code: String, message: String, fields: Dictionary = {}) -> Dictionary:
	var result := {"type": "error", "code": code, "message": message}
	result.merge(fields)
	return result

func receive(line: String) -> Array[Dictionary]:
	var parsed := StrictJson.parse(line)
	if not parsed.ok: return [error("malformed_json", parsed.message)]
	if not parsed.value is Dictionary or not parsed.value.has("type") or typeof(parsed.value.type) != TYPE_STRING:
		return [error("invalid_message", "消息必须是包含字符串 type 的 JSON 对象。")]
	var message: Dictionary = parsed.value
	if message.type not in ["start", "actions", "observe", "end", "reset", "close"]:
		return [error("unknown_type", "未知消息类型：" + message.type)]
	if not _valid_message(message): return [error("invalid_message", "消息字段缺失、类型错误、重复或包含未知字段。")]
	if message.type == "close":
		closed = true
		if started and not ended: return [_end("client")]
		return []
	if not started:
		if message.type != "start": return [error("not_started", "请先发送 start。")]
		_world_state = message.world_state
		started = true
		return [_start_episode()]
	if message.type == "reset": return [_start_episode()]
	if ended: return [error("episode_ended", "回合已结束，只接受 reset 或 close。")]
	match message.type:
		"start": return [error("invalid_message", "已经开始，请使用 reset 开始新回合。")]
		"end": return [_end("client")]
		"actions", "observe":
			if pending.is_empty(): return [error("not_waiting", "当前没有待回复的 request。")]
			if message.type == "actions": return _actions(message.actions)
			var agents: Array = []
			for id: String in message.characters:
				if id not in kernel.actors: return [error("unknown_character", "未知角色：" + id, {"character": id})]
				var observation := SimulationObservation.encode(kernel, id, _agent_cursors[id])
				agents.append({"character": id, "observation": observation})
			return [{"type": "observation", "agents": agents}]
	return []

## Unlimited simulation time; stop at the next batch of external decisions.
func advance() -> Array[Dictionary]:
	if not started or ended or closed or not pending.is_empty(): return []
	while kernel.waiting.is_empty(): kernel.advance_to(kernel.next_time())
	return [_request()]

func _start_episode() -> Dictionary:
	episode += 1
	ended = false
	kernel = Simulation.new(_scene, ["formatInput"])
	_world_cursor = 0
	_agent_cursors.clear()
	_last_requests.clear()
	for id in kernel.actors:
		_agent_cursors[id] = 0
		_last_requests[id] = 0
	return _request()

func _request() -> Dictionary:
	pending = kernel.waiting.duplicate()
	var world := {"events": SimulationObservation.world_events(kernel, _world_cursor)}
	if _world_state: world.state = SimulationObservation.world_state(kernel)
	var agents: Array = []
	for id in pending:
		agents.append({"character": id, "elapsed": kernel.time - _last_requests[id],
			"observation": SimulationObservation.encode(kernel, id, _agent_cursors[id])})
		_agent_cursors[id] = kernel.event_count(id)
		_last_requests[id] = kernel.time
	_world_cursor = kernel.world_events.size()
	return {"type": "request", "episode": episode, "time": kernel.time, "world": world, "agents": agents}

func _actions(actions: Dictionary) -> Array[Dictionary]:
	for id: String in actions:
		if id not in kernel.actors: return [error("unknown_character", "未知角色：" + id, {"character": id})]
	if actions.size() != pending.size(): return [error("missing_actions", "actions 必须恰好覆盖当前 request 的全部角色。")]
	for id in pending:
		if not actions.has(id): return [error("missing_actions", "actions 必须恰好覆盖当前 request 的全部角色。")]
	# Check the whole batch before scheduling any intention.
	for id in pending:
		var found := false
		for action in kernel.available_actions(id):
			if action.name != actions[id]: continue
			found = true
			if not action.enabled: return [error("invalid_action", "动作当前不可用。", {"character": id, "action": actions[id], "reason": "unavailable"})]
		if not found: return [error("invalid_action", "动作不在该角色的 Action 栏中。", {"character": id, "action": actions[id], "reason": "not_listed"})]
	for id in pending: kernel.submit(id, actions[id])
	pending.clear()
	return []

func _end(reason: String) -> Dictionary:
	ended = true
	pending.clear()
	return {"type": "ended", "episode": episode, "time": kernel.time, "reason": reason}

static func _valid_message(message: Dictionary) -> bool:
	var fields := ["type"]
	match message.type:
		"start":
			fields.append("world_state")
			if not message.has("world_state") or typeof(message.world_state) != TYPE_BOOL: return false
		"actions":
			fields.append("actions")
			if not message.has("actions") or not message.actions is Dictionary: return false
			for value: Variant in message.actions.values():
				if typeof(value) != TYPE_STRING: return false
		"observe":
			fields.append("characters")
			if not message.has("characters") or not message.characters is Array: return false
			var seen := {}
			for id: Variant in message.characters:
				if typeof(id) != TYPE_STRING or seen.has(id): return false
				seen[id] = true
	return message.size() == fields.size()
