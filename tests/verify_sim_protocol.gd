extends VerifySuite

func _init() -> void: call_deferred("_run")

func _scene(quotas: Array = []) -> Dictionary:
	return SceneExport.encode(SimulationFixture.create([Vector2i.ONE, Vector2i(3, 1), Vector2i(8, 8)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "observation_level", "global")
		tx.set_value("character_2", "observation_level", "map")
		tx.set_value("character_2", "facing", "left")
		var signal_event := SimulationFixture.signal_text(tx, "原文 Ω\\n保留")
		var enter := SimulationFixture.logic(tx, [], [signal_event])
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(2, 2))
		tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i.ONE: true}}, {"ticks": 1, "cells": {Vector2i(2, 1): true}}])
		SimulationFixture.listen(tx, enter, {"type": "enemy_enter", "detector": camera})
		SimulationFixture.listen(tx, enter, {"type": "enemy_exit", "detector": camera})
		var detector := SimulationFixture.node(tx, &"detection")
		tx.set_value(detector, "cells", {Vector2i(2, 1): true})
		SimulationFixture.listen(tx, enter, {"type": "enemy_enter", "detector": detector})
		SimulationFixture.listen(tx, enter, {"type": "enemy_exit", "detector": detector})
		var open_action := {"type": "open", "terrain": "terrain"}
		var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(5, 5): true})
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "position", Vector2i.ONE)
		SimulationFixture.listen(tx, SimulationFixture.logic(tx, [], [open_action, signal_event]), {"type": "picked_up", "object": item})
		var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
		tx.set_value(timer, "actions", [signal_event]), quotas, ["formatInput", "formatInput", "directInput"]))

## The test plays the panel; the in-process link connects to it like the command-line runner does.
func _panel(scene: Dictionary) -> SimulationPanelFixture:
	var panel := SimulationPanelFixture.new(self, func(port: int) -> SimulationLink: return SimulationLink.new(SimulationProtocol.new(scene), port))
	await panel.accept()
	return panel

func _errors() -> void:
	var scene := _scene()
	var client := await _panel(scene)
	var server := client.link()
	var hello := client.hello
	check(hello.keys() == ["type", "protocol", "version", "units_per_tick", "scene", "controlled"] and hello.protocol == "sim-protocol" and hello.version == 5 and hello.units_per_tick == 60 and hello.controlled == ["character", "character_2"] and hello.scene == scene, "TCP hello has exact fields, initial scene and Priority-sorted controlled roles")
	# TCP fragments are held until newline, then parsed as exactly one message.
	client.send_text("{\"type\":\"sta")
	await client.pump()
	check(not server.protocol.started, "An incomplete TCP line does not start an episode")
	client.send_text("rt\",\"world_state\":true}\n")
	var request := await client.read()
	check(request.type == "request" and request.episode == 1 and request.time == 0 and request.world.has("state") and request.agents.size() == 2 and request.agents.all(func(agent: Dictionary) -> bool: return agent.elapsed == 0 and agent.observation.time == 0), "Start returns one batched initial request with world state and zero elapsed")
	check(request.agents[0].observation.has("global") and not request.agents[1].observation.has("global"), "TCP protocol applies each controlled role's independent observation level")
	var initial_events: Array = request.world.events
	var baseline := SimulationObservation.world_state(server.protocol.kernel)
	var cases := [
		["{bad\n", "malformed_json"],
		["{\"type\":\"end\",\"type\":\"reset\"}\n", "malformed_json"],
		["{\"type\":\"future\"}\n", "unknown_type"],
		["[]\n", "invalid_message"],
		["{\"type\":3}\n", "invalid_message"],
		["{\"type\":\"observe\"}\n", "invalid_message"],
		["{\"type\":\"observe\",\"characters\":[1]}\n", "invalid_message"],
		["{\"type\":\"observe\",\"characters\":[\"character\",\"character\"]}\n", "invalid_message"],
		["{\"type\":\"observe\",\"characters\":[],\"extra\":0}\n", "invalid_message"],
		["{\"type\":\"actions\",\"actions\":{\"character\":1}}\n", "invalid_message"],
		["{\"type\":\"actions\",\"actions\":{}}\n", "missing_actions"],
		["{\"type\":\"actions\",\"actions\":{\"ghost\":\"wait\"}}\n", "unknown_character"],
		["{\"type\":\"observe\",\"characters\":[\"ghost\"]}\n", "unknown_character"],
		["{\"type\":\"actions\",\"actions\":{\"character\":\"right\",\"character_2\":\"attack\"}}\n", "invalid_action"],
		["{\"type\":\"actions\",\"actions\":{\"character\":\"right\",\"character_2\":\"pick\"}}\n", "invalid_action"],
		["{\"type\":\"start\",\"world_state\":false}\n", "invalid_message"]]
	for pair: Array in cases:
		client.send_text(pair[0])
		var response := await client.read()
		check(response.type == "error" and response.code == pair[1] and server.protocol.pending == PackedStringArray(["character", "character_2"]) and server.protocol.kernel.waiting == server.protocol.pending and server.protocol.kernel.time == 0 and SimulationObservation.world_state(server.protocol.kernel) == baseline, "Rejected message preserves the entire pending batch: " + pair[1])
		if response.code == "invalid_action": check(response.character == "character_2" and response.action in ["attack", "pick"] and response.reason == ("not_listed" if response.action == "attack" else "unavailable"), "Invalid action identifies the actor, choice and stable reason")
	client.send_bytes(PackedByteArray([255, 10]))
	check((await client.read()).code == "malformed_json", "Invalid UTF-8 is rejected without an engine decoding error")
	client.send({"type": "observe", "characters": ["character", "character_3"]})
	var observed := await client.read()
	client.send({"type": "observe", "characters": ["character", "character_3"]})
	check((await client.read()) == observed and observed.agents[1].character == "character_3" and server.protocol.kernel.time == 0 and server.protocol.pending.size() == 2, "Observe includes non-formatInput roles and repeated queries neither consume events nor advance state")
	client.send_text("{\"type\":\"actions\",\"actions\":{\"character_2\":\"left\",\"character\":\"right\"}}\n{\"type\":\"observe\",\"characters\":[]}\n")
	check((await client.read()).code == "not_waiting", "A query pipelined after an accepted batch sees no outstanding request")
	request = await client.read()
	check(request.time == 60 and request.agents[1].observation.self.last_action == {"action": "left", "success": false, "reason": "blocked", "by": "character"} and request.agents[1].observation.self.facing == "left" and request.agents[1].elapsed == 60, "Same-time conflict consumes the full duration and reports blocked/by in the next observation instead of error")
	check(request.world.events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == "character_3") and not JSON.stringify(request.agents).contains("原文"), "World includes uncontrolled wait actions while role observations omit output signal text")
	check(initial_events + request.world.events == SimulationObservation.world_events(server.protocol.kernel, 0), "World request cursors deliver the complete chronological event stream once")
	client.send({"type": "observe", "characters": ["character_3"]})
	observed = await client.read()
	client.send({"type": "observe", "characters": ["character_3"]})
	check(observed == await client.read() and observed.agents[0].observation.events == [{"time": 60, "kind": "action", "action": "wait", "success": true}], "Observe with actual unconsumed events preserves the non-controlled role cursor")
	client.send({"type": "end"})
	check((await client.read()) == {"type": "ended", "episode": 1, "time": 60, "reason": "client"}, "End acknowledges exact episode/time/reason")
	for message in [{"type": "actions", "actions": {}}, {"type": "observe", "characters": []}, {"type": "start", "world_state": true}, {"type": "end"}]:
		client.send(message)
		check((await client.read()).code == "episode_ended", "Ended episodes reject active-round commands")
	client.send({"type": "reset"})
	request = await client.read()
	check(request.episode == 2 and request.time == 0 and request.world.state == baseline and request.agents[0].observation.self.last_action.is_empty(), "Reset restores the initial world and clears all action/cursor state")
	client.close()

func _before_start() -> void:
	var client := await _panel(_scene())
	var server := client.link()
	for message in [{"type": "actions", "actions": {}}, {"type": "observe", "characters": []}, {"type": "end"}, {"type": "reset"}]:
		client.send(message)
		check((await client.read()).code == "not_started", "Pre-start commands require start")
	for message in [{"type": "start"}, {"type": "start", "world_state": 1}]:
		client.send(message)
		check((await client.read()).code == "invalid_message", "Start requires a boolean world_state")
	client.send({"type": "close"})
	await client.pump()
	check(server.protocol.closed and not server.protocol.started and server.drained(), "Close is accepted before start without creating an episode")
	client.close()

func _elapsed() -> void:
	var client := await _panel(_scene([5, 2, 1]))
	client.send({"type": "start", "world_state": false})
	var request := await client.read()
	check(not request.world.has("state"), "world_state false omits the full world state")
	for expected: Array in [[12, "character", 12], [24, "character", 12], [30, "character_2", 30], [36, "character", 12]]:
		var choices := {}
		for agent: Dictionary in request.agents: choices[agent.character] = "wait"
		client.send({"type": "actions", "actions": choices})
		request = await client.read()
		check(request.time == expected[0] and request.agents.size() == 1 and request.agents[0].character == expected[1] and request.agents[0].elapsed == expected[2] and request.agents[0].observation.time == request.time and request.time * request.agents[0].observation.self.quota % 60 == 0, "Independent requests carry exact scene time and per-role elapsed: " + str(expected))
		check(request.agents[0].observation.events.filter(func(event: Dictionary) -> bool: return event.kind == "action").size() == 1, "Only that role's events since its own previous request are included")
	client.close()

func _trace(scene: Dictionary) -> Array[String]:
	var client := await _panel(scene)
	client.send({"type": "start", "world_state": true})
	var first := await client.read()
	var first_line := client.last_line
	var episodes: Array = []
	for episode in 2:
		var trace: Array[String] = [client.last_line.replace('"episode":2', '"episode":1')]
		var kinds := {}
		for choices in [{"character": "right", "character_2": "left"}, {"character": "left", "character_2": "wait"}, {"character": "pick", "character_2": "wait"}, {"character": "wait", "character_2": "wait"}]:
			client.send({"type": "actions", "actions": choices})
			var request := await client.read()
			trace.append(client.last_line.replace('"episode":2', '"episode":1'))
			for event: Dictionary in request.world.events: kinds[event.kind] = true
		check(["action", "enter", "exit", "rule", "open", "signal"].all(func(kind: String) -> bool: return kinds.has(kind)), "TCP world events cover every specified kind")
		episodes.append(trace)
		client.send({"type": "end"})
		await client.read()
		if episode == 0:
			client.send({"type": "reset"})
			var reset := await client.read()
			check(reset.episode == 2 and client.last_line.replace('"episode":2', '"episode":1') == first_line and reset.agents == first.agents, "Reset's first request is byte-identical apart from the episode number")
	check(episodes[0] == episodes[1], "Reset plus identical choices reproduces every request byte, normalizing only episode")
	client.send({"type": "close"})
	await client.pump()
	client.close()
	return client.records

func _priority() -> void:
	var scene := SceneExport.encode(SimulationFixture.create([Vector2i.ONE, Vector2i(3, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "action_priority", 2)
		tx.set_value("character_2", "action_priority", 1), [], ["formatInput", "formatInput"]))
	var client := await _panel(scene)
	check(client.hello.controlled == ["character_2", "character"], "Hello controlled order follows Priority rather than document order")
	client.send({"type": "start", "world_state": false})
	var request := await client.read()
	check(request.agents.map(func(agent: Dictionary) -> String: return agent.character) == ["character_2", "character"], "Request agents are Priority sorted")
	client.send({"type": "actions", "actions": {"character": "right", "character_2": "left"}})
	request = await client.read()
	check(request.agents[0].observation.self.position == [2, 1] and request.agents[1].observation.self.last_action.by == "character_2", "Priority determines conflicts independently of input key order")
	client.close()

func _documented_exchange() -> void:
	var doc := SimulationFixture.create([Vector2i.ZERO], func(tx: SceneTransaction) -> void:
		tx.set_value("grid", "columns", 2)
		tx.set_value("grid", "rows", 1)
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "awareness_range", 0)
		tx.set_value("character", "actions", [{"name": "wait", "quota": 1}]), [], ["formatInput"])
	var scene := SceneExport.encode(doc)
	scene.uid = "11111111-1111-4111-8111-111111111111"
	var protocol := SimulationProtocol.new(scene)
	var replies: Array[Dictionary] = [protocol.hello()]
	var text := FileAccess.get_file_as_string("res://docs/sim_protocol.md")
	var example: String = text.split("<!-- protocol-example -->")[1].split("```json\n")[1].split("```")[0]
	for line: String in example.strip_edges().split("\n"):
		var message: Dictionary = StrictJson.parse(line).value
		if message.type in ["start", "actions", "end", "reset", "close"]:
			replies.append_array(protocol.receive(line))
			replies.append_array(protocol.advance())
		else:
			check(not replies.is_empty() and SimulationProtocol.encode(replies.pop_front()) == line + "\n", "Published complete protocol example matches actual serialized bytes: " + message.type)
	check(replies.is_empty() and protocol.closed, "The documented complete exchange ends cleanly")

func _large_lines() -> void:
	var scene := SceneExport.encode(SimulationFixture.create([Vector2i.ONE], func(tx: SceneTransaction) -> void:
		var cells := {}
		for y in 16:
			for x in 16: cells[Vector2i(x, y)] = true
		var frames: Array = []
		for index in 100: frames.append({"ticks": 1, "cells": cells})
		for index in 8:
			var id := SimulationFixture.node(tx, &"camera")
			tx.set_value(id, "position", Vector2i(index, 0))
			tx.set_value(id, "name", "摄像头" + str(index))
			tx.set_value(id, "detection_action", frames), [], ["formatInput"]))
	var client := await _panel(scene)
	check(client.records[0].to_utf8_buffer().size() > 1000000 and client.hello.scene == scene, "A megabyte UTF-8 hello survives partial writes and fragmented reads before the link line")
	client.send({"type": "start", "world_state": false})
	check((await client.read()).agents.size() == 1, "Large initial transfer leaves the link usable for following requests")
	client.close()

func _same_turn_send() -> void:
	var client := await _panel(_scene())
	var server := client.link()
	client.pumping = false
	client.send({"type": "start", "world_state": false})
	while not server.poll(): await frames(1)
	await client.read()
	client.send({"type": "actions", "actions": {"character": "wait", "character_2": "wait"}})
	while not server.poll(): await frames(1)
	server.send(server.protocol.advance())
	var request := await client.read() # No link polling between send and panel receipt.
	check(request.type == "request" and request.time == 60 and server.drained(), "Host send flushes its computed request in the same turn without another link poll")
	check(not server.poll() and server.drained(), "Waiting for the next action batch reports idle with no queued output")
	client.close()

## The simulation dials out and handles nothing before the panel's link line; it never reconnects.
func _link_results() -> void:
	var free := TCPServer.new()
	assert(free.listen(0, "127.0.0.1") == OK)
	var closed_port := free.get_local_port()
	free.stop()
	var refused := SimulationLink.new(SimulationProtocol.new(_scene()), closed_port)
	var start := Time.get_ticks_msec()
	while not refused.ended() and Time.get_ticks_msec() - start < 3000:
		refused.poll()
		await frames(1)
	check(refused.state == SimulationLink.State.REFUSED and refused.reason.contains(str(closed_port)), "No panel on the simulation port is reported as refused with the port")
	var busy := SimulationPanelFixture.new(self, func(port: int) -> SimulationLink: return SimulationLink.new(SimulationProtocol.new(_scene()), port))
	await busy.accept("busy")
	for index in 5: await busy.pump()
	check(busy.link().state == SimulationLink.State.BUSY and busy.link().reason == "A simulation is already attached to the panel." and busy.hello.type == "hello", "A busy link line refuses the simulation with the panel's reason after its hello")
	busy.close()
	var early := SimulationPanelFixture.new(self, func(port: int) -> SimulationLink: return SimulationLink.new(SimulationProtocol.new(_scene()), port))
	start = Time.get_ticks_msec()
	while not early.listener.is_connection_available() and Time.get_ticks_msec() - start < 3000: await early.pump()
	early.stream = early.listener.take_connection()
	early.send({"type": "start", "world_state": false})
	for index in 5: await early.pump()
	check(early.link().state == SimulationLink.State.CLOSED and not early.link().protocol.started, "A v5 line before the link result is not handled; the link closes without starting")
	early.close()
	var dropped := await _panel(_scene())
	dropped.stream.disconnect_from_host()
	for index in 5: await dropped.pump()
	check(dropped.link().state == SimulationLink.State.CLOSED and dropped.link().reason == "The panel connection was closed.", "A panel that closes after acceptance ends the link; nothing reconnects or resends")
	dropped.close()

func _run() -> void:
	var control_protocol := SimulationProtocol.new(SceneExport.encode(JsonControlFixture.document()))
	var control_messages: Array[Dictionary] = [control_protocol.hello()]
	control_messages.append_array(control_protocol.receive('{"type":"start","world_state":true}'))
	control_protocol.receive('{"type":"actions","actions":{"character":"wait"}}')
	control_messages.append_array(control_protocol.advance())
	check(control_messages.back().world.events.any(func(event: Dictionary) -> bool: return event.kind == "signal" and event.fields[0].value == JsonControlFixture.text()), "Control-bearing output signal reaches real protocol world events")
	for message in control_messages:
		var decoded := StrictJson.parse(SimulationProtocol.encode(message))
		check(decoded.ok and decoded.value == message, "Protocol hello / request with controls parses without splitting or invalid escapes")
	await _link_results()
	await _same_turn_send()
	await _before_start()
	await _errors()
	await _elapsed()
	await _priority()
	_documented_exchange()
	await _large_lines()
	var scene := _scene()
	var first := await _trace(scene)
	var second := await _trace(scene)
	check(first == second, "Two fresh real TCP sessions with the same input produce byte-identical complete message transcripts")
	finish("Simulation protocol")
