## Adversarial schema, cross-reference and lossless persistence verification.
extends SceneTree

var checks := 0
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _map() -> Dictionary:
	var m := {"name": "编译测试", "image_path": "assets/test.png", "image_size": Vector2(200, 100), "image_offset": Vector2(-5, 2.5),
		"w": 20, "h": 10, "cell": 10.0, "cell_m": 2.0, "meters_per_pixel": 0.2, "grid_visible": true, "visibility": {}, "scene_items": [],
		"measure_start": Vector2(10, 10), "measure_end": Vector2(110, 10), "real_length_m": 20.0}
	SceneCodec.ensure_identity(m)
	return m

func _documents(m: Dictionary) -> Array[Dictionary]:
	var docs: Array[Dictionary] = []
	for key in SceneCodec.node_keys(m): docs.append(SceneCodec.encode_node(m, key))
	return docs

func _has(result: Dictionary, code: String, node: String = "") -> bool:
	for diagnostic in result.get("diagnostics", []):
		if diagnostic.code == code and (node.is_empty() or diagnostic.node_id == node): return true
	return false

func _reject(m: Dictionary, key: String, doc: Dictionary, code: String, message: String) -> Dictionary:
	var snapshot := m.duplicate(true)
	var result := SceneCodec.compile_node(JSON.stringify(doc, "\t"), m, key, "/project/nodes/" + key + ".json")
	_check(not result.ok and result.map.is_empty() and _has(result, code), message)
	_check(m == snapshot, "Rejected candidate cannot mutate live map: " + message)
	for diagnostic in result.diagnostics:
		_check(diagnostic.severity == "error" and diagnostic.scene_uid == m.scene_uid and diagnostic.node_key == diagnostic.node_id and diagnostic.path == diagnostic.file and diagnostic.line >= 1, "Diagnostic has navigable node/file/line aliases")
	return result

func _init() -> void:
	var m := _map()
	var uid: String = m.scene_uid
	_check(uid.length() == 36 and uid[14] == "4" and uid[19] in "89ab" and SceneCodec.ensure_identity(m) == uid, "Scene receives stable RFC4122 v4 UUID")
	_check(SceneCodec.normalize_key("") == "map", "UI root selection maps to canonical map key")
	_check(SceneCodec.node_keys(m) == SceneCodec.FIXED_KEYS, "All nine scene nodes have text documents")
	_check(SceneCodec.validate_map(m).is_empty(), "Calibrated map validates without Texture2D")
	for layer in MapLayers.NODE_TYPES:
		for type_name in MapLayers.NODE_TYPES[layer]:
			var item := MapLayers.add_item(m, layer, type_name)
			_check(not item.is_empty(), "Current node type registered: " + type_name)
	var terrain := MapLayers.find_item(m, "item:terrain")
	TerrainRegion.set_preset(terrain, "ground_preset", m)
	terrain.terrain_cells = {Vector2i(0, 0): true, Vector2i(10, 2): true, Vector2i(100, 100): true}
	terrain.terrain_attributes.ground_preset.color = Color(0.1, 0.25, 0.8)
	terrain.terrain_attributes.ground_preset.collision_layer = 2147483648
	terrain.terrain_attributes.ground_preset.destroy_event_trigger = "eventTrigger"
	terrain.terrain_attributes.wall_preset = TerrainPresets.attributes("wall_preset")
	terrain.terrain_attributes.wall_preset.destroy_event_trigger = "eventTrigger"
	terrain.terrain_attributes.wall_preset.opacity = 0.42
	terrain.terrain_revision = 91
	m.visibility.entity = false
	m.visibility["item:object"] = false
	_check(SceneCodec.validate_map(m).is_empty(), "All supported nodes and inactive terrain copies validate")
	var original := m.duplicate(true)
	var docs := _documents(m)
	_check(m == original, "Encoding cannot instantiate or mutate terrain templates")
	var loaded := SceneCodec.decode_scene(docs, uid)
	_check(loaded.ok, "All node types and all retained terrain presets decode")
	if loaded.ok:
		_check(loaded.map.image_path == m.image_path and loaded.map.image_offset == m.image_offset and loaded.map.measure_start == m.measure_start and loaded.map.real_length_m == m.real_length_m, "Basemap offset, calibration and path roundtrip")
		_check(not loaded.map.has("image_texture") and MapLayers.find_item(loaded.map, "item:terrain").terrain_revision != 91, "Texture and renderer revisions are excluded from documents")
		_check(_documents(loaded.map) == docs, "Canonical documents roundtrip losslessly across Vector2i/Color conversions")
		_check(MapLayers.find_item(loaded.map, "item:terrain").terrain_cells.has(Vector2i(100, 100)), "Coordinates beyond resized grid remain saved")
	var absolute := SceneCodec.decode_scene(docs, uid, "/project")
	_check(absolute.ok and absolute.map.image_path == "/project/assets/test.png", "Project-relative asset paths resolve when decoding")
	var map_doc := SceneCodec.encode_node(m, "map")
	map_doc.properties.name = "新的名称"
	var successful := SceneCodec.compile_node(JSON.stringify(map_doc), m, "", "/project/map.json")
	_check(successful.ok and successful.map.name == "新的名称" and m.name == "编译测试", "Successful compile returns independent candidate for Inspector synchronization")
	if successful.ok:
		successful.map.scene_items[0].name = "independent"
		_check(m.scene_items[0].name != "independent", "Candidate deeply isolates nested nodes")
	for malformed in ["{\n\t\"format\": \"sim-node\",\n\t}", "{\"x\":1,\"x\":2}", "{\"x\":1,\"\\u0078\":2}", "[1,]", "{\"x\":01}", "{\"x\":.1}", "{\"x\":1.}", "{\"x\":+1}", "{\"x\":NaN}", "{\"x\":undefined}", "{\"x\":\"a\nb\"}", "{\"x\":\"\\q\"}", "{} extra", ""]:
		var result := SceneCodec.compile_node(malformed, m, "map", "/project/map.json")
		_check(not result.ok and _has(result, "JSON_SYNTAX") and m == original, "Reject nonportable/ambiguous JSON without mutation: " + malformed.replace("\n", " "))
	var multiline := SceneCodec.compile_node("{\n\t\"format\": \"sim-node\",\n\t}", m, "map", "/project/map.json")
	_check(multiline.diagnostics[0].line == 3 and multiline.diagnostics[0].file == "/project/map.json", "Syntax diagnostics locate actual error line")
	for value in ["null", "[]", "true", "1", "\"map\""]:
		_check(_has(SceneCodec.compile_node(value, m, "map"), "DOCUMENT_TYPE"), "Document root rejects non-object: " + value)
	for identity in ["id", "type", "parent"]:
		var doc := SceneCodec.encode_node(m, "map")
		doc[identity] = "changed"
		_reject(m, "map", doc, "IMMUTABLE_IDENTITY", "Reject immutable identity mutation: " + identity)
	for field in SceneCodec.ENVELOPE_KEYS:
		var doc := SceneCodec.encode_node(m, "map")
		doc.erase(field)
		_reject(m, "map", doc, "MISSING_PROPERTY", "Reject missing envelope field: " + field)
	for version in [null, true, "1", 2, 1.5]:
		var doc := SceneCodec.encode_node(m, "map")
		doc.version = version
		_reject(m, "map", doc, "VERSION", "Reject invalid schema version: " + str(version))
	for props in [null, [], "name", 42]:
		var doc := SceneCodec.encode_node(m, "map")
		doc.properties = props
		_reject(m, "map", doc, "PROPERTY_TYPE", "Reject non-object properties: " + str(props))
	var unknown := SceneCodec.encode_node(m, "map")
	unknown.script = "unsupported"
	_reject(m, "map", unknown, "UNKNOWN_PROPERTY", "Unknown envelope property rejected")
	unknown = SceneCodec.encode_node(m, "map")
	unknown.properties.nmae = "typo"
	_reject(m, "map", unknown, "UNKNOWN_PROPERTY", "Unknown property spelling rejected")
	for value in [null, "false", 0, []]:
		var doc := SceneCodec.encode_node(m, "map")
		doc.properties.visible = value
		_reject(m, "map", doc, "PROPERTY_TYPE", "Visibility requires exact bool")
	for value in ["", "  ", "line\nbreak", null, 12]:
		var doc := SceneCodec.encode_node(m, "map")
		doc.properties.name = value
		_reject(m, "map", doc, "PROPERTY_RANGE", "Name requires nonblank single-line string")
	var named := SceneCodec.encode_node(m, "item:object")
	named.properties.name = "entrance"
	var duplicate := _reject(m, "item:object", named, "DUPLICATE_NAME", "Duplicate display names rejected")
	_check(_has(duplicate, "DUPLICATE_NAME", "item:object") and _has(duplicate, "DUPLICATE_NAME", "item:entrance"), "Duplicate name diagnostics mark both nodes")
	for value in [0, -1, 1.5, true, "20", null, 10001]:
		var doc := SceneCodec.encode_node(m, "grid")
		doc.properties.w = value
		_reject(m, "grid", doc, "PROPERTY_RANGE", "Grid dimension requires bounded positive integer")
	var over_limit := SceneCodec.encode_node(m, "grid")
	over_limit.properties.w = 101
	over_limit.properties.h = 100
	_reject(m, "grid", over_limit, "GRID_LIMIT", "Total grid cell budget enforced")
	var inconsistent := SceneCodec.encode_node(m, "grid")
	inconsistent.properties.cell = 11
	_reject(m, "grid", inconsistent, "CALIBRATION", "Reject inconsistent pixel/meters calibration")
	for value in [null, [0, 100], [200], [200, "100"], [200, 100, 1]]:
		var doc := SceneCodec.encode_node(m, "image")
		doc.properties.image_size = value
		_reject(m, "image", doc, "PROPERTY_TYPE", "Basemap dimensions require two positive finite numbers")
	var missing_measure := SceneCodec.encode_node(m, "image")
	missing_measure.properties.erase("measure_end")
	_reject(m, "image", missing_measure, "CALIBRATION", "Measurement fields required together")
	var equal_measure := SceneCodec.encode_node(m, "image")
	equal_measure.properties.measure_end = equal_measure.properties.measure_start
	_reject(m, "image", equal_measure, "CALIBRATION", "Zero-length measurement rejected")
	var outside_measure := SceneCodec.encode_node(m, "image")
	outside_measure.properties.measure_end = [201, 10]
	_reject(m, "image", outside_measure, "CALIBRATION", "Out-of-image measurement rejected")
	for cells in [null, [[0, -1]], [[0.5, 0]], [[2147483648, 0]], [[0, 0], [0, 0]], [[0]], [[0, true]], [[0, "0"]]]:
		var doc := SceneCodec.encode_node(m, "item:terrain")
		doc.properties.terrain_cells = cells
		var result := SceneCodec.compile_node(JSON.stringify(doc), m, "item:terrain")
		_check(not result.ok and m == original, "Invalid/duplicate terrain coordinate rejected: " + str(cells))
	for value in [-1, 4294967296, 1.5, true, "1", null]:
		var doc := SceneCodec.encode_node(m, "item:terrain")
		doc.properties.terrain_attributes.ground_preset.collision_layer = value
		_reject(m, "item:terrain", doc, "PROPERTY_RANGE", "Collision layer requires unsigned 32-bit integer")
	var bits := SceneCodec.encode_node(m, "item:terrain")
	bits.properties.terrain_attributes.ground_preset.collision_mask = 4294967295
	var bits_result := SceneCodec.compile_node(JSON.stringify(bits), m, "item:terrain")
	_check(bits_result.ok and MapLayers.find_item(bits_result.map, "item:terrain").terrain_attributes.ground_preset.collision_mask == 4294967295, "Full unsigned 32-bit bitmask roundtrips exactly")
	var inactive := SceneCodec.encode_node(m, "item:terrain")
	inactive.properties.terrain_attributes.wall_preset.destroy_event_trigger = "camera"
	_reject(m, "item:terrain", inactive, "EVENT_REFERENCE", "Inactive terrain preset references are checked")
	for reference in ["missing", "object", "timer", "eventTrigger_99"]:
		var doc := SceneCodec.encode_node(m, "item:terrain")
		doc.properties.terrain_attributes.ground_preset.destroy_event_trigger = reference
		_reject(m, "item:terrain", doc, "EVENT_REFERENCE", "Event reference requires existing eventTrigger in same scene")
	var color_doc := SceneCodec.encode_node(m, "item:terrain")
	color_doc.properties.terrain_attributes.ground_preset.color = [0, 0, 2]
	_reject(m, "item:terrain", color_doc, "PROPERTY_RANGE", "RGB color range enforced")
	var attr_doc := SceneCodec.encode_node(m, "item:terrain")
	attr_doc.properties.terrain_attributes.wall_preset.erase("priority")
	_reject(m, "item:terrain", attr_doc, "MISSING_PROPERTY", "Inactive preset properties are complete schemas")
	var second := MapLayers.add_item(m, "staticEntity", "terrain")
	TerrainRegion.set_preset(second, "ground_preset", m)
	second.terrain_attributes.ground_preset.collision_layer = 1
	second.terrain_cells = {Vector2i(100, 100): true}
	var conflict_doc := SceneCodec.encode_node(m, "item:terrain_2")
	conflict_doc.properties.terrain_attributes.ground_preset.collision_layer = 2147483648
	var conflict := _reject(m, "item:terrain_2", conflict_doc, "TERRAIN_OVERLAP", "Retained coordinates participate in terrain occupancy validation")
	_check(_has(conflict, "TERRAIN_OVERLAP", "item:terrain") and _has(conflict, "TERRAIN_OVERLAP", "item:terrain_2"), "Overlap diagnostics mark both colliding terrain nodes")
	var removed := _documents(m)
	removed.remove_at(2)
	_check(_has(SceneCodec.decode_scene(removed, uid), "MISSING_NODE", "grid"), "Decode rejects missing fixed node")
	var duplicated := _documents(m)
	duplicated.append(duplicated[0])
	_check(_has(SceneCodec.decode_scene(duplicated, uid), "DUPLICATE_ID", "map"), "Decode rejects duplicate node files")
	var mismatched := _documents(m)
	mismatched[-1].parent = "signal"
	_check(_has(SceneCodec.decode_scene(mismatched, uid), "NODE_TYPE"), "Decode rejects item type/parent mismatch")
	var traversal := _documents(m)
	traversal[1].properties.image_path = "../outside.png"
	_check(_has(SceneCodec.decode_scene(traversal, uid, "/project"), "ASSET_PATH", "image"), "Relative asset traversal rejected")
	var permissive := _documents(m)
	permissive[0]._file = "/project/map.json"
	permissive[0]._text = "{\"x\":1,}"
	_check(_has(SceneCodec.decode_scene(permissive, uid), "JSON_SYNTAX", "map"), "Decode enforces strict JSON even if storage parser was permissive")
	_check(_has(SceneCodec.decode_scene(_documents(m), "not-a-uuid"), "SCENE_IDENTITY"), "Invalid scene UUID rejected during load")
	var duplicate_runtime := m.duplicate(true)
	duplicate_runtime.scene_items.append(duplicate_runtime.scene_items[0].duplicate(true))
	_check(not SceneCodec.validate_map(duplicate_runtime).is_empty(), "Runtime duplicate identities rejected before saving")
	var semantic := SceneCodec.encode_node(m, "map")
	semantic.properties.name = ""
	var semantic_result := SceneCodec.compile_node(JSON.stringify(semantic, "\t", false), m, "map", "/project/map.json")
	_check(semantic_result.diagnostics[0].line > 1 and semantic_result.diagnostics[0].field == "properties.name", "Semantic diagnostics locate editable property line")
	var new_image := SceneCodec.encode_node(m, "image")
	var new_grid := SceneCodec.encode_node(m, "grid")
	new_image.properties.real_length_m = 40.0
	new_grid.properties.meters_per_pixel = 0.4
	new_grid.properties.cell = 5.0
	_check(not SceneCodec.compile_node(JSON.stringify(new_image), m, "image").ok and not SceneCodec.compile_node(JSON.stringify(new_grid), m, "grid").ok, "Coupled calibration drafts cannot be partially committed")
	var jointly := SceneCodec.compile_scene({"image": JSON.stringify(new_image), "grid": JSON.stringify(new_grid)}, m, {"image": "/project/image.json", "grid": "/project/grid.json"}, "/project")
	_check(jointly.ok and jointly.map.real_length_m == 40.0 and jointly.map.cell == 5.0 and jointly.map.image_path == "/project/assets/test.png" and m.real_length_m == 20.0, "Coupled multi-node drafts apply atomically and resolve relative assets")
	var invalid_sources := {"map": "{", "grid": "[1,]"}
	var invalid_joint := SceneCodec.compile_scene(invalid_sources, m, {"map": "/project/map.json", "grid": "/project/grid.json"})
	_check(not invalid_joint.ok and _has(invalid_joint, "JSON_SYNTAX", "map") and _has(invalid_joint, "JSON_SYNTAX", "grid"), "Multi-node compilation reports independent syntax failures together")
	_check(_has(SceneCodec.compile_scene({"missing": "{}"}, m), "NODE_NOT_FOUND"), "Combined drafts cannot create undeclared node identities")
	_check(_has(SceneCodec.compile_scene({"map": null}, m), "DOCUMENT_TYPE"), "Combined drafts require string source text")
	_check(_has(SceneCodec.compile_scene({"map": SceneCodec.node_text(m, "map"), "": SceneCodec.node_text(m, "map")}, m), "DUPLICATE_ID"), "Normalized duplicate draft keys rejected")
	_check(SceneCodec.json_syntax_error("{\"ok\": true}").is_empty() and not SceneCodec.json_syntax_error("{\"ok\":true,}").is_empty(), "Project storage shares portable JSON grammar checker")
	var nested := "0"
	for depth in 65: nested = "[" + nested + "]"
	_check(not SceneCodec.json_syntax_error(nested).is_empty(), "Nesting limit prevents oversized recursive syntax structures")
	var reserved_doc := _documents(m)
	reserved_doc[0]._file = "/project/map.json"
	reserved_doc[0]._text = SceneCodec.node_text(m, "map").replace("\"properties\":", "\"_file\": \"fake\",\n\t\"properties\":")
	_check(_has(SceneCodec.decode_scene(reserved_doc, uid), "UNKNOWN_PROPERTY", "map"), "Reserved transport metadata cannot be authored as node schema keys")
	var texture_image := Image.create(200, 100, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(texture_image)
	m.image_texture = texture
	var with_texture := SceneCodec.compile_scene({"map": SceneCodec.node_text(m, "map")}, m)
	_check(with_texture.ok and with_texture.map.image_texture == texture, "Multi-node candidates preserve loaded texture resource for unchanged asset")
	var invalid_visibility := m.duplicate(true)
	invalid_visibility.visibility = null
	_check(not SceneCodec.validate_map(invalid_visibility).is_empty(), "Runtime visibility container cannot be silently discarded")
	var tiny_calibration := SceneCodec.encode_node(m, "grid")
	tiny_calibration.properties.cell_m = 2.0e-10
	tiny_calibration.properties.cell = 2.0e-9
	_check(_has(SceneCodec.compile_node(JSON.stringify(tiny_calibration), m, "grid"), "CALIBRATION"), "Calibration comparison remains relative for very small positive scales")
	var unregistered := m.duplicate(true)
	unregistered.future_setting = 42
	_check(not SceneCodec.validate_map(unregistered).is_empty() and not SceneCodec.compile_scene({}, unregistered).ok, "Unregistered scene fields cannot silently disappear during persistence")
	unregistered = m.duplicate(true)
	unregistered.scene_items[0].future_setting = 42
	_check(not SceneCodec.validate_map(unregistered).is_empty() and not SceneCodec.compile_scene({}, unregistered).ok, "Unregistered node fields require schema integration before persistence")
	print("Scene codec verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
