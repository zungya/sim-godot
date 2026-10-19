class_name InteractionFixture extends RefCounted

static func create(rule: String, positions: Array, build: Callable, settings: Dictionary = {}, controllers: Array = []) -> SceneDocument:
	return SimulationFixture.create(positions, func(tx: SceneTransaction) -> void:
		tx.set_value("map", "interaction_rule", rule)
		for field: String in settings: tx.set_value("map", field, settings[field])
		for index in positions.size():
			var id := "character" if index == 0 else "character_%d" % (index + 1)
			tx.set_value(id, "faction", "red" if index == 0 else "blue")
			tx.set_value(id, "vision_range", 30)
			tx.set_value(id, "vision_angle", 360)
			tx.set_value(id, "awareness_range", 0)
		build.call(tx), [], controllers)

static func populate(tx: SceneTransaction) -> void:
	tx.set_value("map", "interaction_rule", "fps")
	tx.set_value("map", "capture_catcher", "blue")
	tx.set_value("map", "fps_health", 7)
	tx.set_value("map", "fps_attack_quota", 3)
	tx.set_value("map", "fps_attack_damage", 2)

static func act(kernel: Simulation, choices: Dictionary, deadline: int) -> void:
	for id in kernel.waiting.duplicate(): assert(kernel.submit(id, choices[id] if choices.has(id) else "wait"))
	kernel.advance_to(deadline)

static func events(kernel: Simulation, kind := "") -> Array:
	var all := SimulationObservation.world_events(kernel, 0)
	return all if kind.is_empty() else all.filter(func(row: Dictionary) -> bool: return row.kind == kind)

static func health(kernel: Simulation, actor: String) -> int:
	return kernel.rule.character_fields(actor, &"world").health
