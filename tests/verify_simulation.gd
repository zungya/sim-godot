extends VerifySuite

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"
func _init() -> void: call_deferred("_run")

func _document(positions: Array, quotas: Array = [], priorities: Array = [], cost := 1) -> SceneDocument:
	var doc := SceneDocument.create("Simulation", ASSET, Vector2i(100, 100), Vector2.ZERO, Vector2(50, 0), 50, 1, 10, 10)
	var tx := SceneTransaction.new(doc, "Runtime fixture")
	for index in positions.size():
		var actor := tx.add_node("dynamicEntity", &"character")
		tx.set_value(actor.id, "position", positions[index])
		if not quotas.is_empty(): tx.set_value(actor.id, "quota", quotas[index])
		if not priorities.is_empty(): tx.set_value(actor.id, "action_priority", priorities[index])
		var actions: Array = []
		for name in ["up", "down", "left", "right", "wait"]: actions.append({"name": name, "quota": cost})
		tx.set_value(actor.id, "actions", actions)
	check(tx.validate().is_empty(), "Runtime fixture passes the scene boundary")
	tx.commit().apply(doc)
	return doc

func _edit(doc: SceneDocument, build: Callable) -> void:
	var tx := SceneTransaction.new(doc, "Fixture edit")
	build.call(tx)
	check(tx.validate().is_empty(), "Runtime fixture edit passes the scene boundary")
	tx.commit().apply(doc)

func _intention(sim: Simulation, id: String, action: String) -> void:
	var positions: Array = []
	for actor in sim.actors: positions.append(sim.properties(actor).position)
	check(sim.submit(id, action), "Pending actor accepts configured action: " + action)
	var after: Array = []
	for actor in sim.actors: after.append(sim.properties(actor).position)
	check(positions == after, "Intention submission preserves the shared decision state")

func _time() -> void:
	for entry in [[0, "0"], [12, "1/5"], [20, "1/3"], [30, "1/2"], [40, "2/3"], [60, "1"], [70, "1 + 1/6"]]:
		check(Simulation.format_time(entry[0]) == entry[1], "Exact reduced time: " + entry[1])
	var doc := _document([Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3), Vector2i(4, 4), Vector2i(5, 5)], [1, 2, 3, 4, 5])
	var sim := Simulation.new(SceneExport.encode(doc))
	var requests := {}
	for id in sim.actors: requests[id] = [0]
	while sim.time < 360:
		for id in sim.waiting.duplicate(): check(sim.submit(id, "wait"), "Wait intention accepted on its own timeline")
		sim.advance_to(sim.next_time())
		for id in sim.waiting: requests[id].append(sim.time)
	for id in sim.actors:
		var q: int = sim.properties(id).quota
		var expected: Array = []
		for index in 6 * q + 1: expected.append(index * (60 / q))
		check(requests[id] == expected and sim.events(id).size() == 6 * q, "Quota %d requests at exact opportunities over six ticks" % q)
	var long := Simulation.new(SceneExport.encode(_document([Vector2i.ONE], [5], [], 100)))
	_intention(long, "character", "right")
	long.advance_to(1199)
	check(long.waiting.is_empty() and long.events("character").is_empty() and long.properties("character").position == Vector2i.ONE and long.properties("character").facing == "up", "Cost 100 remains pending through 99 opportunities and integer boundaries")
	long.advance_to(1200)
	check(long.time == 1200 and long.waiting == PackedStringArray(["character"]) and long.properties("character").position == Vector2i(2, 1), "Cost 100 applies on the 100th opportunity, then requests again")
	check(not long.submit("character", "pick") and not long.submit("missing", "wait"), "Unconfigured actions and unsolicited actors are rejected")
	_intention(long, "character", "wait")
	check(not long.submit("character", "left"), "An executing action cannot be cancelled or replaced")

func _collisions() -> void:
	for entry in [
		[[Vector2i(0, 1), Vector2i(2, 1)], [1, 2], ["right", "left"], [Vector2i(1, 1), Vector2i(2, 1)], [true, false]],
		[[Vector2i(0, 1), Vector2i(1, 1)], [1, 2], ["right", "left"], [Vector2i(0, 1), Vector2i(1, 1)], [false, false]],
		[[Vector2i(0, 1), Vector2i(1, 1)], [1, 2], ["right", "right"], [Vector2i(0, 1), Vector2i(2, 1)], [false, true]],
		[[Vector2i(0, 1), Vector2i(1, 1)], [2, 1], ["right", "right"], [Vector2i(1, 1), Vector2i(2, 1)], [true, true]]]:
		var sim := Simulation.new(SceneExport.encode(_document(entry[0], [], entry[1])))
		# Reverse submission order proves it does not decide the completion order.
		_intention(sim, "character_2", entry[2][1])
		_intention(sim, "character", entry[2][0])
		sim.advance_to(60)
		for index in 2:
			var id := "character" if index == 0 else "character_2"
			check(sim.properties(id).position == entry[3][index] and sim.properties(id).facing == entry[2][index] and sim.events(id)[0].success == entry[4][index], "Contest, swap and follow resolve in priority order, always turning")
	var doc := _document([Vector2i(1, 1)])
	_edit(doc, func(tx: SceneTransaction) -> void:
		for entry in [["wall_preset", Vector2i(2, 1)], ["entrance_preset", Vector2i(1, 2)], ["ground_preset", Vector2i(1, 0)]]:
			var terrain := tx.add_node("staticEntity", &"terrain")
			SceneOps.set_terrain_kind(tx, terrain.id, entry[0])
			tx.set_value(terrain.id, "cells", {entry[1]: true})
			tx.set_value(terrain.id, "visible", false)
		var camera := tx.add_node("dynamicEntity", &"camera")
		tx.set_value(camera.id, "position", Vector2i(1, 0))
		var object := tx.add_node("staticEntity", &"object")
		tx.set_value(object.id, "position", Vector2i(1, 0)))
	var sim := Simulation.new(SceneExport.encode(doc))
	for action in ["right", "down", "up", "left", "left"]:
		_intention(sim, "character", action)
		sim.advance_to(sim.time + 60)
	var records := sim.events("character")
	check(not records[0].success and records[0].message.contains("terrain") and not records[1].success, "Hidden wall and closed door still block simulation")
	check(records[2].success and records[3].success and not records[4].success and records[4].message == "越出网格" and sim.properties("character").position == Vector2i(0, 0) and sim.properties("character").facing == "left", "Ground, item and default camera allow passage; grid failure turns and consumes time")
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.set_value("character", "collision_layer", 1 << 31)
		tx.set_value("camera", "collision_layer", 1 << 31))
	sim = Simulation.new(SceneExport.encode(doc))
	_intention(sim, "character", "up")
	sim.advance_to(60)
	check(not sim.events("character")[0].success and sim.events("character")[0].message.contains("camera"), "Matching 32nd layer camera blocks")
	_edit(doc, func(tx: SceneTransaction) -> void: tx.set_value("character", "independent_occupy", false))
	sim = Simulation.new(SceneExport.encode(doc))
	_intention(sim, "character", "up")
	sim.advance_to(60)
	check(sim.events("character")[0].success, "Occupancy requires both independent flags, using the editor rule")

func _isolation() -> void:
	var doc := _document([Vector2i(1, 1), Vector2i(8, 8)], [3, 5])
	_edit(doc, func(tx: SceneTransaction) -> void:
		var terrain := tx.add_node("staticEntity", &"terrain")
		SceneOps.set_terrain_kind(tx, terrain.id, "wall_preset")
		tx.set_value(terrain.id, "cells", {Vector2i(3, 1): true}))
	var input := SceneExport.encode(doc)
	var before := NodeCodec.write(input)
	var snapshots: Array = []
	for run in 2:
		var sim := Simulation.new(input)
		check(is_same(sim.vision_cells("character"), sim.vision_cells("character")) and sim.vision_cells("character") == CharacterVision.cells(doc, "character"), "Editor and runtime share scalar vision geometry")
		for index in 30:
			for id in sim.waiting.duplicate(): sim.submit(id, "right" if id == "character" else "up")
			sim.advance_to(sim.next_time())
		var props := sim.properties("character")
		check(sim.vision_cells("character") == CharacterVision.compute(sim.size, props.position, props.facing, props.vision_range, props.vision_angle, props.awareness_range, {Vector2i(3, 1): true}), "Runtime FOV follows completed position, facing and terrain occlusion")
		snapshots.append([sim.time, sim.nodes.duplicate(true), sim.events("character"), sim.events("character_2")])
		var own := sim.events("character")
		own.clear()
		check(not sim.events("character").is_empty() and sim.events("character")[0].action == "right" and sim.events("character_2")[0].action == "up", "Event histories are actor-specific and cannot be mutated through reads")
	check(snapshots[0] == snapshots[1] and NodeCodec.write(input) == before and SceneExport.text(doc) == before, "Repeated input yields identical runtime states/events without changing export input or document")
	for type in [&"camera", &"detection"]:
		check(not NodeTypes.has_prop(type, "detect_event_trigger"), "Old detection reference removed")
		for entry in [["enemy_enter_event_trigger", "敌人进入时 eventTrigger"], ["enemy_exit_event_trigger", "敌人离开时 eventTrigger"]]:
			var spec := NodeTypes.spec(type, entry[0])
			check(spec.label == entry[1] and spec.targets == PackedStringArray(["eventTrigger"]) and spec.default == "" and spec.sim and spec.group == ("detectionAction" if type == &"camera" else ""), "Enter/exit references carry exact metadata and defaults")
	for removed in ["can_be_destroyed", "destroy_quota_cost", "destroy_event_trigger"]: check(not NodeTypes.has_prop(&"character", removed), "Character destruction property removed: " + removed)
	var invalid := NodeCodec.encode(doc.node("character"))
	invalid.properties.destroy_quota_cost = 1
	check(NodeCodec.parse_node(NodeCodec.write(invalid)).diagnostics[0].code == "UNKNOWN_PROPERTY", "Removed character property is rejected")
	var action_spec := NodeTypes.spec(&"character", "actions")
	check(action_spec.decode([{"name": "jump", "quota": 1}, {"name": "wait", "quota": 1}]) is PropertySpec.DecodeError, "Jump refuses a local cost")

func _controllers() -> void:
	var doc := _document([Vector2i.ONE, Vector2i(2, 2), Vector2i(3, 3)], [1, 3, 5])
	_edit(doc, func(tx: SceneTransaction) -> void:
		for entry in [["character", "patrolNpc"], ["character_2", "formatInput"], ["character_3", "algorithm"]]: tx.set_value(entry[0], "controller", entry[1]))
	var sim := Simulation.new(SceneExport.encode(doc))
	sim.advance_to(180)
	check(sim.waiting.is_empty() and sim.events("character").size() == 3 and sim.events("character_2").size() == 9 and sim.events("character_3").size() == 15 and sim.properties("character").position == Vector2i.ONE, "All deferred controllers wait at their own opportunities without UI requests")
	_edit(doc, func(tx: SceneTransaction) -> void: tx.set_value("character_2", "controller", "algorithm"))
	var session := SimulationSession.new(SceneExport.encode(doc))
	session.advance(0.25)
	check(session.kernel.time == 60, "Wall-clock pacing advances four ticks per second")
	session.paused = true
	session.advance(100)
	check(session.kernel.time == 60 and not session.submit("wait"), "Paused state rejects both time and intentions")
	session.paused = false
	session.advance(0.25)
	check(session.kernel.time == 120, "Resume does not catch up paused elapsed time")

func _run() -> void:
	_time()
	_collisions()
	_isolation()
	_controllers()
	finish("Simulation")
