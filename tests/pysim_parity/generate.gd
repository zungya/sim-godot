## Seeded, transaction-validated projects; Python runs the real CLI against each.
extends VerifySuite

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null, path)
	file.store_string(text)
	file.close()

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 2 and args[0].is_absolute_path())
	var folder := args[0]
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var image := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	var source := folder.path_join("source.png")
	assert(image.save_png(source) == OK)
	var cases: Array = []
	for seed in args[1].to_int():
		cases.append(_case(folder, source, seed, "random", true))
	for scenario in ["priority", "pick_race", "target_missing", "jump_blocked", "out_of_grid", "frames_timer", "vision_corners", "unpickable", "destroy_priority"]:
		cases.append(_case(folder, source, 1000 + cases.size(), scenario))
	for scenario in PysimPhaseTwoCases.FIXED:
		cases.append(_case(folder, source, 10000 + cases.size(), scenario, true))
	for scenario in LogicCases.CASES:
		var doc := LogicCases.create(scenario)
		var project := folder.path_join(scenario)
		assert(DirAccess.make_dir_recursive_absolute(project) == OK)
		var asset := ProjectStorage.import_asset(project, source)
		assert(asset.ok)
		var tx := SceneTransaction.new(doc, "Parity logic asset")
		tx.set_value("image", "path", asset.relative_path)
		assert(tx.validate().is_empty())
		tx.commit().apply(doc)
		var case := _save(project, doc, 20000 + cases.size(), scenario, 3)
		case["trace"] = LogicCases.trace(scenario)
		cases.append(case)
	for family: String in RedblueGenerator.FAMILIES:
		for tier: String in RedblueLayout.TIERS:
			cases.append(_redblue(folder, family, tier, "patrol", 40000 + cases.size()))
	for family: String in RedblueGenerator.FAMILIES:
		for variant: String in RedblueGenerator.VARIANTS.slice(1):
			cases.append(_redblue(folder, family, "easy", variant, 40000 + cases.size()))
	_write(folder.path_join("cases.json"), NodeCodec.write(cases))
	_write(folder.path_join("schema.json"), NodeCodec.write(SceneExport.schema()))
	var floats: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 472
	var samples: Array = [0.0, -0.0, 1.0, 1e15, 1e15 - 0.25, 1e15 - 0.125, 1e-15, 0.00001, 0.0001, 123.45678901234567]
	for index in 1000: samples.append(rng.randf_range(-1, 1) * pow(10, rng.randi_range(-20, 15)))
	for value: float in samples:
		floats.append({"bits": PackedFloat64Array([value]).to_byte_array().hex_encode(), "text": StrictJson.stringify(value)})
	_write(folder.path_join("floats.json"), NodeCodec.write(floats))
	var editor_messages: Array = []
	for start_first in [false, true]:
		var editor_protocol := SimulationProtocol.new(SceneExport.encode(PysimRlExample.create(SimulationFixture.ASSET)), true)
		if start_first: editor_protocol.receive('{"type":"start","world_state":true}')
		editor_messages.append_array(editor_protocol.finish())
	_write(folder.path_join("editor_messages.json"), NodeCodec.write(editor_messages))
	_write(folder.path_join("versions.json"), NodeCodec.write({"export": SceneExport.VERSION, "protocol": SimulationProtocol.VERSION, "units": Simulation.UNITS_PER_TICK}))
	_write(folder.path_join("protocol-registry.json"), NodeCodec.write({"error_codes": SimulationProtocol.ERROR_CODES, "ended_reasons": SimulationProtocol.ENDED_REASONS}))
	_write(folder.path_join("controls.json"), StrictJson.stringify({"text": JsonControlFixture.text(true), "slashes": ["\\v", "\\\\v", "\\\\\\v"]}) + "\n")
	_write(folder.path_join("behavior_oracles.json"), NodeCodec.write(PysimBehaviorOracles.cases()))
	var templates := {}
	for label: String in BehaviorTemplates.all(): templates[label] = BehaviorTreeData.ordered(BehaviorTemplates.all()[label], true)
	_write(folder.path_join("templates.json"), NodeCodec.write(templates))
	_write(folder.path_join("rl-example.simscene.json"), NodeCodec.write(SceneExport.encode(PysimRlExample.create(SimulationFixture.ASSET))))
	var key_door_project := folder.path_join("key-door-example")
	var saved := PysimKeyDoorExample.save_project(key_door_project, "scene.simscene.json")
	var key_door_case := {"seed": 30000, "scenario": "key_door", "project": saved.project, "export": saved.export, "uid": saved.uid, "phase": 1}
	_write(folder.path_join("key-door-case.json"), NodeCodec.write(key_door_case))
	print("Generated %d random + %d fixed pysim parity cases" % [args[1].to_int(), cases.size() - args[1].to_int()])
	quit()

func _redblue(folder: String, family: String, tier: String, variant: String, case_seed: int) -> Dictionary:
	var generated := RedblueGenerator.create(family, tier, "train", RedblueGenerator.EXAMPLE_SEEDS[family][tier], variant)
	assert(generated.ok, str(generated))
	var scenario := "redblue_%s_%s" % [family, tier]
	if variant != "patrol": scenario += "_" + variant
	var project := folder.path_join(scenario)
	assert(RedblueGenerator.save_project(generated.document, project).is_empty())
	var export_path := project.path_join("scene.simscene.json")
	assert(SceneExport.save(generated.document, export_path).is_empty())
	return {"seed": case_seed, "scenario": scenario, "project": project, "export": export_path,
		"uid": generated.document.uid, "phase": 4, "roles": generated.roles, "family": family, "tier": tier,
		"limit_ticks": RedblueLayout.TIERS[tier].limit_ticks,
		"witness": generated.witness.map(func(cell: Vector2i) -> Array: return [cell.x, cell.y])}

func _case(folder: String, source: String, seed: int, scenario: String, phase_two := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 1789
	var project := folder.path_join("case-%d" % seed)
	assert(DirAccess.make_dir_recursive_absolute(project) == OK)
	var asset := ProjectStorage.import_asset(project, source)
	assert(asset.ok)
	if phase_two: return _save(project, PysimPhaseTwoCases.create(asset.relative_path, seed, scenario), seed, scenario, 2)
	var side := rng.randi_range(8, 12)
	var doc := SceneDocument.create("随机-%d 中文😀" % seed, asset.relative_path, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, side, side)
	doc.uid = "00000000-0000-4000-8000-%012x" % (seed + 1)
	var tx := SceneTransaction.new(doc, "pysim parity seed %d" % seed)
	var cell_sizes := [0.1, 0.125, 1.0 / 3.0, 1e-15, 1e15]
	tx.set_value("grid", "cell_m", cell_sizes[seed % cell_sizes.size()])
	var positions: Array = [Vector2i(1, 1), Vector2i(3, 1), Vector2i(6, 6), Vector2i(6, 1)]
	var count := 2 if scenario != "random" else rng.randi_range(2, 4)
	var quotas: Array = []
	for index in count:
		var id := SimulationFixture.node(tx, &"character")
		tx.set_value(id, "position", positions[index])
		tx.set_value(id, "faction", "red" if index % 2 == 0 else "blue")
		tx.set_value(id, "controller", "formatInput" if index < 2 or rng.randf() < 0.5 else "directInput")
		tx.set_value(id, "observation_level", ["local", "map", "global"][(seed + index) % 3])
		tx.set_value(id, "facing", ["right", "left", "up", "down"][index])
		tx.set_value(id, "quota", (seed + index) % 5 + 1)
		tx.set_value(id, "vision_range", rng.randi_range(1, 10))
		tx.set_value(id, "vision_angle", [1, 45, 90, 180, 270, 360][rng.randi_range(0, 5)])
		tx.set_value(id, "awareness_range", rng.randi_range(0, 3))
		tx.set_value(id, "collision_layer", [2, 1 << 31, 4294967295][rng.randi_range(0, 2)])
		var actions: Array = SimulationFixture.ACTIONS.duplicate(true)
		for action: Dictionary in actions:
			if action.has("quota"): action.quota = rng.randi_range(1, 3)
		tx.set_value(id, "actions", actions)
		quotas.append((seed + index) % 5 + 1)
	var open_action := {"type": "open", "terrain": "terrain"}
	var signal_event := SimulationFixture.signal_text(tx, JsonControlFixture.text())
	var trigger := SimulationFixture.logic(tx, [], [signal_event, open_action] if seed % 2 == 0 else [signal_event])
	var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(4, 1): true})
	tx.set_value(door, "can_be_destroyed", true)
	tx.set_value(door, "destroy_quota_cost", rng.randi_range(1, 3))
	SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": door})
	var wall_cells: Dictionary[Vector2i, bool] = {Vector2i(2, 2): true, Vector2i(3, 2): true, Vector2i(2, 3): true}
	for index in rng.randi_range(2, 10):
		var cell := Vector2i(rng.randi_range(0, side - 1), rng.randi_range(2, side - 1))
		if cell not in positions: wall_cells[cell] = true
	var wall := SimulationFixture.terrain(tx, "wall_preset", wall_cells)
	tx.set_value(wall, "can_be_destroyed", true)
	tx.set_value(wall, "destroy_quota_cost", rng.randi_range(1, 3))
	var ground := SimulationFixture.terrain(tx, "ground_preset", {Vector2i.ONE: true, Vector2i(2, 1): true})
	tx.set_value(ground, "independent_occupy", false)
	var unloaded := SimulationFixture.terrain(tx, "wall_preset", {Vector2i(4, 4): true})
	SceneOps.set_terrain_kind(tx, unloaded, "")
	var camera := SimulationFixture.node(tx, &"camera")
	tx.set_value(camera, "position", Vector2i(2, 1))
	tx.set_value(camera, "independent_occupy", false)
	tx.set_value(camera, "can_be_destroyed", true)
	tx.set_value(camera, "destroy_quota_cost", rng.randi_range(1, 3))
	SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": camera})
	tx.set_value(camera, "detection_action", [{"ticks": 1, "cells": {Vector2i.ONE: true, Vector2i(2, 1): true}}, {"ticks": 2, "cells": {Vector2i(3, 1): true, Vector2i(6, 1): true}}, {"ticks": 1, "cells": {}}])
	SimulationFixture.listen(tx, trigger, {"type": "enemy_enter", "detector": camera})
	SimulationFixture.listen(tx, trigger, {"type": "enemy_exit", "detector": camera})
	var detector := SimulationFixture.node(tx, &"detection")
	tx.set_value(detector, "faction", "red")
	tx.set_value(detector, "cells", {Vector2i(3, 1): true, Vector2i(3, 2): true})
	SimulationFixture.listen(tx, trigger, {"type": "enemy_enter", "detector": detector})
	SimulationFixture.listen(tx, trigger, {"type": "enemy_exit", "detector": detector})
	for index in 3:
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "position", [Vector2i.ONE, Vector2i(2, 1), Vector2i(3, 1)][index])
		tx.set_value(item, "name", "物品 %d-%d " % [seed, index] + "a" + String.chr(1 + seed % 6) + "b")
		tx.set_value(item, "can_be_destroyed", true)
		tx.set_value(item, "destroy_quota_cost", rng.randi_range(1, 3))
		SimulationFixture.listen(tx, trigger, {"type": "destroyed", "target": item})
		SimulationFixture.listen(tx, trigger, {"type": "picked_up", "object": item})
		tx.set_value(item, "custom_properties", [{"key": "type", "value": "道具😀"}, {"key": "empty", "value": ""}])
	var timer := SimulationFixture.logic(tx, [{"type": "every", "ticks": 1}], [])
	tx.set_value(timer, "when", [{"type": "every", "ticks": rng.randi_range(1, 3)}])
	tx.set_value(timer, "actions", [open_action, signal_event])
	var jump := SimulationFixture.node(tx, &"jump")
	tx.set_value(jump, "start", Vector2i.ONE)
	tx.set_value(jump, "end", Vector2i(side - 2, side - 2))
	tx.set_value(jump, "quota_cost", rng.randi_range(1, 3))
	var area := SimulationFixture.node(tx, &"area")
	tx.set_value(area, "cells", {Vector2i.ONE: true})
	tx.set_value(area, "collision_mask", 4294967295)
	SimulationFixture.node(tx, &"behaviorTree") # Unreferenced trees are valid in phase 1.
	if seed % 2:
		SceneOps.set_unique_value(tx, "character", "action_priority", 2)
	if scenario != "random": _fixed(tx, scenario, side)
	var issues := tx.validate()
	assert(issues.is_empty(), str(issues.map(func(issue: Diagnostic) -> String: return issue.code + ":" + issue.message)))
	tx.commit().apply(doc)
	return _save(project, doc, seed, scenario, 1)

func _save(project: String, doc: SceneDocument, seed: int, scenario: String, phase: int) -> Dictionary:
	var snapshot := SceneSnapshot.new()
	snapshot.uid = doc.uid
	snapshot.document = doc
	assert(ProjectStorage.save_project(project, [snapshot], doc.uid, ProjectStorage.fingerprint(project)).ok)
	var loaded := ProjectStorage.load_project(project)
	assert(loaded.manifest_ok and loaded.scenes[0].document != null)
	var export_path := project.path_join("scene.simscene.json")
	assert(SceneExport.save(loaded.scenes[0].document, export_path).is_empty())
	return {"seed": seed, "scenario": scenario, "project": project, "export": export_path, "uid": doc.uid, "phase": phase}

func _fixed(tx: SceneTransaction, scenario: String, side: int) -> void:
	for id in ["character", "character_2"]:
		tx.set_value(id, "quota", 1)
		tx.set_value(id, "actions", SimulationFixture.ACTIONS)
		tx.set_value(id, "observation_level", "global")
		tx.set_value(id, "vision_angle", 360)
		tx.set_value(id, "collision_layer", 2)
	match scenario:
		"priority":
			tx.set_value("character", "position", Vector2i(4, 4))
			tx.set_value("character_2", "position", Vector2i(6, 4))
			tx.set_value("terrain_2", "cells", {})
		"pick_race":
			tx.set_value("character_2", "independent_occupy", false)
			tx.set_value("character_2", "position", Vector2i.ONE)
		"target_missing":
			tx.set_value("character_2", "facing", "right")
			tx.set_value("character_2", "independent_occupy", false)
			tx.set_value("character_2", "position", Vector2i.ONE)
			tx.set_value("camera", "destroy_quota_cost", 1)
		"jump_blocked":
			tx.set_value("character_2", "position", Vector2i(side - 2, side - 2))
			tx.set_value("terrain_2", "cells", {})
			tx.set_value("jump", "quota_cost", 1)
		"out_of_grid": tx.set_value("character", "position", Vector2i.ZERO)
		"vision_corners": tx.set_value("character", "vision_range", 5)
		"unpickable":
			tx.set_value("object", "can_be_picked", false)
			tx.set_value("object_2", "position", Vector2i.ONE)
		"destroy_priority":
			tx.set_value("camera", "destroy_quota_cost", 1)
			tx.set_value("object_2", "destroy_quota_cost", 2)
			tx.set_value("terrain_2", "cells", {Vector2i(2, 1): true})
			tx.set_value("terrain_2", "independent_occupy", false)
			tx.set_value("terrain_2", "destroy_quota_cost", 3)
