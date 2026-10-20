extends VerifySuite

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"

func _document() -> SceneDocument:
	var doc := SceneDocument.create("格式测试", ASSET, Vector2i(100, 80), Vector2(10, 10), Vector2(60, 10), 10.0, 2.0, 10, 8)
	var tx := SceneTransaction.new(doc, "Every object type")
	for fixed in NodeTypes.FIXED_NODES:
		for type in NodeTypes.item_types_for(fixed.id): tx.add_node(NodeTypes.item_parent(type), type)
	check(tx.validate().is_empty(), "Every registered object type can be added")
	tx.commit().apply(doc)
	tx = SceneTransaction.new(doc, "Terrain values")
	InteractionFixture.populate(tx)
	SceneOps.set_terrain_kind(tx, "terrain", "wall_preset")
	SceneOps.edit_cells(tx, "terrain", [Vector2i(1, 1), Vector2i(2, 1)], [])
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
	tx.set_value("detection", "cells", {Vector2i(1, 1): true, Vector2i(9, 7): true})
	tx.set_value("detection", "collision_mask", 4294967295)
	tx.set_value("detection", "enemy_enter_event_trigger", "eventTrigger")
	tx.set_value("detection", "enemy_exit_event_trigger", "eventTrigger")
	tx.set_value("jump", "start", Vector2i(1, 1))
	tx.set_value("jump", "end", Vector2i(9, 7))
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
	tx.set_value("image", "offset", Vector2(-3.5, 2.25))
	check(tx.validate().is_empty(), "Full terrain values and reference are valid")
	tx.commit().apply(doc)
	return doc

func _has(items: Array[Diagnostic], code: String) -> bool:
	for item in items:
		if item.code == code: return true
	return false

func _reject(value: Dictionary, code: String, title: String) -> NodeCodec.NodeParseResult:
	var result := NodeCodec.parse_node(JSON.stringify(value, "\t", false, true) + "\n", "nodes/test.simnode.json")
	check(result.node == null and _has(result.diagnostics, code), title)
	for diagnostic in result.diagnostics:
		check(diagnostic.file == "nodes/test.simnode.json" and diagnostic.line >= 1 and not diagnostic.field.is_empty() and RegEx.create_from_string("[一-鿿]").search(diagnostic.message) != null, "Parse diagnostic contains precise file/field/line and Chinese message")
	return result

func _sources(doc: SceneDocument) -> Dictionary:
	var result := {}
	for id in doc.ids(): result[id] = NodeCodec.text(doc.node(id))
	return result

func _line(source: String, needle: String) -> int:
	var lines := source.split("\n")
	for index in lines.size():
		if lines[index].contains(needle): return index + 1
	return 0

func _canonical_and_defaults() -> void:
	var value := {"coordinate": [1, 1], "color": [0.5, 0.5, 0.5], "float": 1.0, "large": 1e14, "empty_array": [], "empty_object": {}, "mixed": [true, "中文\\\"", {"key": null}]}
	var text := NodeCodec.write(value)
	check(text.contains('"coordinate": [1, 1]') and text.contains('"color": [0.5, 0.5, 0.5]'), "Pure numeric arrays occupy exactly one line")
	check(text.contains('"empty_array": []') and text.contains('"empty_object": {}') and text.ends_with("\n") and not text.ends_with("\n\n"), "Empty containers are compact and text ends in one newline")
	check(text.contains('"float": 1.0') and typeof(StrictJson.parse(text).value.float) == TYPE_FLOAT and typeof(StrictJson.parse(text).value.large) == TYPE_FLOAT, "Float writer preserves decimal or exponent type")
	check(StrictJson.parse(text).value == value and NodeCodec.write(value) == text, "Generic writer handles nesting and escapes with stable roundtrip")
	var doc := _document()
	var sources := _sources(doc)
	var files := {}
	for id in sources: files[id] = "nodes/" + id + ".simnode.json"
	var missing := sources.duplicate()
	var map := NodeCodec.encode(doc.node("map"))
	map.properties.erase("visible")
	missing.map = NodeCodec.write(map)
	var terrain := NodeCodec.encode(doc.node("terrain"))
	terrain.properties.erase("opacity")
	terrain.properties.erase("cells")
	missing.terrain = NodeCodec.write(terrain)
	var parsed := NodeCodec.parse_node(missing.terrain, files.terrain)
	check(parsed.node == null and parsed.warnings.is_empty() and parsed.diagnostics.size() == 2 and _has(parsed.diagnostics, "MISSING_PROPERTY"), "Normal text parsing still rejects every missing property")
	parsed = NodeCodec.parse_node(missing.terrain, files.terrain, true)
	check(parsed.node != null and parsed.diagnostics.is_empty() and parsed.warnings.size() == 2 and parsed.node.props.cells.is_empty() and parsed.node.props.opacity == 1.0, "Fill mode uses registered scalar and container defaults")
	parsed.node.props.cells[Vector2i.ZERO] = true
	check(NodeTypes.spec(&"terrain", "cells").default.is_empty(), "Default-filled container is not shared with the registry")
	var decoded := NodeCodec.decode_scene(doc.uid, missing, files)
	check(decoded.document != null and decoded.diagnostics.is_empty() and decoded.warnings.size() == 3, "Scene decoding fills missing fields and aggregates warnings separately from errors")
	for damaged_grid in ["{ broken grid", NodeCodec.write(NodeCodec.encode(NodeTypes.new_node(&"Layer", "grid", "map")))]:
		var broken_sources := missing.duplicate()
		broken_sources.grid = damaged_grid
		var broken_scene := NodeCodec.decode_scene(doc.uid, broken_sources, files)
		check(broken_scene.document == null and not broken_scene.diagnostics.is_empty() and broken_scene.warnings.is_empty(), "Failed parse or scene validation never claims to have filled defaults")
	for warning in decoded.warnings:
		check(warning.code == "PROPERTY_DEFAULTED" and warning.severity == &"warning" and warning.scene_uid == doc.uid and warning.file == files[warning.node_id] and warning.field in ["properties.visible", "properties.opacity", "properties.cells"] and warning.line == _line(missing[warning.node_id], '"properties"'), "Default warning locates the node, file and missing field's parent line")
	for id in decoded.document.ids():
		var node := decoded.document.node(id)
		check(node.props.is_read_only(), "Decoded scene freezes property dictionary: " + id)
		if node.type == &"terrain": check(node.props.cells.is_read_only(), "Decoded terrain freezes its cells")
	terrain.properties["unknown"] = true
	for fill_missing in [false, true]:
		parsed = NodeCodec.parse_node(NodeCodec.write(terrain), files.terrain, fill_missing)
		check(parsed.node == null and _has(parsed.diagnostics, "UNKNOWN_PROPERTY"), "Unknown property is rejected with and without default filling")
	var large := _document()
	var cells: Dictionary[Vector2i, bool] = {}
	for y in 100:
		for x in 100: cells[Vector2i(x, y)] = true
	var tx := SceneTransaction.new(large, "10000 格规范文本")
	SceneOps.resize_grid(tx, 100, 100)
	SceneOps.add_node(tx, "staticEntity", &"terrain")
	tx.set_value("terrain", "cells", cells)
	check(tx.validate().is_empty(), "10000 terrain cells fit a 100 by 100 grid")
	tx.commit().apply(large)
	text = NodeCodec.text(large.node("terrain"))
	check(text.split("\n").size() <= cells.size() + 50, "10000 cells stay within the text line bound")
	check(text.contains("\t\t\t[0, 0],\n"), "Cell coordinate occupies one indented line")
	check(text.contains('"color": [0.5, 0.5, 0.5]'), "RGB color occupies one line")
	parsed = NodeCodec.parse_node(text)
	check(parsed.node != null and parsed.node.props == large.node("terrain").props and NodeCodec.text(parsed.node) == text, "Large compact cell text roundtrips byte-stably")
	var empty := NodeTypes.new_node(&"terrain", "terrain", "staticEntity")
	check(NodeCodec.text(empty).contains('"cells": []'), "Unpainted terrain uses an empty one-line cell array")

func _init() -> void:
	var control_doc := JsonControlFixture.document()
	for id in ["map", "character", "signalEvent"]:
		var source := NodeCodec.text(control_doc.node(id))
		var parsed := NodeCodec.parse_node(source)
		check(parsed.node != null and parsed.diagnostics.is_empty() and NodeCodec.text(parsed.node) == source, "Control text reads back and a second encoding is byte stable: " + id)
	var doc := _document()
	for id in doc.ids():
		var node := doc.node(id)
		var encoded := NodeCodec.encode(node)
		var source := NodeCodec.text(node)
		var parsed := NodeCodec.parse_node(source)
		check(parsed.node != null and parsed.diagnostics.is_empty(), "Parse encoded " + id)
		check(parsed.node.props == node.props and NodeCodec.encode(parsed.node) == encoded, "Deep native and JSON roundtrip " + id)
		check(NodeCodec.text(parsed.node) == source and NodeCodec.text(node) == source, "Canonical text is byte-stable " + id)
		check(source.ends_with("\n") and source.contains("\t\"format\""), "Canonical text uses tabs and trailing newline")
		for spec in NodeTypes.props(node.type):
			var missing := encoded.duplicate(true)
			missing.properties.erase(spec.name)
			_reject(missing, "MISSING_PROPERTY", "Require " + id + "." + spec.name)
			var empty := encoded.duplicate(true)
			empty.properties[spec.name] = null
			_reject(empty, "PROPERTY_TYPE", "Reject null " + id + "." + spec.name)
		var extra := encoded.duplicate(true)
		extra.properties.unregistered = "Never drop this"
		_reject(extra, "UNKNOWN_PROPERTY", "Unknown properties rejected for " + id)
	var sources := _sources(doc)
	var path_key := NodeCodec.encode(doc.node("terrain"))
	path_key.properties["appearance/opacity"] = 0.5
	var path_error := _reject(path_key, "UNKNOWN_PROPERTY", "Top-level keys containing a nested property path are rejected")
	check(path_error.diagnostics.size() == 1 and path_error.diagnostics[0].field == "properties.appearance/opacity", "Unknown path key is diagnosed without silently dropping data")
	check(NodeTypes.has_prop(&"terrain", "opacity") and not NodeTypes.has_prop(&"terrain", "appearance/opacity") and NodeTypes.spec(&"terrain", "appearance/opacity") == null, "Property lookup accepts only registered top-level names")
	var files := {}
	for id in sources: files[id] = "nodes/" + id + ".simnode.json"
	var scene := NodeCodec.decode_scene(doc.uid, sources, files)
	check(scene.document != null and scene.diagnostics.is_empty(), "Decode complete scene")
	check(scene.document.uid == doc.uid and scene.document.ids() == doc.ids(), "Scene identity and node order preserved")
	for id in doc.ids(): check(NodeCodec.encode(scene.document.node(id)) == NodeCodec.encode(doc.node(id)), "Scene roundtrip preserves " + id)
	var reordered := {}
	for id in ["terrain", "grid", "image", "map", "signal", "event", "trigger", "semantic", "dynamicEntity", "staticEntity", "entity"]:
		reordered[id] = sources[id]
	for id in doc.ids():
		if not reordered.has(id): reordered[id] = sources[id]
	var ordered := NodeCodec.decode_scene(doc.uid, reordered, files)
	check(ordered.document.ids() == doc.ids(), "Fixed nodes retain registry order even when input order differs")
	check(scene.document.node("terrain").props.collision_layer == 1 << 31, "32nd layer bit survives scene decode")
	check(scene.document.node("terrain").props.collision_mask == 4294967295, "Full 32-bit mask survives scene decode")
	for field in NodeCodec.FIELDS:
		var value := NodeCodec.encode(doc.node("map"))
		value.erase(field)
		_reject(value, "NODE_SCHEMA", "Outer field required: " + field)
	var value := NodeCodec.encode(doc.node("map"))
	value.extra = true
	_reject(value, "NODE_SCHEMA", "Unknown outer field rejected")
	for version in [6, 8, 7.0, "7", null]:
		value = NodeCodec.encode(doc.node("map"))
		value.version = version
		_reject(value, "VERSION", "Unsupported version rejected")
	var unsupported := NodeCodec.encode(doc.node("grid"))
	unsupported.version = 6
	unsupported.properties.columns = 10000
	unsupported.properties.rows = 2
	var old_node := NodeCodec.parse_node(NodeCodec.write(unsupported))
	check(old_node.node == null and old_node.diagnostics.size() == 1 and old_node.diagnostics[0].code == "VERSION" and old_node.diagnostics[0].message == "仅支持 sim-node 格式版本 7", "Version six produces only the exact version diagnostic before invalid grid rules")
	value = NodeCodec.encode(doc.node("map"))
	value.format = "other"
	_reject(value, "FORMAT", "Wrong format rejected")
	value = NodeCodec.encode(doc.node("map"))
	value.type = "Unknown"
	_reject(value, "NODE_TYPE", "Unknown node type rejected")
	for field in ["id", "type", "parent"]:
		value = NodeCodec.encode(doc.node("map"))
		value[field] = 1
		_reject(value, "NODE_SCHEMA", "Identity must be string: " + field)
	for source in ["null", "[]", "1"]:
		var result := NodeCodec.parse_node(source)
		check(result.node == null and _has(result.diagnostics, "NODE_SCHEMA"), "Node must be object")
	for source in ["{broken}", "{\"id\":1,\"id\":2}"]:
		var result := NodeCodec.parse_node(source)
		check(result.node == null and _has(result.diagnostics, "JSON_SYNTAX"), "Strict syntax rejected by codec")
	for field in ["id", "type", "parent"]:
		value = NodeCodec.encode(doc.node("map"))
		value = NodeCodec.encode(NodeTypes.new_node(&"character", "map", "dynamicEntity")) if field == "type" else value
		if field != "type": value[field] = "changed"
		var parsed := NodeCodec.parse_node(JSON.stringify(value))
		var tx := SceneTransaction.new(doc, "Apply text")
		tx.replace_node(parsed.node)
		check(_has(tx.validate(), "IMMUTABLE_IDENTITY"), "Parsed text identity cannot change: " + field)
	var wrong_id := sources.duplicate()
	value = NodeCodec.encode(doc.node("grid"))
	value.id = "other"
	wrong_id.grid = JSON.stringify(value)
	scene = NodeCodec.decode_scene(doc.uid, wrong_id, files)
	check(scene.document == null and _has(scene.diagnostics, "NODE_ID"), "Manifest key must match node id")
	var broken := sources.duplicate()
	broken.grid = "{broken grid}"
	broken.image = "{broken image}"
	scene = NodeCodec.decode_scene(doc.uid, broken, files)
	check(scene.document == null and scene.diagnostics.size() == 2, "All independent parse errors reported; no partial document")
	for diagnostic in scene.diagnostics:
		check(diagnostic.scene_uid == doc.uid and diagnostic.file == files[diagnostic.node_id], "Scene diagnostics carry stable identity and file")
	var missing := sources.duplicate()
	missing.erase("grid")
	check(_has(NodeCodec.decode_scene(doc.uid, missing, files).diagnostics, "MISSING_NODE"), "Incomplete scene rejected")
	var bad_ref := sources.duplicate()
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.destroy_event_trigger = "missing"
	bad_ref.terrain = JSON.stringify(value, "\t", false, true)
	scene = NodeCodec.decode_scene(doc.uid, bad_ref, files)
	check(scene.document == null and _has(scene.diagnostics, "NODE_REFERENCE"), "Cross-node reference rejected at decode boundary")
	check(scene.diagnostics[0].field == "properties.destroy_event_trigger" and scene.diagnostics[0].line == _line(bad_ref.terrain, "\"destroy_event_trigger\""), "Cross-node diagnostic points at the reference property")
	value = NodeCodec.encode(doc.node("map"))
	value.properties.name = ""
	var raw := JSON.stringify(value, "\t", false, true)
	var result := NodeCodec.parse_node(raw, "map.json")
	check(result.diagnostics[0].field == "properties.name" and result.diagnostics[0].line == _line(raw, "\"name\""), "Top-level property line is exact")
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.opacity = -0.25
	raw = JSON.stringify(value, "\t", false, true)
	result = NodeCodec.parse_node(raw)
	check(result.diagnostics[0].field == "properties.opacity" and result.diagnostics[0].line == _line(raw, "\"opacity\""), "Flat terrain property line is exact")
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.opacity = "bad-opacity"
	raw = NodeCodec.write({"metadata": {"opacity": "unrelated"}, "node": value})
	var nested := StrictJson.parse(raw)
	check(nested.lines["node.properties.opacity"] == _line(raw, "bad-opacity"), "Repeated field names in separate objects have independent line paths")
	value = NodeCodec.encode(doc.node("terrain"))
	value.properties.cells[0][1] = "bad-coordinate"
	raw = JSON.stringify(value, "\t", false, true)
	result = NodeCodec.parse_node(raw)
	check(result.diagnostics[0].field == "properties.cells[0][1]" and result.diagnostics[0].line == _line(raw, "bad-coordinate"), "Cell array component line is exact")
	check(NodeCodec.field_line({"": 1, "properties": 7}, "properties.missing.deep[0]") == 7, "Missing field uses nearest parent line")
	check(NodeCodec.field_line({}, "properties.x") == 1, "Empty line table terminates with line 1")
	check(NodeCodec.field_line({"unrelated": 7}, "properties.x") == 1, "Line table without matching parent or root defaults to line 1")
	check(NodeCodec.field_line({"properties": 7}, "properties.x") == 7, "Nearest parent works without a root entry")
	var outlined := NodeCodec.outline({"map": sources.map, "terrain": "{broken}", "future": "{\"id\":\"future\",\"type\":\"unregistered\",\"parent\":\"staticEntity\",\"properties\":null}", "invalid": "{\"id\":1,\"type\":\"terrain\",\"parent\":\"map\"}"})
	check(outlined[0].ok and outlined[0].type == "Map", "Outline reads actual identity")
	check(not outlined[1].ok and outlined[1].type.is_empty() and outlined[1].parent.is_empty(), "Broken outline never infers type from filename")
	check(outlined[2].ok and outlined[2].type == "unregistered" and outlined[2].parent == "staticEntity", "Outline ignores property schema and preserves declared unknown type")
	check(not outlined[3].ok, "Outline requires typed outer identity")
	var mismatched := NodeCodec.outline({"terrain-file": sources.terrain})[0]
	check(mismatched.id == "terrain-file" and not mismatched.ok and mismatched.type.is_empty() and mismatched.parent.is_empty(), "Outline preserves manifest identity and clears metadata when declared id differs")
	check(_sources(doc) == sources, "Rejected text and scene decoding never modify source model")
	for id in ["terrain", "detection", "jump"]:
		var older := NodeCodec.encode(doc.node(id))
		var fields: Array = ["independent_occupy"] if id == "terrain" else (["visible", "cells", "faction", "opacity", "color", "collision_mask", "enemy_enter_event_trigger", "enemy_exit_event_trigger"] if id == "detection" else ["start", "end", "quota_cost"])
		for field in fields: older.properties.erase(field)
		var defaulted := NodeCodec.parse_node(NodeCodec.write(older), "older.json", true)
		check(defaulted.node != null and defaulted.warnings.size() == fields.size(), "Current disk node with missing fields fills every new property: " + id)
		for field in fields: check(defaulted.node.props[field] == NodeTypes.spec(defaulted.node.type, field).default, "Registered defaults match: " + id + "." + field)
		check(_has(NodeCodec.parse_node(NodeCodec.write(older)).diagnostics, "MISSING_PROPERTY"), "A normal draft still rejects missing new fields: " + id)
	var bad_jump := sources.duplicate()
	var outside := NodeCodec.encode(doc.node("jump"))
	outside.properties.end = [10, 0]
	bad_jump.jump = NodeCodec.write(outside)
	var endpoint_error := NodeCodec.decode_scene(doc.uid, bad_jump, files)
	check(endpoint_error.document == null and endpoint_error.diagnostics.size() == 1 and endpoint_error.diagnostics[0].code == "CELL_RANGE"
		and endpoint_error.diagnostics[0].field == "properties.end" and endpoint_error.diagnostics[0].line == _line(bad_jump.jump, '"end"'), "Endpoint range error points to its exact text field and line")
	var camera := NodeCodec.encode(doc.node("camera"))
	var missing_camera := camera.duplicate(true)
	for field in missing_camera.properties.keys():
		if field not in ["name", "visible"]: missing_camera.properties.erase(field)
	var filled := NodeCodec.parse_node(NodeCodec.write(missing_camera), "camera.json", true)
	check(filled.node != null and filled.warnings.size() == 13 and filled.node.props.position == Vector2i.ZERO and filled.node.props.collision_layer == 4 and filled.node.props.independent_occupy, "Missing camera receives all defaults and individual warnings")
	filled.node.props.detection_action[0].cells[Vector2i.ONE] = true
	check(NodeTypes.spec(&"camera", "detection_action").default[0].cells.is_empty(), "Missing camera frame defaults do not alias registry containers")
	check(_has(NodeCodec.parse_node(NodeCodec.write(missing_camera)).diagnostics, "MISSING_PROPERTY"), "Normal camera draft cannot omit new fields")
	var invalid_camera := camera.duplicate(true)
	invalid_camera.properties.detection_action.append({"ticks": 1, "cells": [[1, 1], [2, 2], [3, 3], [10, 0]]})
	var frame_sources := sources.duplicate()
	frame_sources.camera = NodeCodec.write(invalid_camera)
	var frame_error := NodeCodec.decode_scene(doc.uid, frame_sources, files)
	check(frame_error.document == null and frame_error.diagnostics[0].field == "properties.detection_action[2].cells[3]" and frame_error.diagnostics[0].line == _line(frame_sources.camera, "[10, 0]"), "Out-of-grid frame cell diagnostic has exact nested path and line")
	invalid_camera.properties.detection_action[2].cells[3] = ["invalid-frame-coordinate", 0]
	var bad_text := NodeCodec.write(invalid_camera)
	var bad_parse := NodeCodec.parse_node(bad_text)
	check(bad_parse.node == null and bad_parse.diagnostics[0].field == "properties.detection_action[2].cells[3][0]" and bad_parse.diagnostics[0].line == _line(bad_text, "invalid-frame-coordinate"), "Frame decode error locates the nested component and line")
	var decoded_camera := NodeCodec.decode_scene(doc.uid, sources, files).document.node("camera")
	check(decoded_camera.props.detection_action.is_read_only() and decoded_camera.props.detection_action[0].is_read_only() and decoded_camera.props.detection_action[0].cells.is_read_only(), "Disk decode freezes all frame containers")
	var list_node := NodeCodec.encode(doc.node("eventTrigger"))
	var defaulted_list := list_node.duplicate(true)
	defaulted_list.properties.erase("events")
	var filled_list := NodeCodec.parse_node(NodeCodec.write(defaulted_list), "event.json", true)
	check(filled_list.node != null and filled_list.warnings.size() == 1 and filled_list.node.props.events.is_empty(), "Missing current-version event list defaults with one warning")
	filled_list.node.props.events.append("passEvent")
	check(NodeTypes.spec(&"eventTrigger", "events").default.is_empty(), "Default-filled reference list does not alias the registry")
	var frozen_list := NodeCodec.decode_scene(doc.uid, sources, files).document.node("eventTrigger")
	check(frozen_list.props.events == ["signalEvent", "passEvent"] and frozen_list.props.events.is_read_only(), "Decoded event references retain order and freeze")
	for invalid in ["missing", "noticeCli", "signalEvent", 123, "bad:id"]:
		var candidate := list_node.duplicate(true)
		candidate.properties.events = ["signalEvent", invalid]
		var text := NodeCodec.write(candidate)
		var candidates := sources.duplicate()
		candidates.eventTrigger = text
		var rejected := NodeCodec.decode_scene(doc.uid, candidates, files)
		var lines := StrictJson.parse(text).lines
		check(rejected.document == null and rejected.diagnostics[0].field == "properties.events[1]" and rejected.diagnostics[0].line == lines["properties.events[1]"], "Reference item schema/type/existence failure has exact path and line")
	var new_sources := _sources(doc)
	var signal_node := NodeCodec.encode(doc.node("signalEvent"))
	var signal_cases := [
		[{"target": "missing", "payload": {"message": "ok"}}, "properties.signals[0].target"],
		[{"target": "object", "payload": {"message": "ok"}}, "properties.signals[0].target"],
		[{"target": "noticeCli", "payload": {"message": " "}}, "properties.signals[0].payload.message"],
		[{"target": "noticeCli", "payload": {"message": "x\ny"}}, "properties.signals[0].payload.message"],
		[{"target": "noticeCli", "payload": {"message": "x".repeat(257)}}, "properties.signals[0].payload.message"],
		[{"target": "noticeCli", "payload": {"message": true}}, "properties.signals[0].payload.message"],
		[{"target": "noticeCli", "payload": {}}, "properties.signals[0].payload.message"],
		[{"target": "noticeCli", "payload": {"message": "x", "extra": "bad"}}, "properties.signals[0].payload"],
		[{"target": "noticeCli"}, "properties.signals[0].payload"],
		[{"payload": {}}, "properties.signals[0].target"],
		[{"target": "noticeCli", "payload": {}, "extra": 0}, "properties.signals[0].payload"]]
	for case in signal_cases:
		var candidate := signal_node.duplicate(true)
		candidate.properties.signals = [case[0]]
		var text := NodeCodec.write(candidate)
		var inputs := new_sources.duplicate()
		inputs.signalEvent = text
		var rejection := NodeCodec.decode_scene(doc.uid, inputs, files)
		check(rejection.document == null and rejection.diagnostics[0].field == case[1] and rejection.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, case[1]), "Signal structure/target/payload failure has the precise nested path and source line")
	var custom_node := NodeCodec.encode(doc.node("object"))
	for case in [[{"key": "", "value": "x"}, "key"], [{"key": "x ", "value": "x"}, "key"], [{"key": "x", "value": "a\nb"}, "value"], [{"key": "x"}, "value"], [{"key": "x", "value": "y", "extra": 0}, "key"]]:
		var candidate := custom_node.duplicate(true)
		candidate.properties.custom_properties = [case[0]]
		var text := NodeCodec.write(candidate)
		var rejected := NodeCodec.parse_node(text)
		var path: String = "properties.custom_properties[0]." + case[1]
		check(rejected.node == null and rejected.diagnostics[0].field == path and rejected.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, path), "Custom key/value error retains the exact nested field and source line")
	var decoded_new := NodeCodec.decode_scene(doc.uid, new_sources, files).document
	check(decoded_new.node("object").props.custom_properties[0].is_read_only() and decoded_new.node("signalEvent").props.signals[0].payload.is_read_only(), "Disk decoding freezes nested custom and signal fields")
	for id in ["object", "signalEvent"]:
		var candidate := NodeCodec.encode(doc.node(id))
		var property := "custom_properties" if id == "object" else "signals"
		candidate.properties.erase(property)
		var defaulted := NodeCodec.parse_node(NodeCodec.write(candidate), "current-missing.json", true)
		check(defaulted.node != null and defaulted.warnings.size() == 1 and defaulted.node.props[property] == [], "Missing new current-version container receives an individual default warning")
		defaulted.node.props[property].append({})
		check(NodeTypes.spec(defaulted.node.type, property).default.is_empty(), "New container defaults are independent writable candidates")
	var extra_output := NodeCodec.encode(doc.node("noticeCli"))
	extra_output.id = "noticeCli_2"
	extra_output.properties.name = "second output"
	var counted := new_sources.duplicate()
	counted.noticeCli_2 = NodeCodec.write(extra_output)
	check(_has(NodeCodec.decode_scene(doc.uid, counted, files).diagnostics, "NODE_COUNT"), "A second output in disk sources is rejected without a replacement model")
	# Action ordering and nested diagnostics retain the original source item index.
	var action_cases := [
		[[{"name": "wait", "quota": 1}, {"name": "unknown"}], "properties.actions[1].name"],
		[[{"name": "wait", "quota": 1}, {"name": "wait", "quota": 2}], "properties.actions[1].name"],
		[[{"name": "wait", "quota": 1}, {"name": "destroy", "quota": 2}], "properties.actions[1].quota"],
		[[{"name": "wait"}], "properties.actions[0].quota"],
		[[{"name": "wait", "quota": 1, "extra": 2}], "properties.actions[0].quota"],
		[[{"name": "wait", "quota": 0}], "properties.actions[0].quota"],
		[[{"name": "wait", "quota": 101}], "properties.actions[0].quota"],
		[[{"name": "wait", "quota": 1.5}], "properties.actions[0].quota"],
		[[{"name": "wait", "quota": true}], "properties.actions[0].quota"],
		[[{"name": "up", "quota": 1}], "properties.actions[1].name"]]
	for case in action_cases:
		var item := NodeCodec.encode(doc.node("character"))
		item.properties.actions = case[0]
		var text := NodeCodec.write(item)
		var parsed := NodeCodec.parse_node(text)
		check(parsed.node == null and parsed.diagnostics.size() == 1 and parsed.diagnostics[0].field == case[1] and parsed.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, case[1]), "Action error points to the original row/field and source line")
	var action_source := NodeCodec.encode(doc.node("character"))
	action_source.properties.actions = [{"quota": 4, "name": "pick"}, {"name": "wait", "quota": 3}, {"name": "destroy"}]
	var ordered_actions := NodeCodec.parse_node(NodeCodec.write(action_source)).node
	check(ordered_actions.props.actions == [{"name": "wait", "quota": 3}, {"name": "pick", "quota": 4}, {"name": "destroy"}] and NodeCodec.text(ordered_actions) == NodeCodec.text(NodeCodec.parse_node(NodeCodec.text(ordered_actions)).node), "Unordered actions decode canonically and save byte-stably")
	var duplicate_sources := _sources(doc)
	var second_character := NodeTypes.new_node(&"character", "second_character", "dynamicEntity")
	second_character.props.name = "second character"
	second_character.props.position = Vector2i(5, 3)
	second_character.props.action_priority = doc.node("character").props.action_priority
	duplicate_sources[second_character.id] = NodeCodec.text(second_character)
	var duplicate_scene := NodeCodec.decode_scene(doc.uid, duplicate_sources, {})
	check(duplicate_scene.document == null and duplicate_scene.diagnostics.size() == 2, "Duplicate unique values reject the entire scene")
	for issue in duplicate_scene.diagnostics:
		check(issue.code == "UNIQUE_VALUE" and issue.field == "properties.action_priority" and issue.line == NodeCodec.field_line(StrictJson.parse(duplicate_sources[issue.node_id]).lines, issue.field), "Both duplicate priorities have their own exact source line")
	var missing_actions := NodeCodec.encode(doc.node("character"))
	missing_actions.properties.erase("actions")
	var default_actions := NodeCodec.parse_node(NodeCodec.write(missing_actions), "character.json", true)
	check(default_actions.node != null and default_actions.warnings.size() == 1 and default_actions.warnings[0].code == "PROPERTY_DEFAULTED" and default_actions.node.props.actions == NodeTypes.spec(&"character", "actions").default and not is_same(default_actions.node.props.actions, NodeTypes.spec(&"character", "actions").default), "Missing action list defaults with warning and a separate container")

	_interaction_rules()
	_canonical_and_defaults()
	finish("Node codec")

func _interaction_rules() -> void:
	var doc := _document()
	var encoded := NodeCodec.encode(doc.node("map"))
	check(encoded.version == 7 and NodeCodec.parse_node(NodeCodec.write(encoded)).node.props == doc.node("map").props, "Nondefault selected and unselected rule settings roundtrip in v7 node text")
	for field in ["interaction_rule", "capture_catcher", "fps_health", "fps_attack_quota", "fps_attack_damage"]: encoded.properties.erase(field)
	var text := NodeCodec.write(encoded)
	var parsed := NodeCodec.parse_node(text, "map.json", true)
	check(parsed.node != null and parsed.warnings.size() == 5 and parsed.node.props.interaction_rule == "none" and parsed.node.props.fps_health == 4, "A current v7 disk Map fills all five rule settings and reports individual warnings")
	check(parsed.warnings.all(func(issue: Diagnostic) -> bool: return issue.code == "PROPERTY_DEFAULTED" and issue.file == "map.json" and issue.field.begins_with("properties.") and issue.line == NodeCodec.field_line(StrictJson.parse(text).lines, "properties")) and NodeCodec.parse_node(text).diagnostics.size() == 5, "Disk default warnings have exact paths/lines while ordinary Script still refuses missing fields")
	encoded = NodeCodec.encode(doc.node("map"))
	encoded.properties.fps_attack_damage = 101
	text = NodeCodec.write(encoded)
	var rejected := NodeCodec.parse_node(text, "map.json")
	check(rejected.node == null and rejected.diagnostics[0].field == "properties.fps_attack_damage" and rejected.diagnostics[0].line == NodeCodec.field_line(StrictJson.parse(text).lines, "properties.fps_attack_damage"), "Invalid Map rule text locates the precise registered field and line")
