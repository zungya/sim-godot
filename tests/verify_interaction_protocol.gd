extends VerifySuite

func _init() -> void: call_deferred("_run")

func _scene(count := 3) -> Dictionary:
	return SceneExport.encode(InteractionFixture.create("fps", [Vector2i.ONE, Vector2i(2, 1), Vector2i(3, 1)].slice(0, count), func(tx: SceneTransaction) -> void:
		tx.set_value("character", "observation_level", "global"), {"fps_health": 1}, ["formatInput", "formatInput", "formatInput"].slice(0, count)))

func _deterministic(scene: Dictionary) -> String:
	var protocol := SimulationProtocol.new(scene)
	var records := SimulationProtocol.encode(protocol.hello())
	var request: Dictionary = protocol.receive('{"type":"start","world_state":true}')[0]
	records += SimulationProtocol.encode(request)
	check(request.agents[0].observation.self.keys() == ["id", "faction", "position", "facing", "quota", "health", "carried", "last_action"] and request.agents[0].observation.seen.characters[0].keys() == ["id", "faction", "position", "facing", "health", "blocked"] and request.agents[0].observation.global.characters[0].keys() == ["id", "faction", "position", "facing", "carried", "health", "blocked"] and request.world.state.characters[0].keys() == ["id", "exists", "position", "facing", "carried", "health"], "v5 health and existence fields have exact positions in self/seen/global/world projections")
	check(protocol.receive('{"type":"actions","actions":{"character":"attack","character_2":"wait","character_3":"wait"}}').is_empty(), "Rule attack is accepted by the same atomic protocol action path")
	request = protocol.advance()[0]
	records += SimulationProtocol.encode(request)
	check(request.time == 60 and request.agents.map(func(agent: Dictionary) -> String: return agent.character) == ["character", "character_3"] and not request.world.state.characters[1].exists and request.world.state.characters[1].health == 0, "Eliminated identities remain in world state but leave future request batches")
	var errors := protocol.receive('{"type":"observe","characters":["character_2"]}')
	check(errors[0].code == "eliminated" and errors[0].character == "character_2", "Observing an eliminated character returns its dedicated error and id")
	var before := SimulationObservation.world_state(protocol.kernel)
	var first := protocol.receive('{"type":"observe","characters":["character"]}')[0]
	var second := protocol.receive('{"type":"observe","characters":["character"]}')[0]
	check(SimulationProtocol.encode(first) == SimulationProtocol.encode(second) and SimulationObservation.world_state(protocol.kernel) == before and first.agents[0].observation.events.all(func(row: Dictionary) -> bool: return row.kind in ["action", "enter", "exit"]), "Observe remains pure and does not expose world rule events to actor event streams")
	check(protocol.receive('{"type":"actions","actions":{"character":"attack","character_3":"attack"}}').is_empty(), "Surviving roles can mutually attack on the next request")
	var ended: Dictionary = protocol.advance()[0]
	records += SimulationProtocol.encode(ended)
	check(ended.keys() == ["type", "episode", "time", "reason", "world"] and ended.reason == "eliminated" and ended.time == 120 and ended.world.keys() == ["events", "state"] and ended.world.state.characters.all(func(actor: Dictionary) -> bool: return not actor.exists and actor.health == 0), "The final time boundary automatically ends once all original formatInput roles are eliminated")
	check(ended.world.events.map(func(row: Dictionary) -> String: return row.kind) == ["action", "action", "eliminated", "eliminated"] and ended.world.events.all(func(row: Dictionary) -> bool: return row.time == 120) and protocol.advance().is_empty(), "Terminal world contains exactly the events since the last request with no replay or later time advance")
	for message in ['{"type":"observe","characters":["character"]}', '{"type":"actions","actions":{}}', '{"type":"end"}']:
		check(protocol.receive(message)[0].code == "episode_ended", "An automatically ended episode accepts only reset or close: " + message)
	request = protocol.receive('{"type":"reset"}')[0]
	check(request.episode == 2 and request.time == 0 and request.agents.size() == 3 and request.world.state.characters.all(func(actor: Dictionary) -> bool: return actor.exists and actor.health == 1), "Reset reconstructs all actor health/existence and cursors")
	return records

func _minimal() -> void:
	var protocol := SimulationProtocol.new(_scene(2))
	var request: Dictionary = protocol.receive('{"type":"start","world_state":false}')[0]
	protocol.receive('{"type":"actions","actions":{"character":"attack","character_2":"attack"}}')
	var ended: Dictionary = protocol.advance()[0]
	check(ended.reason == "eliminated" and ended.world.keys() == ["events"] and not request.world.has("state"), "world_state=false also applies to the automatic terminal world")
	var doc := InteractionFixture.create("capture", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void: BehaviorFixture.assign(tx, "character"), {}, ["directInput", "formatInput"])
	protocol = SimulationProtocol.new(SceneExport.encode(doc))
	protocol.receive('{"type":"start","world_state":true}')
	protocol.receive('{"type":"actions","actions":{"character_2":"wait"}}')
	ended = protocol.advance()[0]
	check(ended.reason == "eliminated" and ended.time == 60 and ended.world.events.map(func(row: Dictionary) -> String: return row.kind) == ["action", "eliminated"] and protocol.kernel.exists("character"), "Capture ends at the last external elimination while an autonomous catcher survives, before new requests")
	for rule in ["none", "capture"]:
		var scene := SceneExport.encode(InteractionFixture.create(rule, [Vector2i.ONE, Vector2i(2, 1)], func(_tx: SceneTransaction) -> void: pass, {}, ["formatInput", "formatInput"]))
		protocol = SimulationProtocol.new(scene)
		request = protocol.receive('{"type":"start","world_state":true}')[0]
		check(not request.agents[0].observation.self.has("health") and not request.agents[0].observation.seen.characters[0].has("health") and request.world.state.characters[0].keys() == ["id", "exists", "position", "facing", "carried"] and request.agents[0].observation.actions.size() == 8, "Non-fps observations retain the original action/observation shape plus world exists: " + rule)
		check(protocol.receive('{"type":"actions","actions":{"character":"attack","character_2":"wait"}}')[0].reason == "not_listed" and protocol.kernel.time == 0 and protocol.pending.size() == 2, "Unavailable rule action refuses the entire external batch outside fps: " + rule)
	var hidden := SimulationProtocol.new(SceneExport.encode(InteractionFixture.create("fps", [Vector2i.ONE, Vector2i(10, 10)], func(tx: SceneTransaction) -> void: tx.set_value("character", "vision_range", 1), {}, ["formatInput", "formatInput"])))
	request = hidden.receive('{"type":"start","world_state":false}')[0]
	check(request.agents[0].observation.actions.back() == {"name": "attack", "cost": 1, "enabled": false, "reason": "no_target"} and hidden.receive('{"type":"actions","actions":{"character":"attack","character_2":"wait"}}')[0].reason == "unavailable" and hidden.kernel.waiting.size() == 2, "Attack remains listed with no_target/cost while protocol submission atomically rejects an unavailable action")

func _tcp() -> void:
	var scene := _scene(2)
	var client := SimulationPanelFixture.new(self, func(port: int) -> SimulationLink: return SimulationLink.new(SimulationProtocol.new(scene), port))
	var hello := await client.accept()
	var server := client.link()
	check(server.accepted(), "Rule protocol attaches to a real loopback panel link")
	check(hello.version == 5 and hello.scene.rule == {"type": "fps", "health": 1, "attack_quota": 1, "attack_damage": 1}, "TCP hello carries protocol v5 and the selected public rule settings")
	client.send({"type": "start", "world_state": true})
	await client.read()
	client.send({"type": "actions", "actions": {"character": "attack", "character_2": "attack"}})
	var ended := await client.read()
	check(ended.reason == "eliminated" and ended.world.state.characters.all(func(actor: Dictionary) -> bool: return not actor.exists), "Real TCP sends terminal elimination/state without hanging when all controlled actors disappear")
	client.send({"type": "reset"})
	check((await client.read()).episode == 2 and not server.protocol.ended, "TCP accepts reset after automatic end")
	client.send({"type": "close"})
	check((await client.read()).reason == "client", "TCP close still sends the active episode's ended reply")
	client.close()

func _run() -> void:
	var scene := _scene()
	var first := _deterministic(scene)
	check(first == _deterministic(scene), "Same fps scene and actions produce byte-identical v5 messages through automatic end")
	_minimal()
	await _tcp()
	finish("Interaction protocol")
