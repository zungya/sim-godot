extends VerifySuite

func _init() -> void:
	_format_and_rejection()
	_transactions()
	_runtime()
	finish("Signal gateway")

func _document() -> SceneDocument:
	return SimulationFixture.create([Vector2i.ONE], func(tx: SceneTransaction) -> void:
		var channel := SimulationFixture.node(tx, &"signalFormatOut")
		tx.set_value(channel, "name", "目标😀")
		tx.set_value(channel, "fields", [{"key": "team", "value": "red"}, {"key": "points", "value": "0"}])
		var other := SimulationFixture.node(tx, &"signalFormatOut")
		tx.set_value(other, "fields", [{"key": "points", "value": "100"}, {"key": "team", "value": "green"}, {"key": "note", "value": ""}])
		for index in 2:
			var actions: Array = [{"type": "signal", "target": channel, "payload": {"fields": [{"key": "team", "value": "blue" if index == 0 else "black"}, {"key": "points", "value": "10" if index == 0 else "30"}]}}]
			if index == 0: actions.append({"type": "signal", "target": channel, "payload": {"fields": [{"key": "team", "value": "gold"}, {"key": "points", "value": "20"}]}})
			SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], actions), [], ["formatInput"])

func _snapshot(doc: SceneDocument) -> Array[SceneNode]:
	var nodes: Array[SceneNode] = []
	for id in doc.ids(): nodes.append(doc.node(id))
	return nodes

func _same(doc: SceneDocument, nodes: Array[SceneNode]) -> bool:
	return nodes.all(func(node: SceneNode) -> bool: return is_same(node, doc.node(node.id)))

func _commit(doc: SceneDocument, history: CommandHistory, build: Callable) -> void:
	var tx := SceneTransaction.new(doc, "Signal fields")
	build.call(tx)
	check(tx.validate().is_empty(), "Signal editing transaction validates")
	var change := tx.commit()
	check(change != null, "Signal editing transaction changes the intended nodes")
	history.push(change)
	change.apply(doc)

func _format_and_rejection() -> void:
	var doc := _document()
	var spec := NodeTypes.spec(&"signalFormatOut", "fields")
	var schema := SceneExport.schema()
	check(NodeTypes.signal_types() == PackedStringArray(["signalFormatOut"]) and NodeTypes.max_count(&"signalFormatOut") == 0 and spec.sim and spec.default == [] and NodeTypes.props(&"signalFormatOut").map(func(p: PropertySpec) -> String: return p.name) == ["name", "fields"], "Output channel has exactly its declared simulation properties and no count limit")
	check(schema.node_version == 9 and schema.export_version == 8 and schema.types.signalFormatOut.signal_payload[0].keys_from == "fields" and schema.logic.actions[2].parameters[0].targets == ["signalFormatOut"], "Schema publishes the target instance key source and current independent versions")
	check(NodeTypes.signal_declaration(&"signalFormatOut", "fields") == NodeTypes.signal_payload(&"signalFormatOut")[0] and NodeTypes.signal_declaration(&"signalFormatOut", "name") == null and NodeTypes.signal_declaration(&"object", "custom_properties") == null, "Field declaration classification follows keys_from and excludes ordinary custom properties")
	var many: Array = []
	for index in 100: many.append({"key": "field_%d" % index, "value": "😀".repeat(256)})
	check(spec.check_error(many) == null, "A channel permits 100 fields and 256 codepoint text values")
	many.append({"key": "overflow", "value": ""})
	check(spec.check_error(many).path == "[100].key", "Channel field count rejects the 101st field")
	var cases := [
		[{}, "MISSING_PROPERTY", "fields"],
		[{"fields": [], "extra": "x"}, "UNKNOWN_PROPERTY", "extra"],
		[{"fields": "bad"}, "PROPERTY_TYPE", "fields"],
		[{"fields": []}, "SIGNAL_FIELDS", "fields[0].key"],
		[{"fields": [{"key": "team", "value": ""}]}, "SIGNAL_FIELDS", "fields[1].key"],
		[{"fields": [{"key": "team", "value": ""}, {"key": "points", "value": ""}, {"key": "extra", "value": ""}]}, "SIGNAL_FIELDS", "fields[2].key"],
		[{"fields": [{"key": "points", "value": ""}, {"key": "team", "value": ""}]}, "SIGNAL_FIELDS", "fields[0].key"],
		[{"fields": [{"key": "wrong", "value": ""}, {"key": "points", "value": ""}]}, "SIGNAL_FIELDS", "fields[0].key"],
		[{"fields": [{"key": "team", "value": "a\nb"}, {"key": "points", "value": ""}]}, "PROPERTY_RANGE", "fields[0].value"]]
	var sources := {}
	for id in doc.ids(): sources[id] = NodeCodec.text(doc.node(id))
	for case in cases:
		var raw := NodeCodec.encode(doc.node("rule_1"))
		raw.properties.actions[0].payload = case[0]
		var text := NodeCodec.write(raw)
		var candidate := sources.duplicate()
		candidate.rule_1 = text
		var rejected := NodeCodec.decode_scene(doc.uid, candidate, {})
		var path: String = "properties.actions[0].payload." + case[2]
		check(rejected.document == null and rejected.diagnostics[0].code == case[1] and rejected.diagnostics[0].field == path and rejected.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, path), "Payload mismatch rejects at the first exact field and line: " + path)
		if case[1] == "SIGNAL_FIELDS": check(rejected.diagnostics[0].message.contains("目标😀"), "Field mismatch names its target channel")
	var changed := NodeCodec.encode(doc.node("signalFormatOut"))
	changed.properties.fields[1].key = "score"
	var stale := sources.duplicate()
	stale.signalFormatOut = NodeCodec.write(changed)
	var refused := NodeCodec.decode_scene(doc.uid, stale, {})
	check(refused.document == null and refused.diagnostics[0].node_id == "rule_1" and refused.diagnostics[0].field == "properties.actions[0].payload.fields[1].key", "A channel-only Script edit is rejected at the unchanged referring rule")
	var decoded := NodeCodec.decode_scene(doc.uid, sources, {}).document
	check(decoded.node("signalFormatOut").props.fields.is_read_only() and decoded.node("signalFormatOut").props.fields[0].is_read_only() and decoded.node("rule_1").props.actions[0].payload.fields[0].is_read_only(), "Declarations and per-action values are independently deeply frozen")
	check(NodeCodec.text(decoded.node("signalFormatOut")) == sources.signalFormatOut and NodeCodec.text(decoded.node("rule_1")) == sources.rule_1, "Declarations and per-action values retain byte-stable second serialization")

func _transactions() -> void:
	var doc := _document()
	var history := CommandHistory.new()
	var before := _snapshot(doc)
	# Probe a future payload group only in the transaction candidate, without committing it.
	var grouped := SceneTransaction.new(doc, "Preserve other payload groups")
	var grouped_actions: Array = doc.node("rule_1").props.actions.duplicate(true)
	grouped_actions[0].payload["other"] = [{"key": "extension", "value": "保留😀"}]
	var seeded := grouped.set_value("rule_1", "actions", grouped_actions)
	SceneOps.set_signal_fields(grouped, "signalFormatOut", "fields", [{"key": "team", "value": "red"}, {"key": "score", "value": "0"}], PackedInt32Array([0, 1]))
	check(seeded and grouped.node("rule_1").props.actions[0].payload == {"fields": [{"key": "team", "value": "blue"}, {"key": "score", "value": "10"}], "other": [{"key": "extension", "value": "保留😀"}]} and _same(doc, before) and history.state_id() == 0, "Synchronization changes only the declared payload group in the candidate and preserves other keys and the document")
	_commit(doc, history, SceneOps.set_signal_fields.bind("signalFormatOut", "fields", [{"key": "team", "value": "red"}, {"key": "score", "value": "0"}], PackedInt32Array([0, 1])))
	var after := _snapshot(doc)
	check(doc.node("rule_1").props.actions[0].payload.fields == [{"key": "team", "value": "blue"}, {"key": "score", "value": "10"}] and doc.node("rule_1").props.actions[1].payload.fields[1].value == "20" and doc.node("rule_2").props.actions[0].payload.fields[1].value == "30", "Rename preserves every value across all actions and rules")
	history.undo(doc)
	check(_same(doc, before), "One undo restores all channel and rule identities")
	history.redo(doc)
	check(_same(doc, after), "One redo restores the complete frozen multi-node edit")
	_commit(doc, history, SceneOps.set_signal_fields.bind("signalFormatOut", "fields", [{"key": "score", "value": "0"}, {"key": "team", "value": "red"}], PackedInt32Array([1, 0])))
	check(doc.node("rule_1").props.actions[0].payload.fields == [{"key": "score", "value": "10"}, {"key": "team", "value": "blue"}], "Reorder carries values with their explicit old rows")
	_commit(doc, history, SceneOps.set_signal_fields.bind("signalFormatOut", "fields", [{"key": "score", "value": "0"}], PackedInt32Array([0])))
	_commit(doc, history, SceneOps.set_signal_fields.bind("signalFormatOut", "fields", [{"key": "note", "value": "hello"}, {"key": "score", "value": "0"}], PackedInt32Array([-1, 0])))
	check(doc.node("rule_2").props.actions[0].payload.fields == [{"key": "note", "value": "hello"}, {"key": "score", "value": "30"}], "Deletion removes values and insertion uses the new field's default at its declared position")
	var rule := doc.node("rule_1")
	_commit(doc, history, SceneOps.set_signal_fields.bind("signalFormatOut", "fields", [{"key": "note", "value": "changed-default"}, {"key": "score", "value": "0"}], PackedInt32Array([0, 1])))
	check(is_same(rule, doc.node("rule_1")) and doc.node("rule_1").props.actions[0].payload.fields[0].value == "hello", "Changing only defaults leaves all existing action nodes and values untouched")
	before = _snapshot(doc)
	var state := history.state_id()
	var failed := SceneTransaction.new(doc, "Reject complete sync")
	SceneOps.set_signal_fields(failed, "signalFormatOut", "fields", [{"key": "renamed", "value": ""}], PackedInt32Array([0]))
	failed.set_value("rule_2", "name", doc.node("rule_1").props.name)
	check(not failed.validate().is_empty() and _same(doc, before) and history.state_id() == state, "A failure after synchronization leaves every document node and history unchanged")
	var noop := SceneTransaction.new(doc, "Same declaration")
	SceneOps.set_signal_fields(noop, "signalFormatOut", "fields", doc.node("signalFormatOut").props.fields, PackedInt32Array([0, 1]))
	check(noop.validate().is_empty() and noop.commit() == null, "An unchanged declaration does not enter history")
	_commit(doc, history, SceneOps.set_signal_target.bind("rule_1", "actions", 0, "signalFormatOut_2"))
	check(doc.node("rule_1").props.actions[0].payload.fields == [{"key": "points", "value": "100"}, {"key": "team", "value": "green"}, {"key": "note", "value": "hello"}], "Target switch keeps same-name values and uses new defaults in the target order")

func _runtime() -> void:
	var doc := LogicCases.create("signal_fields")
	var sim := Simulation.new(SceneExport.encode(doc), ["formatInput"])
	SimulationFixture.act(sim, {})
	var events := SimulationObservation.world_events(sim, 0).filter(func(event: Dictionary) -> bool: return event.kind == "signal")
	check(events.size() == 3 and events.map(func(event: Dictionary) -> int: return event.fields.size()) == [2, 0, 3], "Runtime emits the declared empty and multi-field channel shapes")
	for event in events:
		check(event.keys() == ["time", "kind", "actor", "source", "rule", "name", "fields"] and event.name == sim.properties(event.source).name, "Signal event fields are ordered and name comes from its channel")
	check(sim.events("character").all(func(record: Dictionary) -> bool: return record.kind in ["action", "enter", "exit"]), "Signals never enter actor observation events")
	var logs := sim.drain_logs().filter(func(record: Dictionary) -> bool: return record.kind == "signal")
	check(logs[1].message == "Rule \"rule\" -> \"无字段😀\"" and logs[2].message == "Rule \"rule\" -> \"得分😀\": team=blue, points=10, note=中文😀" + String.chr(7), "Runtime log uses the exact rule-to-channel format, including empty fields")
