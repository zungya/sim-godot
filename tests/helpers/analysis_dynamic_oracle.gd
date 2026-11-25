## Independent native replay and exhaustive no-breach oracle. No production forecast/search/event code.
class_name AnalysisDynamicOracle extends RefCounted
const SCALE := 1000000000
var _doc: SceneDocument
var _rules: Array
var _settings: Dictionary
var _frames := {}
var _times: Array[int] = []
var _best := {}
var _targets: Array = []
var _blocked := {}
var _goals := 0

static func _indices(doc: SceneDocument, node: SceneNode, rules: Array) -> Array:
	var by_type := {}
	for index in rules.size():
		var row: Dictionary = rules[index]
		if row.node_type != String(node.type): continue
		if row.target == "node:" + node.id: by_type[row.type] = [2, index]
		elif (row.target == "all" or (node.type == &"terrain" and row.target == "kind:" + node.props.kind)) and not by_type.has(row.type): by_type[row.type] = [1, index]
	var result: Array = by_type.values().map(func(entry: Array) -> int: return entry[1])
	result.sort()
	return result

static func _event(events: Array, rules: Array, index: int, source: String, time: int, cell: Vector2i) -> void:
	events.append([index, source, rules[index].type, time, cell, float(rules[index].pd)])

static func _entry(doc: SceneDocument, sim: Simulation, actor: String, before: Variant, after: Vector2i, rules: Array, events: Array) -> void:
	for id in doc.ids():
		var node := doc.node(id)
		if node.type not in [&"terrain", &"area", &"detection"]: continue
		if node.type == &"terrain" and node.props.kind.is_empty(): continue
		if node.type == &"detection" and node.props.faction == doc.node(actor).props.faction: continue
		var cells: Dictionary = sim.properties(id).cells
		if not cells.has(after): continue
		for index: int in _indices(doc, node, rules):
			if rules[index].type == "pass" or (rules[index].type == "enter" and (before == null or not cells.has(before))): _event(events, rules, index, id, sim.time, after)

static func replay(doc: SceneDocument, settings: Dictionary, path: Dictionary, rules: Array) -> Dictionary:
	var actor: String = settings.intruder
	var tx := SceneTransaction.new(doc.overlay({}, PackedStringArray()), "Independent dynamic oracle")
	for id in doc.ids():
		var node := doc.node(id)
		if node.type != &"character": continue
		if id == actor:
			tx.set_value(id, "controller", "formatInput")
			tx.set_value(id, "position", settings.start)
		elif node.props.controller != "behaviorTree": tx.set_value(id, "controller", "directInput")
	assert(tx.validate().is_empty())
	var sim := Simulation.new(SceneExport.encode(tx.preview()), PackedStringArray(["formatInput"]))
	var events: Array = []
	var inside := {}
	var cursor := 0
	var index := 0
	var pending := false
	var position: Vector2i = settings.start
	var failure := {}
	_entry(doc, sim, actor, null, position, rules, events)
	while true:
		for record: Dictionary in sim.events(actor, cursor):
			if record.kind == "action":
				var after: Vector2i = sim.properties(actor).position
				if record.action == "destroy" and record.success:
					var node := doc.node(record.target)
					for rule: int in _indices(doc, node, rules):
						if rules[rule].type == "destroy": _event(events, rules, rule, node.id, sim.time, record.cell if record.has("cell") else sim.properties(node.id).position)
				if after != position: _entry(doc, sim, actor, position, after, rules, events)
				position = after
			elif record.kind == "enter" and doc.node(record.source_id).type == &"camera":
				for rule: int in _indices(doc, doc.node(record.source_id), rules):
					if rules[rule].type == "camera_enter" and doc.node(record.source_id).props.faction != doc.node(actor).props.faction: _event(events, rules, rule, record.source_id, record.time, position)
		cursor = sim.event_count(actor)
		for guard: String in sim.actors:
			if guard == actor or not sim.exists(guard) or doc.node(guard).props.faction == doc.node(actor).props.faction: continue
			var now: bool = sim.exists(actor) and sim.vision_cells(guard).has(position)
			if now and not inside.get(guard, false):
				for rule: int in _indices(doc, doc.node(guard), rules):
					if rules[rule].type == "vision_enter": _event(events, rules, rule, guard, sim.time, position)
			inside[guard] = now
		if not sim.exists(actor):
			failure = {"step": maxi(1, index), "code": "eliminated", "time": sim.time}
			break
		if actor in sim.waiting:
			if pending:
				var record := sim.last_action(actor)
				var expected: Dictionary = path.actions[index - 1]
				var turned: bool = expected.get("turn", false) and not record.success and record.get("reason", "") == "blocked" and doc.node(record.by).type in [&"terrain", &"camera"]
				if (not record.success and not turned) or sim.time != expected.time or position != expected.to or (expected.has("source") and record.get("target", "") != expected.source):
					failure = {"step": index, "code": "mismatch", "time": sim.time}
					break
			pending = false
			if index == path.actions.size(): break
			if not sim.submit(actor, path.actions[index].name):
				failure = {"step": index + 1, "code": "unavailable", "time": sim.time}
				break
			index += 1
			pending = true
		if sim.time >= settings.time_limit * 60:
			failure = {"step": index, "code": "time_limit", "time": sim.time}
			break
		sim.advance_to(mini(sim.next_time(), settings.time_limit * 60))
	return {"ok": failure.is_empty() and position == settings.goal, "failure": failure, "time": sim.time,
		"events": events, "metrics": _metrics(events, sim.time, settings.response_time)}

static func _metrics(events: Array, time: int, response: int) -> Dictionary:
	var miss := 1.0
	var timely_miss := 1.0
	var total := 0
	var timely := 0
	var cdp: Variant = null
	for index in events.size():
		var event: Array = events[index]
		var risk := roundi(-log(1.0 - minf(event[5], 1.0 - 1e-9)) * SCALE)
		miss *= 1.0 - event[5]
		total += risk
		if event[3] < time - response * 60:
			timely_miss *= 1.0 - event[5]
			timely += risk
			cdp = index
	return {"pd": 1.0 - miss, "pi": 1.0 - timely_miss, "cdp": cdp, "risk": total, "timely_risk": timely}

static func key(mode: String, metrics: Dictionary, time: int, settings: Dictionary) -> Array:
	if mode == "fastest": return [time, metrics.risk]
	if mode == "stealthiest": return [metrics.risk, time]
	if mode == "weakest": return [metrics.timely_risk, time]
	if not settings.use_pd: return [time, metrics.risk]
	if not settings.use_ticks: return [metrics.risk, time]
	return [settings.pd_weight * metrics.risk / SCALE + settings.tick_weight * time / 60.0, time]

func exhaustive(doc: SceneDocument, settings: Dictionary, rules: Array) -> Dictionary:
	_doc = doc
	_rules = rules
	_settings = settings
	var tx := SceneTransaction.new(doc.overlay({}, PackedStringArray()), "Oracle sampling")
	for id in doc.ids():
		if doc.node(id).type == &"character" and doc.node(id).props.controller != "behaviorTree": tx.set_value(id, "controller", "directInput")
	assert(tx.validate().is_empty())
	var sim := Simulation.new(SceneExport.encode(tx.preview()), PackedStringArray(["directInput"]))
	while true:
		var frame := {"vision": {}, "frames": {}}
		for id in sim.actors:
			if id != settings.intruder: frame.vision[id] = sim.vision_cells(id).duplicate()
		for id: String in sim.nodes:
			if sim.nodes[id].type == "camera": frame.frames[id] = sim.display_cells(id)
		_frames[sim.time] = frame
		_times.append(sim.time)
		if sim.time == settings.time_limit * 60: break
		for id in sim.waiting.duplicate(): assert(sim.submit(id, "wait"))
		sim.advance_to(mini(sim.next_time(), settings.time_limit * 60))
	for id in doc.ids():
		var node := doc.node(id)
		if node.type in [&"character", &"camera"] and id != settings.intruder and node.props.faction != doc.node(settings.intruder).props.faction:
			for index: int in _indices(doc, node, rules): _targets.append([id, rules[index].type, index])
		if node.type == &"terrain" and not node.props.kind.is_empty() and node.props.independent_occupy:
			for cell: Vector2i in node.props.cells: _blocked[cell] = true
	var opening: Array = []
	var inside := {}
	for target: Array in _targets:
		var cells: Dictionary = _frames[0].frames[target[0]] if target[1] == "camera_enter" else _frames[0].vision[target[0]]
		inside[target[0]] = cells.has(settings.start)
		if inside[target[0]]: _event(opening, rules, target[2], target[0], 0, settings.start)
	_dfs(settings.start, 0, inside, opening, [])
	return {"best": _best, "goals": _goals}

func _dfs(position: Vector2i, time: int, inside: Dictionary, events: Array, actions: Array) -> void:
	if position == _settings.goal:
		_goals += 1
		var metrics := _metrics(events, time, _settings.response_time)
		for mode in ["selected", "fastest", "stealthiest", "weakest"]:
			var value := key(mode, metrics, time, _settings)
			if not _best.has(mode) or value[0] < _best[mode].key[0] or (value[0] == _best[mode].key[0] and value[1] < _best[mode].key[1]): _best[mode] = {"key": value, "actions": actions.duplicate(), "metrics": metrics, "time": time}
		return
	for action: Dictionary in _doc.node(_settings.intruder).props.actions:
		if action.name not in ["up", "down", "left", "right", "wait"]: continue
		var duration: int = action.quota * 60 / _doc.node(_settings.intruder).props.quota
		var end := time + duration
		if end > _settings.time_limit * 60: continue
		var next := position
		if action.name != "wait": next += Simulation.MOVES[action.name]
		if not CellShapes.contains(_doc.grid_size(), next) or _blocked.has(next): continue
		var seen := inside.duplicate()
		var observed := events.duplicate()
		for at in _times:
			if at <= time or at > end: continue
			var frame: Dictionary = _frames[at]
			if at % 60 == 0:
				for target: Array in _targets:
					if target[1] == "camera_enter": _observe(target, frame.frames[target[0]], position, at, seen, observed)
			if at == end:
				for target: Array in _targets:
					if target[1] == "camera_enter": _observe(target, frame.frames[target[0]], next, at, seen, observed)
			for target: Array in _targets:
				if target[1] == "vision_enter": _observe(target, frame.vision[target[0]], next if at == end else position, at, seen, observed)
		var plan := actions.duplicate()
		plan.append({"name": action.name, "time": end, "from": position, "to": next})
		_dfs(next, end, seen, observed, plan)

func _observe(target: Array, cells: Dictionary, position: Vector2i, time: int, inside: Dictionary, events: Array) -> void:
	var now := cells.has(position)
	if now and not inside[target[0]]: _event(events, _rules, target[2], target[0], time, position)
	inside[target[0]] = now
