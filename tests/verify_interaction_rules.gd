extends VerifySuite

func _init() -> void: call_deferred("_run")

func _noop(_tx: SceneTransaction) -> void: pass

func _kernel(rule: String, positions: Array, build := _noop, settings: Dictionary = {}) -> Simulation:
	return Simulation.new(SceneExport.encode(InteractionFixture.create(rule, positions, build, settings)))

func _capture() -> void:
	for catcher in ["red", "blue"]:
		for initiator in ["character", "character_2"]:
			for blocked in [true, false]:
				var kernel := _kernel("capture", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
					tx.set_value("character", "independent_occupy", blocked)
					tx.set_value("character_2", "independent_occupy", blocked), {"capture_catcher": catcher})
				var escape := "character_2" if catcher == "red" else "character"
				var source := "character" if catcher == "red" else "character_2"
				InteractionFixture.act(kernel, {initiator: "right" if initiator == "character" else "left"}, 60)
				var event: Dictionary = InteractionFixture.events(kernel, "eliminated")[0]
				check(not kernel.exists(escape) and kernel.exists(source) and event == {"time": 60, "kind": "eliminated", "actor": escape, "by": source, "cause": "capture"}, "Capture supports both catcher factions, either initiator and blocked/successful motion: %s/%s/%s" % [catcher, initiator, blocked])
				check(kernel.last_action(initiator).success == (not blocked) and kernel.available_actions(escape).is_empty() and kernel.vision_cells(escape).is_empty(), "Elimination removes decisions and vision without changing the collision action result")
	for blocked in [true, false]:
		var kernel := _kernel("capture", [Vector2i.ONE, Vector2i(3, 1)], func(tx: SceneTransaction) -> void:
			for id in ["character", "character_2"]: tx.set_value(id, "independent_occupy", blocked)
			var jump := SimulationFixture.node(tx, &"jump")
			tx.set_value(jump, "start", Vector2i.ONE)
			tx.set_value(jump, "end", Vector2i(3, 1))
			tx.set_value(jump, "quota_cost", 1))
		InteractionFixture.act(kernel, {"character": "jump"}, 60)
		check(not kernel.exists("character_2") and kernel.last_action("character").success == (not blocked), "Jump collision captures whether its destination was blocked: " + str(blocked))
	var many := _kernel("capture", [Vector2i.ONE, Vector2i(2, 1), Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
		for id in ["character_2", "character_3"]: tx.set_value(id, "independent_occupy", false)
		tx.set_value("character_2", "action_priority", 3)
		tx.set_value("character_3", "action_priority", 2))
	InteractionFixture.act(many, {"character": "right", "character_2": "down", "character_3": "up"}, 60)
	check(InteractionFixture.events(many, "eliminated").map(func(row: Dictionary) -> String: return row.actor) == ["character_2", "character_3"] and many.properties("character_2").position == Vector2i(2, 1) and many.properties("character_3").position == Vector2i(2, 1) and InteractionFixture.events(many, "action").size() == 1, "Multiple escapes are removed in document order and their same-time pending moves never complete")
	var same := _kernel("capture", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void: tx.set_value("character_2", "faction", "red"))
	InteractionFixture.act(same, {"character": "right"}, 60)
	check(InteractionFixture.events(same, "eliminated").is_empty(), "Allied collision does not capture")
	var edge := _kernel("capture", [Vector2i.ZERO, Vector2i(2, 1)])
	InteractionFixture.act(edge, {"character": "up"}, 60)
	check(edge.last_action("character").reason == "out_of_grid" and InteractionFixture.events(edge, "eliminated").is_empty(), "An out-of-grid destination never captures")
	var overlap := _kernel("capture", [Vector2i.ONE, Vector2i.ONE], func(tx: SceneTransaction) -> void:
		for id in ["character", "character_2"]: tx.set_value(id, "independent_occupy", false))
	check(InteractionFixture.events(overlap, "eliminated").is_empty(), "Initial overlap does not capture")
	InteractionFixture.act(overlap, {}, 60)
	check(InteractionFixture.events(overlap, "eliminated").is_empty(), "Waiting while overlapped does not capture")
	var catchers := _kernel("capture", [Vector2i.ONE, Vector2i(2, 1), Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "faction", "blue")
		for id in ["character_2", "character_3"]:
			tx.set_value(id, "independent_occupy", false)
			tx.set_value(id, "faction", "red")
		tx.set_value("character_2", "action_priority", 3)
		tx.set_value("character_3", "action_priority", 2))
	InteractionFixture.act(catchers, {"character": "right"}, 60)
	check(InteractionFixture.events(catchers, "eliminated")[0].by == "character_2", "An escape colliding with several catchers uses the first in document order")

func _fps() -> void:
	var tied := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1), Vector2i(1, 2)], func(tx: SceneTransaction) -> void:
		tx.set_value("character_2", "action_priority", 3)
		tx.set_value("character_3", "action_priority", 2))
	var action: Dictionary = tied.available_actions("character").back()
	check(action.name == "attack" and action.cost == 1 and action.enabled and action.target.id == "character_2", "Attack appends after all standard actions and breaks nearest-enemy ties by document order")
	InteractionFixture.act(tied, {"character": "attack"}, 60)
	check(InteractionFixture.health(tied, "character_2") == 3 and InteractionFixture.health(tied, "character_3") == 4 and InteractionFixture.events(tied, "action")[0].target == "character_2", "Default attack deals one health to the locked enemy")
	for level in ["local", "map", "global"]:
		var unseen := _kernel("fps", [Vector2i(1, 2), Vector2i(3, 2)], func(tx: SceneTransaction) -> void:
			tx.set_value("character", "observation_level", level)
			SimulationFixture.terrain(tx, "wall_preset", {Vector2i(2, 1): true, Vector2i(2, 2): true, Vector2i(2, 3): true}))
		var attack: Dictionary = unseen.available_actions("character").back()
		check(not attack.enabled and attack.reason_code == "no_target" and attack.cost == 1 and not unseen.submit("character", "attack"), "Attack obeys physical sight even with broader map knowledge: " + level)
	var ally := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void: tx.set_value("character_2", "faction", "red"))
	check(not ally.available_actions("character").back().enabled, "Allies do not make attack available")
	var range := _kernel("fps", [Vector2i.ONE, Vector2i(5, 1)], func(tx: SceneTransaction) -> void: tx.set_value("character", "vision_range", 2))
	check(not range.available_actions("character").back().enabled, "Enemies outside visible_cells cannot be attacked")
	var locked := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1), Vector2i(1, 3)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "quota", 2)
		tx.set_value("character", "vision_range", 2)
		var jump := SimulationFixture.node(tx, &"jump")
		tx.set_value(jump, "start", Vector2i(2, 1))
		tx.set_value(jump, "end", Vector2i(10, 10))
		tx.set_value(jump, "quota_cost", 1), {"fps_health": 5, "fps_attack_quota": 3, "fps_attack_damage": 3})
	InteractionFixture.act(locked, {"character": "attack", "character_2": "jump"}, 60)
	check(locked.time == 60 and locked.properties("character_2").position == Vector2i(10, 10) and InteractionFixture.health(locked, "character_2") == 5, "A custom-cost attack remains pending while its locked target jumps away")
	InteractionFixture.act(locked, {}, 90)
	check(locked.time == 90 and InteractionFixture.health(locked, "character_2") == 2 and InteractionFixture.health(locked, "character_3") == 5 and locked.last_action("character").success and InteractionFixture.events(locked, "action").back().target == "character_2", "Fractional Quota timing and custom damage apply to the original target without rechecking visibility or range")
	var mutual := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "action_priority", 2)
		tx.set_value("character_2", "action_priority", 1), {"fps_health": 1})
	InteractionFixture.act(mutual, {"character": "attack", "character_2": "attack"}, 60)
	check(not mutual.exists("character") and not mutual.exists("character_2") and InteractionFixture.events(mutual, "action").all(func(row: Dictionary) -> bool: return row.success), "Same-time lethal attacks both succeed before elimination")
	check(InteractionFixture.events(mutual, "eliminated") == [{"time": 60, "kind": "eliminated", "actor": "character_2", "by": "character", "cause": "health"}, {"time": 60, "kind": "eliminated", "actor": "character", "by": "character_2", "cause": "health"}], "FPS elimination waits until the time boundary and follows Priority order")
	check(not mutual.external_eliminated() and mutual.waiting.is_empty(), "A scene without formatInput roles never ends automatically")
	var zero := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1), Vector2i(4, 1)], func(tx: SceneTransaction) -> void: tx.set_value("character_3", "faction", "red"), {"fps_health": 1, "fps_attack_damage": 3})
	InteractionFixture.act(zero, {"character": "attack", "character_2": "right", "character_3": "attack"}, 60)
	check(zero.properties("character_2").position == Vector2i(3, 1) and zero.last_action("character_2").success and zero.last_action("character_3").success and InteractionFixture.health(zero, "character_2") == 0 and InteractionFixture.events(zero, "eliminated")[0].by == "character", "A zero-health actor still moves and can be hit again at the same time; damage floors at zero and preserves the first lethal attacker")
	var missing := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1), Vector2i(2, 2)], func(tx: SceneTransaction) -> void:
		tx.set_value("character_3", "faction", "red")
		tx.set_value("character_3", "quota", 5)
		tx.set_value("character_3", "actions", [{"name": "wait", "quota": 4}]), {"fps_health": 1})
	InteractionFixture.act(missing, {"character": "attack", "character_3": "attack"}, 12)
	check(not missing.exists("character_2") and missing.time == 12, "An earlier fractional attack can eliminate another attack's locked target")
	InteractionFixture.act(missing, {}, 60)
	check(SimulationObservation.action_result(missing.last_action("character")) == {"action": "attack", "success": false, "reason": "target_missing", "target": "character_2"} and not missing.available_actions("character").back().enabled, "A target eliminated at an earlier time causes target_missing and no longer makes attack available")

func _drops() -> void:
	var doc := InteractionFixture.create("capture", [Vector2i.ONE, Vector2i(2, 1), Vector2i(4, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character_3", "faction", "red")
		var pickup := SimulationFixture.logic(tx, [], [SimulationFixture.signal_text(tx, "拾取触发")])
		for index in 2:
			var item := SimulationFixture.node(tx, &"object")
			tx.set_value(item, "position", Vector2i(2, 1))
			SimulationFixture.listen(tx, pickup, {"type": "picked_up", "object": item})
			tx.set_value(item, "destroy_quota_cost", 1)
			tx.set_value(item, "can_be_destroyed", true)
		var detector := SimulationFixture.node(tx, &"detection")
		tx.set_value(detector, "faction", "red")
		tx.set_value(detector, "cells", {Vector2i(2, 1): true})
		SimulationFixture.listen(tx, SimulationFixture.logic(tx, [], [SimulationFixture.signal_text(tx, "离开触发")]), {"type": "enemy_exit", "detector": detector}))
	var original := SceneExport.text(doc)
	var kernel := Simulation.new(SceneExport.encode(doc))
	InteractionFixture.act(kernel, {"character_2": "pick"}, 60)
	InteractionFixture.act(kernel, {"character_2": "pick"}, 120)
	check(kernel.carried("character_2") == ["object", "object_2"] and not kernel.exists("object") and not kernel.exists("object_2"), "Victim carries objects in pickup order before capture")
	InteractionFixture.act(kernel, {"character": "right", "character_2": "down", "character_3": "left"}, 180)
	var events := InteractionFixture.events(kernel)
	var start := -1
	for index in events.size():
		if events[index].kind == "eliminated": start = index
	check(events.slice(start, start + 4).map(func(row: Dictionary) -> String: return row.kind) == ["eliminated", "drop", "drop", "exit"] and events[start + 1].source == "object" and events[start + 2].source == "object_2" and events.any(func(row: Dictionary) -> bool: return row.kind == "signal" and row.fields[0].value == "离开触发"), "Elimination precedes ordered drops, then detector exit and its trigger")
	check(kernel.exists("object") and kernel.exists("object_2") and kernel.properties("object").position == Vector2i(2, 1) and kernel.properties("object_2").position == Vector2i(2, 1) and kernel.carried("character_2").is_empty() and kernel.occupant("character", Vector2i(2, 1)).is_empty(), "Dropped objects reappear at the victim's last cell and the victim no longer blocks it")
	var observation := SimulationObservation.encode(kernel, "character")
	var world := SimulationObservation.world_state(kernel)
	check(observation.seen.characters.all(func(row: Dictionary) -> bool: return row.id != "character_2") and world.characters[1] == {"id": "character_2", "exists": false, "position": [2, 1], "facing": "up", "carried": []} and observation.events.all(func(row: Dictionary) -> bool: return row.kind in ["action", "enter", "exit"]), "World state retains eliminated identity and facing while observations omit the actor and rule events")
	InteractionFixture.act(kernel, {"character_3": "left"}, 240)
	InteractionFixture.act(kernel, {"character_3": "pick"}, 300)
	InteractionFixture.act(kernel, {"character_3": "pick"}, 360)
	check(kernel.carried("character_3") == ["object", "object_2"] and InteractionFixture.events(kernel, "signal").filter(func(row: Dictionary) -> bool: return row.fields[0].value == "拾取触发").size() == 4 and SceneExport.text(doc) == original, "Objects can be picked again in order, retrigger pickups and never mutate the editing document")
	var destroy := Simulation.new(SceneExport.encode(doc))
	InteractionFixture.act(destroy, {"character_2": "pick"}, 60)
	InteractionFixture.act(destroy, {"character": "right"}, 120)
	InteractionFixture.act(destroy, {"character": "destroy"}, 180)
	check(not destroy.exists("object") and destroy.last_action("character").action == "destroy" and destroy.last_action("character").success, "A dropped object can be destroyed normally")

func _behavior() -> void:
	for rule in ["none", "capture", "fps"]:
		var doc := InteractionFixture.create(rule, [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
			BehaviorFixture.assign(tx, "character")
			tx.set_value("behaviorTree", "root", {"type": "selector", "children": [{"type": "act", "action": "attack"}, {"type": "act", "action": "down"}]}))
		var kernel := Simulation.new(SceneExport.encode(doc))
		InteractionFixture.act(kernel, {}, 60)
		check(kernel.last_action("character").action == ("attack" if rule == "fps" else "down"), "Behavior act shares the merged action list and falls through outside fps: " + rule)
	var guard := Simulation.new(SceneExport.encode(InteractionFixture.create("capture", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void: BehaviorFixture.assign(tx, "character"))))
	InteractionFixture.act(guard, {}, 60)
	check(not guard.exists("character_2") and InteractionFixture.events(guard, "eliminated")[0].by == "character", "The existing patrol guard chases into an enemy and captures without a new behavior leaf")
	check(guard.behavior_state("character").memory.last_enemy == Vector2i(2, 1), "Eliminating a target preserves other actors last_enemy memory")
	var fps := _kernel("fps", [Vector2i.ONE, Vector2i(2, 1)], _noop, {"fps_health": 1})
	InteractionFixture.act(fps, {"character": "attack"}, 60)
	check(SimulationObservation.encode(fps, "character").seen.characters.is_empty(), "Eliminated enemies leave physical observation")

func _run() -> void:
	_capture()
	_fps()
	_drops()
	_behavior()
	finish("Interaction rules")
