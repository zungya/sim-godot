extends VerifySuite

func _init() -> void: call_deferred("_run")

func _edit(doc: SceneDocument, build: Callable) -> void:
	var tx := SceneTransaction.new(doc, "Export fixture")
	build.call(tx)
	var errors := tx.validate()
	check(errors.is_empty(), "Valid export fixture: " + (errors[0].message if not errors.is_empty() else ""))
	var edit := tx.commit()
	if edit != null: edit.apply(doc)

func _document(path: String) -> SceneDocument:
	var doc := SceneDocument.create("全部类型", path, Vector2i(32, 24), Vector2.ZERO, Vector2(16, 0), 8.0, 2.0, 8, 6)
	_edit(doc, func(tx: SceneTransaction) -> void:
		for fixed in NodeTypes.FIXED_NODES:
			for type in NodeTypes.item_types_for(fixed.id): tx.add_node(fixed.id, type)
		tx.add_node("staticEntity", &"terrain"))
	_edit(doc, func(tx: SceneTransaction) -> void:
		InteractionFixture.populate(tx)
		SceneOps.set_terrain_kind(tx, "terrain", "wall_preset")
		tx.set_value("terrain", "collision_layer", 1 << 31)
		tx.set_value("terrain", "collision_mask", 4294967295)
		tx.set_value("terrain", "destroy_event_trigger", "eventTrigger")
		tx.set_value("terrain", "pass_event", "passEvent")
		tx.set_value("eventTrigger", "events", ["signalEvent", "passEvent"])
		tx.set_value("object", "position", Vector2i(2, 2))
		tx.set_value("object", "can_be_picked", false)
		tx.set_value("object", "pickup_event_trigger", "eventTrigger")
		tx.set_value("object", "destroy_event_trigger", "eventTrigger")
		tx.set_value("object", "custom_properties", [{"key": "type", "value": "medkit"}, {"key": "uses", "value": "3"}])
		tx.set_value("area", "cells", {Vector2i.ONE: true, Vector2i(7, 5): true})
		tx.set_value("area", "collision_mask", 4294967295)
		tx.set_value("timer", "interval", 7)
		tx.set_value("timer", "events", ["passEvent", "signalEvent"])
		tx.set_value("signalEvent", "signals", [{"target": "noticeCli", "payload": {"message": "警报测试"}}, {"target": "noticeCli", "payload": {"message": "第二条"}}])
		tx.set_value("detection", "cells", {Vector2i(1, 1): true, Vector2i(7, 5): true})
		tx.set_value("detection", "collision_mask", 4294967295)
		tx.set_value("detection", "enemy_enter_event_trigger", "eventTrigger")
		tx.set_value("detection", "enemy_exit_event_trigger", "eventTrigger")
		tx.set_value("jump", "start", Vector2i(1, 1))
		tx.set_value("jump", "end", Vector2i(7, 5))
		tx.set_value("jump", "quota_cost", 100)
		tx.set_value("camera", "position", Vector2i(3, 2))
		tx.set_value("character", "position", Vector2i(4, 2))
		tx.set_value("character", "faction", "blue")
		tx.set_value("character", "facing", "right")
		tx.set_value("character", "actions", [{"name": "jump"}, {"name": "destroy"}, {"name": "wait", "quota": 2}, {"name": "pick", "quota": 7}])
		tx.set_value("character", "quota", 3)
		tx.set_value("character", "action_priority", 7)
		BehaviorFixture.populate(tx)
		tx.set_value("character", "vision_range", 12)
		tx.set_value("character", "vision_angle", 180)
		tx.set_value("character", "awareness_range", 2)
		tx.set_value("camera", "collision_mask", 4294967295)
		tx.set_value("camera", "destroy_event_trigger", "eventTrigger")
		tx.set_value("camera", "enemy_enter_event_trigger", "eventTrigger")
		tx.set_value("camera", "enemy_exit_event_trigger", "eventTrigger")
		tx.set_value("camera", "detection_action", [{"ticks": 3, "cells": {Vector2i(2, 1): true, Vector2i.ONE: true}}, {"ticks": 2147483647, "cells": {Vector2i(7, 5): true}}])
		tx.set_value("terrain", "cells", {Vector2i(7, 5): true, Vector2i(1, 1): true})
		SceneOps.set_terrain_kind(tx, "terrain_2", "ground_preset")
		tx.set_value("terrain_2", "cells", {Vector2i(1, 1): true})
		SceneOps.set_terrain_kind(tx, "terrain_2", "")
		SceneOps.set_visible(tx, "terrain", false)
		SceneOps.set_visible(tx, "map", false))
	return doc

func _structure(doc: SceneDocument) -> void:
	var encoded := SceneExport.encode(doc)
	check(encoded.keys() == ["format", "version", "uid", "name", "grid", "rule", "nodes"] and encoded.format == "sim-scene"
		and encoded.version == 6 and encoded.uid == doc.uid and encoded.name == doc.display_name(), "Export identity and top-level contract")
	check(encoded.grid == {"columns": 8, "rows": 6, "cell_m": 2.0}, "Grid contains simulation data only")
	var expected_ids := PackedStringArray()
	for id in doc.ids():
		if NodeTypes.is_item_type(doc.node(id).type): expected_ids.append(id)
	var actual_ids := PackedStringArray()
	var bad := PackedStringArray()
	for node in encoded.nodes:
		actual_ids.append(node.id)
		var original := doc.node(node.id)
		var keys: Array = []
		for spec in NodeTypes.props(original.type):
			if spec.sim and (spec.requires.is_empty() or original.props[spec.requires] != ""):
				keys.append(spec.name)
		if node.keys() != ["id", "type", "parent", "properties"] or node.type != String(original.type) or node.parent != original.parent or node.properties.keys() != keys:
			bad.append(node.id)
	check(actual_ids == expected_ids and bad.is_empty(), "Every registered object uses exactly the sim/requires properties, in document/spec order: " + str(bad))
	var terrain: Dictionary = encoded.nodes[0].properties
	check(terrain.collision_layer == 1 << 31 and terrain.collision_mask == 4294967295 and terrain.destroy_event_trigger == "eventTrigger"
		and terrain.cells == [[1, 1], [7, 5]], "Hidden loaded terrain retains 32-bit masks, stable references and sorted coordinates")
	check(encoded.nodes.back().properties == {"name": "terrain (2)", "kind": "", "cells": [[1, 1]]}, "Unloaded terrain exports only name, kind and cells despite retained attributes")
	var text := SceneExport.text(doc)
	check(StrictJson.parse(text).ok and StrictJson.parse(text).value == encoded and text == SceneExport.text(doc), "Export parses strictly and is byte stable")
	_edit(doc, func(tx: SceneTransaction) -> void:
		SceneOps.set_visible(tx, "map", true)
		SceneOps.set_visible(tx, "terrain", true)
		tx.set_value("terrain", "color", Color(0.1, 0.2, 0.3))
		tx.set_value("terrain", "opacity", 0.3)
		tx.set_value("image", "offset", Vector2(-12.25, 0.1)))
	check(SceneExport.text(doc) == text, "Visibility, color, opacity and Basemap edits do not affect export bytes")

func _float32() -> void:
	var vector := NodeTypes.spec(&"Basemap", "offset")
	var color := NodeTypes.spec(&"terrain", "color")
	check(NodeCodec.write(vector.encode(Vector2(0.1, -12.25))) == "[0.1, -12.25]\n"
		and NodeCodec.write(color.encode(Color(0.1, 0.2, 0.3))) == "[0.1, 0.2, 0.3]\n", "Common float32 components keep readable decimals")
	var bits := PackedByteArray()
	bits.resize(4)
	var random := RandomNumberGenerator.new()
	random.seed = 8026
	var cases: Array = [0, 0x80000000, 1, 0x80000001, 0x007fffff, 0x00800000, 0x7f7fffff, 0xff7fffff]
	for index in 4096: cases.append(random.randi())
	var bad := PackedStringArray()
	for raw in cases:
		bits.encode_u32(0, raw)
		var value := bits.decode_float(0)
		if not is_finite(value): continue
		var first := NodeCodec.write(vector.encode(Vector2(value, -value)))
		var parsed := StrictJson.parse(first)
		if not parsed.ok:
			bad.append("%x parse" % raw)
			continue
		var decoded := Vector2(parsed.value[0], parsed.value[1])
		if decoded != Vector2(value, -value) or NodeCodec.write(vector.encode(decoded)) != first: bad.append("%x vector" % raw)
		var component := absf(value)
		if component <= 1.0:
			var rgb := Color(component, 0.1, 1.0)
			var text := NodeCodec.write(color.encode(rgb))
			var result: Variant = color.decode(StrictJson.parse(text).value)
			if result != rgb or NodeCodec.write(color.encode(result)) != text: bad.append("%x color" % raw)
	check(bad.is_empty(), "4096 deterministic random float32 values plus zero/subnormal/normal extrema round-trip byte-stably: " + str(bad))

func _schema() -> void:
	var value := SceneExport.schema()
	var fixed_nodes: Array = []
	for fixed in NodeTypes.FIXED_NODES: fixed_nodes.append({"id": fixed.id, "type": String(fixed.type), "parent": fixed.parent})
	check(value.format == "sim-schema" and value.node_version == NodeCodec.VERSION and value.export_version == SceneExport.VERSION
		and value.fixed_nodes == fixed_nodes and PackedStringArray(value.types.keys()) == NodeTypes.types(), "Schema covers every fixed and object type with independent versions")
	var bad := PackedStringArray()
	for type in NodeTypes.types():
		var descriptor: Dictionary = value.types[type]
		if descriptor.parent != (NodeTypes.item_parent(type) if NodeTypes.is_item_type(type) else ""): bad.append(type + " parent")
		var names := PackedStringArray()
		for property in descriptor.properties:
			names.append(property.name)
			var spec := NodeTypes.spec(type, property.name)
			if property.kind != String(spec.kind) or property.sim != spec.sim or spec.decode(property.default) != spec.default:
				bad.append(type + "." + property.name + " default")
			var optional := {}
			if is_finite(spec.min_value): optional["min"] = int(spec.min_value) if spec.kind == &"int" else spec.min_value
			if is_finite(spec.max_value): optional["max"] = int(spec.max_value) if spec.kind == &"int" else spec.max_value
			if spec.unique: optional["unique"] = true
			if spec.exclusive_min: optional["exclusive_min"] = true
			if not spec.options.is_empty(): optional["options"] = Array(spec.options)
			if not spec.targets.is_empty(): optional["targets"] = Array(spec.targets)
			if not spec.requires.is_empty(): optional["requires"] = spec.requires
			if not spec.rule.is_empty(): optional["rule"] = spec.rule
			var actual: Dictionary = property.duplicate()
			for key in ["name", "kind", "default", "sim"]: actual.erase(key)
			if actual != optional: bad.append(type + "." + property.name + " constraints")
		var expected := PackedStringArray()
		for spec in NodeTypes.props(type): expected.append(spec.name)
		if names != expected: bad.append(type + " properties")
	check(bad.is_empty(), "Every schema property decodes its default and retains the registered constraints: " + str(bad))
	check(StrictJson.parse(NodeCodec.write(value)).ok, "Schema is strict JSON")
	var parsed := StrictJson.parse(NodeCodec.write(value))
	var grid: Array = parsed.value.types.Grid.properties
	check(typeof(grid[1].min) == TYPE_INT and typeof(grid[1].max) == TYPE_INT
		and typeof(grid[3].min) == TYPE_FLOAT, "Schema encodes int bounds as JSON integers and float bounds as JSON floats")

func _save(doc: SceneDocument) -> void:
	var folder := temp_dir("export_save")
	var target := folder.path_join("scene.simscene.json")
	check(SceneExport.save(doc, target).is_empty() and FileAccess.get_file_as_string(target) == SceneExport.text(doc), "Atomic save writes canonical export bytes")
	check(SceneExport.save(doc, target).is_empty() and DirAccess.get_files_at(folder).size() == 1, "Replacing an existing export leaves no temporary file")
	var missing := folder.path_join("missing/out.json")
	check(not SceneExport.save(doc, missing).is_empty() and not FileAccess.file_exists(missing) and DirAccess.get_files_at(folder).size() == 1, "Failed temporary-file creation returns a message and leaves no file")
	var directory := folder.path_join("directory.simscene.json")
	DirAccess.make_dir_absolute(directory)
	var sentinel := FileAccess.open(directory.path_join("sentinel"), FileAccess.WRITE)
	sentinel.store_string("preserve directory")
	sentinel.close()
	check(not SceneExport.save(doc, directory).is_empty() and FileAccess.get_file_as_string(directory.path_join("sentinel")) == "preserve directory"
		and DirAccess.get_files_at(folder).size() == 1, "Failed rename preserves the target and removes the staged file")
	if OS.get_name() in ["macOS", "Linux"]:
		var output: Array = []
		var permissions := OS.execute("/bin/chmod", ["500", folder], output, true)
		var message := SceneExport.save(doc, target)
		var restore := OS.execute("/bin/chmod", ["700", folder], output, true)
		check(permissions == 0 and restore == 0 and not message.is_empty() and FileAccess.get_file_as_string(target) == SceneExport.text(doc)
			and DirAccess.get_files_at(folder).size() == 1, "Unwritable parent preserves the existing export byte-for-byte without temporary files")

func _cli(script: String, args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var command := PackedStringArray(["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/" + script, "--"])
	command.append_array(args)
	var code := OS.execute(OS.get_executable_path(), command, output, true)
	return {"code": code, "text": "".join(output)}

func _tools(doc: SceneDocument, folder: String) -> void:
	var other := SceneDocument.create(doc.display_name(), doc.node("image").props.path, Vector2i(32, 24), Vector2.ZERO, Vector2(16, 0), 8.0, 2.0, 8, 6)
	var scenes: Array[SceneSnapshot] = []
	for document in [doc, other]:
		var scene := SceneSnapshot.new()
		scene.uid = document.uid
		scene.document = document
		scenes.append(scene)
	var saved := ProjectStorage.save_project(folder, scenes, doc.uid, ProjectStorage.fingerprint(folder))
	check(saved.ok, "CLI fixture saves two distinct scenes with the same display name")
	# One load warning and one broken scene coexist in the same on-disk project.
	var grid: Dictionary = NodeCodec.encode(doc.node("grid"))
	grid.properties.erase("visible")
	_write(folder.path_join(saved.scenes[0].files.grid), NodeCodec.write(grid))
	_write(folder.path_join(saved.scenes[1].files.map), "{broken")
	var project_before := ProjectStorage.fingerprint(folder)
	var listed := _cli("export_scene.gd", [folder])
	check(listed.code == 0 and listed.text.contains(doc.uid + "\t" + doc.display_name() + "\texportable")
		and listed.text.contains(other.uid + "\t" + other.display_name() + "\tbroken") and listed.text.contains("PROPERTY_DEFAULTED"), "CLI lists uid, name and exportability and prints load warnings")
	var target := temp_dir("export_cli_output").path_join("scene.simscene.json")
	var exported := _cli("export_scene.gd", [folder, doc.uid, target])
	check(exported.code == 0 and FileAccess.get_file_as_string(target) == SceneExport.text(doc), "CLI exports by stable uid with load warnings using the same bytes as SceneExport")
	var before := FileAccess.get_file_as_string(target)
	var bad := PackedStringArray()
	for selector in [doc.display_name(), "missing", other.uid]:
		var result := _cli("export_scene.gd", [folder, selector, target])
		if result.code == 0 or FileAccess.get_file_as_string(target) != before: bad.append(selector)
	var failed_write := _cli("export_scene.gd", [folder, doc.uid, target.get_base_dir().path_join("missing/out.json")])
	check(bad.is_empty() and failed_write.code != 0, "CLI rejects ambiguous names, missing scenes, broken scenes and failed writes without replacing output: " + str(bad))
	_edit(doc, func(tx: SceneTransaction) -> void: SceneOps.rename(tx, "map", "唯一名称"))
	_write(folder.path_join(saved.scenes[0].files.map), NodeCodec.text(doc.node("map")))
	var by_name := _cli("export_scene.gd", [folder, doc.display_name(), target])
	check(by_name.code == 0 and FileAccess.get_file_as_string(target) == SceneExport.text(doc), "CLI accepts a unique model name, even when manifest name differs")
	_write(folder.path_join(saved.scenes[0].files.map), saved.scenes[0].texts.map)
	check(ProjectStorage.fingerprint(folder) == project_before, "Listing and exporting leave all project files unchanged")
	var schema := _cli("dump_schema.gd", [])
	var parsed := StrictJson.parse(schema.text)
	check(schema.code == 0 and parsed.ok and parsed.value == SceneExport.schema(), "dump_schema --no-header emits a complete strict canonical JSON document")
	var invalid := _cli("export_scene.gd", [])
	check(invalid.code != 0 and invalid.text.contains("用法"), "Invalid CLI arguments return a usage message and nonzero status")
	var relative := "export-relative-" + doc.uid + ".simscene.json"
	var relative_output := _cli("export_scene.gd", [folder, doc.uid, relative])
	var relative_project := _cli("export_scene.gd", ["relative-project"])
	check(relative_output.code != 0 and relative_output.text.contains("绝对路径") and relative_project.code != 0
		and relative_project.text.contains("绝对路径") and not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join(relative))
		and not FileAccess.file_exists(folder.path_join(relative)), "CLI rejects relative project/output paths explicitly and writes no export file")

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _run() -> void:
	var control_doc := JsonControlFixture.document()
	var controls := StrictJson.parse(SceneExport.text(control_doc))
	check(controls.ok and controls.value == SceneExport.encode(control_doc), "Export containing every representable single-line control strictly round-trips")
	var folder := temp_dir("export_project")
	var source := temp_dir("export_source").path_join("image.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGB8)
	image.fill(Color.WHITE)
	image.save_png(source)
	var asset := ProjectStorage.import_asset(folder, source)
	check(asset.ok, "Import disposable export fixture asset")
	var doc := _document(asset.relative_path)
	_structure(doc)
	var detection: Dictionary
	var jump: Dictionary
	for node in SceneExport.encode(doc).nodes:
		if node.type == "detection": detection = node.properties
		if node.type == "jump": jump = node.properties
	check(detection == {"name": "detection", "cells": [[1, 1], [7, 5]], "faction": "blue", "collision_mask": 4294967295, "enemy_enter_event_trigger": "eventTrigger", "enemy_exit_event_trigger": "eventTrigger"}, "Detection exports all simulation fields and no display properties")
	check(jump == {"name": "jump", "start": [1, 1], "end": [7, 5], "quota_cost": 100}, "Jump exports both absolute cells and full tick cost")
	check(SceneExport.schema().types.jump.properties[2].kind == "cell", "Schema registers cell")
	_float32()
	_interaction_rules()
	_schema()
	_save(doc)
	_tools(doc, folder)
	var camera: Dictionary
	for node in SceneExport.encode(doc).nodes:
		if node.type == "camera": camera = node.properties
	check(camera == {"name": "camera", "position": [3, 2], "faction": "blue", "collision_layer": 4, "collision_mask": 4294967295, "independent_occupy": true, "can_be_destroyed": false, "destroy_quota_cost": 5, "destroy_event_trigger": "eventTrigger", "detection_action": [{"ticks": 3, "cells": [[1, 1], [2, 1]]}, {"ticks": 2147483647, "cells": [[7, 5]]}], "enemy_enter_event_trigger": "eventTrigger", "enemy_exit_event_trigger": "eventTrigger"}, "Camera exports every simulation field and absolute ordered frame, omitting display properties")
	var events := {}
	for node in SceneExport.encode(doc).nodes: events[node.id] = node
	check(events.terrain.properties.pass_event == "passEvent" and not events.terrain_2.properties.has("pass_event"), "Loaded terrain exports its PassEvent while unloaded terrain omits it")
	check(events.eventTrigger.properties == {"name": "eventTrigger", "events": ["signalEvent", "passEvent"]} and events.passEvent.properties == {"name": "passEvent"} and events.signalEvent.properties == {"name": "signalEvent", "signals": [{"target": "noticeCli", "payload": {"message": "警报测试"}}, {"target": "noticeCli", "payload": {"message": "第二条"}}]}, "Event chain exports all simulation fields and ordered references")
	check(events.detection.parent == "semantic" and SceneExport.schema().node_version == 7 and SceneExport.schema().export_version == 6 and SceneExport.schema().types.eventTrigger.properties[1].kind == "node_refs", "Export and schema use the new versions, semantic detection and reference-list kind")
	check(events.object.properties == {"name": "object", "position": [2, 2], "collision_layer": 2, "collision_mask": 0, "can_be_destroyed": false, "destroy_quota_cost": 5, "destroy_event_trigger": "eventTrigger", "can_be_picked": false, "pickup_event_trigger": "eventTrigger", "custom_properties": [{"key": "type", "value": "medkit"}, {"key": "uses", "value": "3"}]}, "Object exports every simulation field and ordered text property without display fields or IndependentOccupy")
	check(events.area.properties == {"name": "area", "cells": [[1, 1], [7, 5]], "collision_mask": 4294967295} and events.timer.properties == {"name": "timer", "interval": 7, "events": ["passEvent", "signalEvent"]}, "Area and timer export the exact new simulation fields")
	var notice_schema: Dictionary = SceneExport.schema().types.noticeCli
	check(notice_schema.max_count == 1 and notice_schema.signal_payload == [{"name": "message", "kind": "string", "default": "测试信号", "sim": true}] and SceneExport.schema().types.object.properties.back().kind == "key_values" and SceneExport.schema().types.signalEvent.properties[1].kind == "signal_list", "Schema contains count limits, target-owned payload metadata and both new kinds")
	var character: Dictionary = events.character.properties
	check(character == {"name": "character", "position": [4, 2], "faction": "blue", "collision_layer": 2, "collision_mask": 0, "independent_occupy": true, "facing": "right", "vision_range": 12, "vision_angle": 180, "awareness_range": 2, "observation_level": "global", "action_priority": 7, "actions": [{"name": "wait", "quota": 2}, {"name": "pick", "quota": 7}, {"name": "destroy"}, {"name": "jump"}], "quota": 3, "controller": "behaviorTree", "behavior": "behaviorTree", "route": [{"cell": [3, 4], "wait": 2}, {"cell": [6, 5], "wait": 0}], "route_mode": "pingpong"}, "Character exports every simulation field with canonical actions and no display state")
	var character_schema: Dictionary = SceneExport.schema().types.character
	check(character_schema.max_count == 10 and character_schema.properties.filter(func(property: Dictionary) -> bool: return property.name == "action_priority")[0].unique and character_schema.properties.filter(func(property: Dictionary) -> bool: return property.name == "actions")[0].kind == "action_list", "Character schema contains action_list, unique and max_count metadata")
	finish("Scene export")

func _interaction_rules() -> void:
	var doc := SimulationFixture.create([Vector2i.ONE], func(_tx: SceneTransaction) -> void: pass)
	_edit(doc, InteractionFixture.populate)
	for rule in ["none", "capture", "fps"]:
		_edit(doc, func(tx: SceneTransaction) -> void: tx.set_value("map", "interaction_rule", rule))
		var exported := SceneExport.encode(doc)
		var expected: Dictionary = {"none": {"type": "none"}, "capture": {"type": "capture", "catcher": "blue"}, "fps": {"type": "fps", "health": 7, "attack_quota": 3, "attack_damage": 2}}[rule]
		check(exported.version == 6 and exported.keys() == ["format", "version", "uid", "name", "grid", "rule", "nodes"] and JSON.stringify(exported.rule, "", false) == JSON.stringify(expected, "", false) and doc.node("map").props.capture_catcher == "blue" and doc.node("map").props.fps_health == 7, "Export includes only selected rule settings in canonical order while dormant settings remain in the model: " + rule)
	var map: Array = SceneExport.schema().types.Map.properties
	check(map[3].rule == "capture" and map.slice(4).all(func(spec: Dictionary) -> bool: return spec.rule == "fps"), "Schema records the rule ownership of every exclusive setting")
