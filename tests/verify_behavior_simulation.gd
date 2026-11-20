extends VerifySuite

func _init() -> void: call_deferred("_run")

func _scene(tree: Dictionary, build: Callable = Callable()) -> Dictionary:
	return SceneExport.encode(SimulationFixture.create([Vector2i(1, 1), Vector2i(3, 1), Vector2i(15, 15)], func(tx: SceneTransaction) -> void:
		tx.set_value("behaviorTree", "root", tree)
		if build.is_valid(): build.call(tx), [], ["behaviorTree", "behaviorTree", "formatInput"]))

func _simultaneous() -> void:
	var scene := _scene({"type": "move_to", "target": "cell", "cell": Vector2i(2, 1)})
	var original := SimulationProtocol.encode(scene)
	var first := Simulation.new(scene, ["formatInput"])
	check(first.waiting == PackedStringArray(["character_3"]), "Behavior roles submit automatically even while another controller waits at tick zero")
	SimulationFixture.act(first, {})
	check(first.time == 60 and first.properties("character").position == Vector2i(2, 1) and first.properties("character_2").position == Vector2i(3, 1) and first.last_action("character_2").reason == "blocked" and first.properties("character_2").facing == "left", "Simultaneous behavior movement settles by Priority; blocked target movement still turns and consumes time")
	check(first.world_events.filter(func(event: Dictionary) -> bool: return event.kind == "action").map(func(event: Dictionary) -> String: return event.action) == ["right", "left", "wait"], "All behavior choices precede intentions and preserve same-time completion order")
	var second := Simulation.new(scene, ["behaviorTree"])
	check("character" not in second.waiting and "character_2" not in second.waiting, "Host input lists cannot take ownership of behavior controllers")
	second = Simulation.new(scene, ["formatInput"])
	SimulationFixture.act(second, {})
	check(SimulationProtocol.encode({"events": first.world_events}) == SimulationProtocol.encode({"events": second.world_events}) and SimulationProtocol.encode(scene) == original, "Fresh behavior worlds produce identical events and never mutate the exported source")
	scene = _scene({"type": "act", "action": "destroy"}, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "facing", "right")
		tx.set_value("character_2", "facing", "left")
		var target := SimulationFixture.node(tx, &"object")
		tx.set_value(target, "position", Vector2i(2, 1))
		tx.set_value(target, "can_be_destroyed", true)
		tx.set_value(target, "destroy_quota_cost", 1))
	first = Simulation.new(scene, ["formatInput"])
	SimulationFixture.act(first, {})
	check(first.last_action("character").success and first.last_action("character_2").reason == "target_missing" and first.last_action("character_2").target == "object", "Both behavior actors lock an available target from the same world before either action settles")
	scene = _scene({"type": "move_to", "target": "cell", "cell": Vector2i(8, 1)}, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "quota", 5)
		tx.set_value("character", "actions", [{"name": "right", "quota": 3}, {"name": "wait", "quota": 1}])
		tx.set_value("character_2", "position", Vector2i(12, 12)))
	first = Simulation.new(scene, ["formatInput"])
	SimulationFixture.act(first, {})
	check(first.properties("character").position == Vector2i(2, 1) and first.last_action("character").time == 36, "Behavior movement uses the same action quota cost and actor Quota scheduling as external actions")

func _hidden_enemy(level: String) -> Simulation:
	var doc := SimulationFixture.create([Vector2i(1, 1), Vector2i(6, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "observation_level", level)
		tx.set_value("character", "vision_range", 8)
		tx.set_value("character", "vision_angle", 360)
		tx.set_value("character", "awareness_range", 0)
		tx.set_value("character_2", "faction", "blue")
		SimulationFixture.terrain(tx, "wall_preset", {Vector2i(3, 0): true, Vector2i(3, 1): true, Vector2i(3, 2): true, Vector2i(3, 3): true}), [], ["behaviorTree", "directInput"])
	return Simulation.new(SceneExport.encode(doc))

func _knowledge(level: String, door := false) -> Simulation:
	var doc := SimulationFixture.create([Vector2i(1, 1), Vector2i(15, 15)], func(tx: SceneTransaction) -> void:
		tx.set_value("behaviorTree", "root", {"type": "move_to", "target": "cell", "cell": Vector2i(5, 1)})
		tx.set_value("character", "observation_level", level)
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "vision_range", 1)
		tx.set_value("character", "awareness_range", 0)
		var terrain := SimulationFixture.terrain(tx, "entrance_preset" if door else "wall_preset", {Vector2i(3, 1): true})
		if door:
			var event := {"type": "open", "terrain": terrain}
			var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
			tx.set_value(timer, "actions", [event]), [], ["behaviorTree", "directInput"])
	return Simulation.new(SceneExport.encode(doc))

func _perception() -> void:
	for level in ["local", "map", "global"]:
		var kernel := _hidden_enemy(level)
		check(SimulationObservation.encode(kernel, "character").seen.characters.is_empty(), "The wall hides the enemy from ordinary vision: " + level)
		SimulationFixture.act(kernel, {})
		check((kernel.properties("character").position != Vector2i(1, 1)) == (level == "global"), "Only global patrol guards chase an enemy behind the wall: " + level)
	var local := _knowledge("local")
	var map := _knowledge("map")
	SimulationFixture.act(local, {})
	SimulationFixture.act(map, {})
	check(local.properties("character").position == Vector2i(2, 1) and map.properties("character").position == Vector2i(1, 0), "Local initially plans through unknown space while map immediately avoids the unseen wall")
	SimulationFixture.act(local, {})
	check(local.properties("character").position == Vector2i(2, 0), "Local replans around the wall as soon as its next observation reveals it")
	var global := _knowledge("global", true)
	map = _knowledge("map", true)
	for index in 2:
		SimulationFixture.act(global, {})
		SimulationFixture.act(map, {})
	check(global.properties("character").position == Vector2i(1, 1) and map.properties("character").position == Vector2i(2, 0) and not global.vision_cells("character").has(Vector2i(3, 1)), "Only global immediately changes its path after an unseen timer opens a door")
	for type in [&"character", &"camera"]:
		var scene := _scene({"type": "move_to", "target": "cell", "cell": Vector2i(5, 1)}, func(tx: SceneTransaction) -> void:
			tx.set_value("character", "observation_level", "global")
			tx.set_value("character_2", "position", Vector2i(2, 1) if type == &"character" else Vector2i(12, 12))
			if type == &"camera":
				var camera := SimulationFixture.node(tx, type)
				tx.set_value(camera, "position", Vector2i(2, 1))
				tx.set_value(camera, "collision_layer", 2))
		var kernel := Simulation.new(scene, ["formatInput"])
		SimulationFixture.act(kernel, {})
		check(kernel.properties("character").position == Vector2i(1, 0), "Sensed blocked occupants influence behavior navigation: " + String(type))

func _protocol() -> void:
	var scene := _scene({"type": "selector", "children": [{"type": "cooldown", "ticks": 3, "children": [{"type": "act", "action": "up"}]}, {"type": "patrol"}]}, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "route", [{"cell": Vector2i(1, 1), "wait": 1}, {"cell": Vector2i(5, 3), "wait": 0}])
		tx.set_value("character_2", "route", [{"cell": Vector2i(3, 1), "wait": 0}, {"cell": Vector2i(8, 1), "wait": 0}])
		tx.set_value("character_2", "route_mode", "pingpong"))
	var reference: Array[String] = []
	for editor in [false, true]:
		var protocol := SimulationProtocol.new(scene, editor)
		var first: Array[String] = []
		var request: Dictionary = protocol.receive('{"type":"start","world_state":true}')[0]
		for index in 12:
			first.append(SimulationProtocol.encode(request))
			protocol.receive('{"type":"actions","actions":{"character_3":"wait"}}')
			request = protocol.advance()[0]
		check(request.world.events.any(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == "character" and event.action != "wait"), "Behavior actions enter the world's event stream in either host mode: " + str(editor))
		var observed := protocol.receive('{"type":"observe","characters":["character"]}')[0]
		check(observed == protocol.receive('{"type":"observe","characters":["character"]}')[0] and not observed.agents[0].observation.events.is_empty(), "Observe has a cursor independent from behavior decisions and remains pure")
		request = protocol.receive('{"type":"reset"}')[0]
		var reset: Array[String] = []
		for index in 12:
			request.episode = 1
			reset.append(SimulationProtocol.encode(request))
			protocol.receive('{"type":"actions","actions":{"character_3":"wait"}}')
			request = protocol.advance()[0]
		check(reset == first, "Reset rebuilds sequence, act, cooldown, patrol and memory state, yielding identical messages")
		if reference.is_empty(): reference = first
		else: check(reference == first, "Editor and CLI protocol kernels emit byte-identical deterministic behavior records")

func _wander_trace(protocol: SimulationProtocol) -> Array:
	var trace: Array = []
	for index in 20:
		protocol.receive('{"type":"actions","actions":{"character_3":"wait"}}')
		var request: Dictionary = protocol.advance()[0]
		trace.append(request.world.events.filter(func(event: Dictionary) -> bool: return event.kind == "action" and event.actor == "character"))
	return trace

func _wander_episodes() -> void:
	var scene := _scene({"type": "wander"}, func(tx: SceneTransaction) -> void:
		var area := SimulationFixture.node(tx, &"area")
		var cells := {}
		for y in range(4):
			for x in range(4): cells[Vector2i(x, y)] = true
		tx.set_value(area, "cells", cells)
		tx.set_value("character", "wander_area", area)
		tx.set_value("character", "wander_inertia", 65))
	for editor in [false, true]:
		var session := SimulationProtocol.new(scene, editor)
		for value in ['-1', '2147483648', '1.0', 'true', 'null', '"2"']:
			var rejected := session.receive('{"type":"start","world_state":true,"seed":%s}' % value)
			check(rejected[0].code == "invalid_message" and rejected[0].field == "seed" and session.episode == 0, "Invalid start seed diagnoses seed and preserves session")
		session.receive('{"type":"start","world_state":true,"seed":2147483647}')
		var trace := _wander_trace(session)
		var reset := session.receive('{"type":"reset","seed":-1}')
		check(reset[0].field == "seed" and session.episode == 1, "Invalid reset cannot replace the active episode")
		session.receive('{"type":"reset","seed":2147483647}')
		check(_wander_trace(session) == trace, "Same explicit seed restores every wander action")
		session.receive('{"type":"reset","seed":0}')
		check(_wander_trace(session) != trace, "Different explicit seed changes the wander trajectory")
		var request := session.receive('{"type":"reset"}')[0]
		var default_trace := _wander_trace(session)
		session.receive('{"type":"reset","seed":%d}' % request.episode)
		check(_wander_trace(session) == default_trace, "Omitted seed uses the new episode number")

func _faction_chase() -> void:
	for source in ["camera", "detection", "character"]:
		for enabled in [false, true]:
			var doc := SimulationFixture.create([Vector2i(1, 1), Vector2i(6, 1), Vector2i(6, 0)], func(tx: SceneTransaction) -> void:
				tx.set_value("character", "faction_sharing", enabled)
				tx.set_value("character", "vision_range", 1)
				tx.set_value("character", "awareness_range", 0)
				tx.set_value("character_2", "faction", "blue")
				tx.set_value("character_3", "faction", "red" if source == "character" else "blue")
				tx.set_value("character_3", "facing", "down")
				tx.set_value("behaviorTree", "root", {"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "chase"}]})
				if source == "character": return
				var detector := SimulationFixture.node(tx, StringName(source))
				tx.set_value(detector, "faction", "red")
				var cells := {Vector2i(6, 1): true}
				if source == "camera":
					tx.set_value(detector, "position", Vector2i(10, 10))
					tx.set_value(detector, "detection_action", [{"ticks": 1, "cells": cells}, {"ticks": 2, "cells": {}}])
				else:
					tx.set_value(detector, "cells", cells), [], ["behaviorTree", "formatInput", "formatInput"])
			var kernel := Simulation.new(SceneExport.encode(doc), ["formatInput"])
			check(SimulationObservation.encode(kernel, "character").seen.characters.is_empty(), "Guard has no personal enemy sight: %s / %s" % [source, enabled])
			SimulationFixture.act(kernel, {})
			var expected := "right" if enabled else "wait"
			check(kernel.last_action("character").action == expected, "Guard chases only with sharing enabled: %s / %s" % [source, enabled])
			var memory: Dictionary = kernel.behavior_state("character").memory
			check(memory == ({"last_enemy": Vector2i(6, 1)} if enabled else {}), "Guard remembers the enemy reported by %s / %s" % [source, enabled])

func _run() -> void:
	_faction_chase()
	_simultaneous()
	_perception()
	_protocol()
	_wander_episodes()
	finish("Behavior simulation")
