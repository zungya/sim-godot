extends VerifySuite

func _init() -> void:
	_format()
	_runtime()
	_camera_close()
	finish("Logic rules")

func _format() -> void:
	var doc := LogicCases.create("logic_pick")
	check(NodeCodec.VERSION == 8 and ProjectStorage.VERSION == 8 and SceneExport.VERSION == 7 and SimulationProtocol.VERSION == 4, "Independent format versions advance together")
	check(doc.children("map") == PackedStringArray(["image", "grid", "entity", "semantic", "rule", "signal", "behavior"]) and NodeTypes.is_reserved_id("rule") and not NodeTypes.is_reserved_id("trigger"), "Rule category and reserved identities follow the new structure")
	check(NodeTypes.item_types_for("rule") == PackedStringArray(["rule"]) and doc.node("rule_1").parent == "rule" and NodeTypes.item_types_for("signal") == PackedStringArray(["noticeCli", "signalCli"]), "Rule numbering starts at one and channels stay under Signal")
	var schema := SceneExport.schema()
	check(schema.logic.when.size() == 8 and schema.logic.conditions.size() == 3 and schema.logic.actions.size() == 3 and schema.types.rule.properties.map(func(p: Dictionary) -> String: return p.name) == ["name", "max_runs", "when", "conditions", "actions"], "Schema derives all lists and parameter descriptions from trusted modules")
	var sources := {}
	for id in doc.ids(): sources[id] = NodeCodec.text(doc.node(id))
	var parsed := NodeCodec.decode_scene(doc.uid, sources, {})
	check(parsed.document != null and parsed.diagnostics.is_empty(), "Rule scene roundtrips with all scene constraints")
	for id in doc.ids(): check(NodeCodec.text(parsed.document.node(id)) == sources[id], "Second node serialization is byte stable: " + id)
	var rule := doc.node("rule_1")
	check(rule.props.when.is_read_only() and rule.props.when[0].is_read_only() and rule.props.actions[2].payload.fields[0].is_read_only(), "All nested rule and custom signal containers freeze on commit")
	var cases := [
		["when", [{"type": "future"}], "properties.when[0].type"],
		["when", [{"type": "open", "terrain": "terrain"}], "properties.when[0].type"],
		["when", [{"type": "picked_up"}], "properties.when[0].object"],
		["when", [{"type": "every", "ticks": 0}], "properties.when[0].ticks"],
		["when", [{"type": "every", "ticks": 2147483648}], "properties.when[0].ticks"],
		["when", [{"type": "every", "ticks": 1.0}], "properties.when[0].ticks"],
		["when", [{"type": "every", "ticks": true}], "properties.when[0].ticks"],
		["when", [{"type": "every", "ticks": 1, "extra": 1}], "properties.when[0].extra"],
		["when", [{"type": "picked_up", "object": ""}], "properties.when[0].object"],
		["when", [{"type": "destroyed", "target": "missing"}], "properties.when[0].target"],
		["when", [{"type": "enemy_enter", "detector": "object"}], "properties.when[0].detector"],
		["conditions", [{"type": "actor_faction", "faction": "other"}], "properties.conditions[0].faction"],
		["conditions", [{"type": "actor_is", "character": ""}], "properties.conditions[0].character"],
		["actions", [{"type": "signal", "target": "", "payload": {}}], "properties.actions[0].target"],
		["actions", [{"type": "close", "terrain": "object"}], "properties.actions[0].terrain"],
		["actions", [{"type": "signal", "target": "noticeCli", "payload": {}}], "properties.actions[0].payload.message"],
		["actions", [{"type": "signal", "target": "noticeCli", "payload": {"message": "ok", "extra": "x"}}], "properties.actions[0].payload.extra"],
		["actions", [{"type": "signal", "target": "signalCli", "payload": {"name": "任务", "fields": [{"key": "a", "value": 1}]}}], "properties.actions[0].payload.fields[0].value"],
		["actions", [{"type": "signal", "target": "signalCli", "payload": {"name": " ", "fields": []}}], "properties.actions[0].payload.name"],
		["actions", [{"type": "signal", "target": "signalCli", "payload": {"name": "任务", "fields": [{"key": "x", "value": ""}, {"key": "x", "value": ""}]}}], "properties.actions[0].payload.fields[1].key"]]
	for candidate in cases:
		var raw := NodeCodec.encode(rule)
		raw.properties[candidate[0]] = candidate[1]
		var text := NodeCodec.write(raw)
		var inputs := sources.duplicate()
		inputs[rule.id] = text
		var rejected := NodeCodec.decode_scene(doc.uid, inputs, {})
		check(rejected.document == null and rejected.diagnostics[0].field == candidate[2] and rejected.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, candidate[2]), "Invalid rule parameter has exact path and line: " + candidate[2])
	for category in ["when", "conditions", "actions"]:
		var spec := NodeTypes.spec(&"rule", category)
		check(spec.decode([]) == [] and spec.default == [] and spec.sim, "Empty rule list is valid: " + category)
		var rows: Array = []
		var example: Dictionary = rule.props[category][0]
		for index in 100: rows.append(example)
		check(not spec.decode(rows) is PropertySpec.DecodeError, "A rule list can contain 100 rows: " + category)
		rows.append(example)
		check(spec.decode(rows) is PropertySpec.DecodeError, "A rule list rejects row 101: " + category)
	for value in [-1, 2147483648, 1.0, true]:
		var tx := SceneTransaction.new(doc, "Invalid maximum")
		tx.set_value(rule.id, "max_runs", value)
		check(not tx.validate().is_empty() and is_same(rule, doc.node(rule.id)), "Invalid max_runs preserves committed identity")
	var valid := SceneTransaction.new(doc, "Maximum and optional actor")
	valid.set_value(rule.id, "max_runs", 2147483647)
	valid.set_value(rule.id, "when", [{"type": "eliminated", "character": ""}])
	check(valid.validate().is_empty(), "Maximum int32 count and optional elimination actor are valid")
	for target in ["object", "terrain", "noticeCli", "signalCli", "character"]:
		var tx := SceneTransaction.new(doc, "Reject deletion")
		tx.remove_node(target)
		var errors := tx.validate()
		check(not errors.is_empty() and errors[0].message.contains("规则「") and errors[0].field.begins_with("properties.") and is_same(rule, doc.node(rule.id)), "Every rule reference protects its target and names its source: " + target)
	var unloaded := SceneTransaction.new(doc, "Unload referenced terrain")
	SceneOps.set_terrain_kind(unloaded, "terrain", "")
	check(unloaded.validate()[0].field == "properties.actions[1].terrain", "Open and close require loaded terrain")

func _events(sim: Simulation, kind: String) -> Array:
	return SimulationObservation.world_events(sim, 0).filter(func(e: Dictionary) -> bool: return e.kind == kind)

func _runtime() -> void:
	for scenario in LogicCases.CASES:
		var doc := LogicCases.create(scenario)
		var source := SceneExport.text(doc)
		var history: Array = []
		for episode in 2:
			var sim := Simulation.new(SceneExport.encode(doc), ["formatInput"])
			for choices in LogicCases.trace(scenario): SimulationFixture.act(sim, choices)
			var events := SimulationObservation.world_events(sim, 0)
			check(events.all(func(e: Dictionary) -> bool: return e.kind in ["action", "enter", "exit", "eliminated", "drop", "area_enter", "area_exit", "rule", "open", "close", "notice", "signal"]), "Only protocol-v4 world kinds are emitted: " + scenario)
			for actor in sim.actors:
				check(sim.events(actor).all(func(e: Dictionary) -> bool: return e.kind in ["action", "enter", "exit"]), "Logic events never enter actor observations")
			match scenario:
				"logic_pick":
					check(events.slice(0, 7).map(func(e: Dictionary) -> String: return e.kind) == ["action", "rule", "notice", "open", "signal", "rule", "notice"] and _events(sim, "rule").size() == 2 and sim.carried("character") == ["object"], "Pickup precedes conditions, duplicate timing runs once, ordered actions and rules stay ordered")
				"logic_destroy":
					check(_events(sim, "rule").size() == 4 and _events(sim, "signal").size() == 4 and sim.properties("terrain").cells.is_empty(), "Destruction fires for camera, item and every terrain cell")
				"logic_close":
					var closed := _events(sim, "close")
					check(closed.size() == 2 and closed[0].time == 120 and not closed[0].success and closed[0].by == "character" and closed[1].time == 240 and closed[1].success, "Close fails on the first document-order blocker, then succeeds; unchanged close stays silent")
					check(not sim.is_open_terrain("terrain") and SimulationObservation.world_state(sim).terrain.open.is_empty() and sim.properties("terrain").independent_occupy, "Successful close restores occupancy and removes current-open state")
				"logic_fps", "logic_capture":
					for index in events.size():
						if events[index].kind != "eliminated": continue
						check(events.slice(index, index + 6).map(func(e: Dictionary) -> String: return e.kind) == ["eliminated", "rule", "signal", "rule", "signal", "drop"], "Elimination rule sees inventory before the ordered drop")
					check(_events(sim, "area_exit").size() == (2 if scenario == "logic_fps" else 1), "Elimination leaves areas after drops")
				"logic_every":
					check(_events(sim, "rule").map(func(e: Dictionary) -> Array: return [e.time, e.source]) == [[120, "rule_1"], [120, "rule_2"], [180, "rule_1"], [240, "rule_1"], [240, "rule_2"], [360, "rule_2"], [480, "rule_2"]], "Every uses multiple intervals, deduplicates and enforces counts without an actor")
				"logic_nochange": check(_events(sim, "open").is_empty() and _events(sim, "close").is_empty(), "Initially nonoccupying terrain is unchanged by open and close")
				"logic_detection":
					check(events[0].kind == "enter" and events[0].actor == "character_3" and events[0].source == "camera" and _events(sim, "area_enter").size() == 3 and _events(sim, "area_exit").size() == 3, "Camera, area and detection share document order and Priority; areas include both factions")
			history.append(events)
		check(history[0] == history[1] and SceneExport.text(doc) == source, "Fresh episode restores rule counts, memberships and opened state: " + scenario)

func _camera_close() -> void:
	var sim := Simulation.new(SceneExport.encode(LogicCases.create("logic_close")), ["formatInput"])
	SimulationFixture.act(sim, {"character": "right", "character_2": "left"})
	# Cameras are static in today's actions; exercise the public close hook with a runtime occupant.
	sim.properties("character").position = Vector2i.ZERO
	sim.properties("character_2").position = Vector2i(1, 0)
	sim.properties("camera").position = Vector2i(2, 1)
	sim.close_terrain("terrain", "", "rule_2")
	check(_events(sim, "close").back().by == "camera" and sim.terrain_is_opened("terrain"), "A present occupying camera blocks closing on shared Layer bits")
	sim.properties("camera").collision_layer = 8
	sim.close_terrain("terrain", "", "rule_2")
	check(_events(sim, "close").back().success and not sim.terrain_is_opened("terrain"), "A camera on an unrelated Layer does not block closing")
	sim.open_terrain("terrain", "", "rule_1")
	sim.properties("camera").collision_layer = 3
	sim.properties("terrain").cells.erase(Vector2i(2, 1))
	sim.close_terrain("terrain", "", "rule_2")
	check(_events(sim, "close").back().success, "Destroyed terrain cells do not participate in close conflicts")
