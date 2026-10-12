extends VerifySuite

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"

func _document() -> SceneDocument:
	return SceneDocument.create("场景", ASSET, Vector2i(100, 80), Vector2(10, 10), Vector2(60, 10), 10.0, 2.0, 10, 8)

func _snapshot(doc: SceneDocument) -> Dictionary:
	var result := {}
	for id in doc.ids(): result[id] = NodeCodec.encode(doc.node(id))
	return result

func _has(items: Array[Diagnostic], code: String, id := "") -> bool:
	for item in items:
		if item.code == code and (id.is_empty() or item.node_id == id): return true
	return false

func _edit(doc: SceneDocument, build: Callable) -> SceneEdit:
	var tx := SceneTransaction.new(doc, "Test edit")
	build.call(tx)
	var diagnostics := tx.validate()
	check(diagnostics.is_empty(), "Valid edit: " + (diagnostics[0].message if not diagnostics.is_empty() else ""))
	var edit := tx.commit()
	if edit != null: edit.apply(doc)
	return edit

func _properties() -> void:
	var cases := [
		[PropertySpec.new("flag", &"bool", true), true, true, 1, null],
		[NodeTypes.spec(&"Grid", "columns"), 2, 2, 2.0, 0],
		[NodeTypes.spec(&"Grid", "cell_m"), 2.5, 2.5, "2", 0.0],
		[NodeTypes.spec(&"Map", "name"), "中文", "中文", 1, " \n"],
		[NodeTypes.spec(&"terrain", "kind"), "wall_preset", "wall_preset", false, "unknown"],
		[NodeTypes.spec(&"Basemap", "measure_start"), [1.5, 2], Vector2(1.5, 2), "1,2", [-1, 0]],
		[NodeTypes.spec(&"Basemap", "size"), [2, 3], Vector2i(2, 3), [2.0, 3], [0, 1]],
		[NodeTypes.spec(&"terrain", "kind_attributes/wall_preset/color"), [0.25, 0.5, 1.0], Color(0.25, 0.5, 1), [0, 0], [0, 2, 0]],
		[NodeTypes.spec(&"terrain", "kind_attributes/wall_preset/collision_layer"), 4294967295, 4294967295, 1.0, -1],
		[NodeTypes.spec(&"terrain", "cells"), [[2, 3], [1, 0]], {Vector2i(2, 3): true, Vector2i(1, 0): true}, "cells", [[-1, 0]]],
		[NodeTypes.spec(&"terrain", "kind_attributes/wall_preset/destroy_event_trigger"), "eventTrigger", "eventTrigger", 1, "bad:id"],
		[NodeTypes.spec(&"Basemap", "path"), ASSET, ASSET, false, "../image.png"],
		[NodeTypes.spec(&"terrain", "kind_attributes"), {"wall_preset": {"opacity": 1.0, "color": [0.5, 0.5, 0.5], "collision_layer": 2, "collision_mask": 0, "priority": 1.0, "can_be_destroyed": true, "destroy_timecost": 5, "destroy_event_trigger": ""}}, {"wall_preset": TerrainPresets.kind_attributes("wall_preset")}, [], {"unknown": {}}]]
	for case in cases:
		var spec: PropertySpec = case[0]
		var value: Variant = spec.decode(case[1])
		check(not value is PropertySpec.DecodeError and value == case[2], "Decode " + String(spec.kind))
		check(spec.decode(spec.encode(value)) == value, "Encode/decode roundtrip " + String(spec.kind))
		check(spec.check(value).is_empty(), "Check accepts runtime " + String(spec.kind))
		check(spec.decode(case[3]) is PropertySpec.DecodeError, "Type rejection " + String(spec.kind))
		check(not spec.check(case[3]).is_empty(), "Runtime type rejection " + String(spec.kind))
		check(spec.decode(case[4]) is PropertySpec.DecodeError, "Range/schema rejection " + String(spec.kind))
		check(spec.decode(null) is PropertySpec.DecodeError and not spec.check(null).is_empty(), "Null rejection " + String(spec.kind))
	check(not NodeTypes.spec(&"Grid", "columns").check(1.0).is_empty(), "Runtime int does not coerce float")
	check(not NodeTypes.spec(&"Grid", "cell_m").check(1).is_empty(), "Runtime float does not coerce int")
	check(NodeTypes.spec(&"terrain", "kind_attributes/wall_preset/collision_layer").decode(4294967296) is PropertySpec.DecodeError, "Bitmask over 32 bits is rejected")
	check(NodeTypes.spec(&"Grid", "cell_m").decode(2) == 2.0, "JSON integer can decode into registered float")
	for value in [INF, NAN, 1e16]: check(NodeTypes.spec(&"Grid", "cell_m").decode(value) is PropertySpec.DecodeError, "Reject nonfinite/excessive numbers")
	var cells := NodeTypes.spec(&"terrain", "cells")
	check(cells.encode({Vector2i(2, 1): true, Vector2i(0, 0): true, Vector2i(1, 1): true}) == [[0, 0], [1, 1], [2, 1]], "Cell encoding is y/x sorted")
	for input in [[[0, 0], [0, 0]], [[2147483648, 0]], [[1.0, 0]], [[0]], [null]]:
		check(cells.decode(input) is PropertySpec.DecodeError, "Reject invalid cell component, length or duplicate")
	check(cells.decode([[2147483647, 2147483647]]) == {Vector2i(2147483647, 2147483647): true}, "Preserve coordinate upper bound")
	var many: Array = []
	for x in 10000: many.append([x, 0])
	check(not cells.decode(many) is PropertySpec.DecodeError, "10000 coordinates allowed")
	many.append([10000, 0])
	check(cells.decode(many) is PropertySpec.DecodeError, "10001 coordinates rejected")
	var attributes := NodeTypes.spec(&"terrain", "kind_attributes")
	var copy: Dictionary = attributes.encode({"wall_preset": TerrainPresets.kind_attributes("wall_preset")})
	copy.wall_preset["extra"] = true
	check(attributes.decode(copy).code == "UNKNOWN_PROPERTY", "Struct rejects unknown field")
	copy.wall_preset.erase("extra")
	copy.wall_preset.erase("opacity")
	check(attributes.decode(copy).code == "MISSING_PROPERTY", "Struct requires all fields")
	check(attributes.decode({1: {}}) is PropertySpec.DecodeError and not attributes.check({"wall_preset": {1: true}}).is_empty(), "Struct keys have strict runtime types")
	check(not cells.check({Vector2i.ZERO: false}).is_empty(), "Cell set cannot contain false entries")
	check(not NodeTypes.spec(&"terrain", "kind_attributes/wall_preset/color").check(Color(0, 0, 0, 0.5)).is_empty(), "Opacity is separate from RGB color")
	for kind in TerrainPresets.KINDS:
		var first := TerrainPresets.kind_attributes(kind)
		var second := TerrainPresets.kind_attributes(kind)
		check(not first.has("visible") and first == second, "Kind attributes omit node visibility")
		first.opacity = 0.1
		check(second.opacity == 1.0, "Kind defaults are independent copies")

func _rules() -> void:
	var doc := _document()
	check(SceneRules.check_scene(doc).is_empty(), "Valid fixed structure")
	check(doc.ids().size() == 9 and doc.uid[14] == "4" and doc.uid[19] in "89ab", "Nine fixed nodes and UUID v4")
	check(is_equal_approx(doc.meters_per_pixel(), 0.2) and is_equal_approx(doc.cell_px(), 10), "Calibration values are derived")
	check(doc.children("map") == PackedStringArray(["image", "grid", "entity", "semantic", "trigger", "signal"]), "Children follow node order")
	check(_has(SceneRules.check_scene(doc.overlay({}, PackedStringArray(["grid"]))), "MISSING_NODE", "grid"), "Missing fixed node rejected")
	var grid := doc.node("grid").clone()
	grid.props.columns = 200
	grid.props.rows = 50
	check(SceneRules.check_node(grid).is_empty(), "Grid exactly at limit")
	grid.props.columns = 201
	check(_has(SceneRules.check_node(grid), "GRID_LIMIT"), "Grid over limit rejected")
	var image := doc.node("image").clone()
	check(SceneRules.check_node(image).is_empty(), "Valid calibration")
	image.props.measure_end = image.props.measure_start
	check(_has(SceneRules.check_node(image), "CALIBRATION"), "Coincident endpoints rejected")
	image.props.measure_end = Vector2(101, 0)
	check(_has(SceneRules.check_node(image), "CALIBRATION"), "Outside endpoint rejected")
	var terrain := NodeTypes.new_node(&"terrain", "terrain", "staticEntity")
	check(SceneRules.check_node(terrain).is_empty(), "Unloaded terrain does not require a copy")
	terrain.props.kind = "wall_preset"
	check(_has(SceneRules.check_node(terrain), "MISSING_KIND"), "Loaded terrain requires copy")
	terrain.props.kind_attributes.wall_preset = TerrainPresets.kind_attributes("wall_preset")
	check(SceneRules.check_node(terrain).is_empty(), "Loaded terrain with copy is valid")
	var other := NodeTypes.new_node(&"object", "object", "map")
	check(_has(SceneRules.check_scene(doc.overlay({other.id: other}, [])), "NODE_PARENT"), "Object parent rejected")
	other.parent = "staticEntity"
	check(SceneRules.check_scene(doc.overlay({other.id: other}, [])).is_empty(), "Allowed object parent")
	var unknown := grid.clone()
	unknown.type = &"Unknown"
	check(_has(SceneRules.check_scene(doc.overlay({"grid": unknown}, [])), "NODE_TYPE"), "Unknown type rejected")
	var wrong_fixed := doc.node("grid").clone()
	wrong_fixed.parent = "entity"
	check(_has(SceneRules.check_scene(doc.overlay({"grid": wrong_fixed}, [])), "NODE_PARENT"), "Fixed parent rejected")
	var uppercase := NodeTypes.new_node(&"object", "GRID", "staticEntity")
	var invalid := SceneRules.check_scene(doc.overlay({uppercase.id: uppercase}, []))
	check(_has(invalid, "RESERVED_ID") and _has(invalid, "DUPLICATE_ID"), "Reserved ids and case duplicates rejected")
	check(NodeTypes.is_reserved_id("MaP") and not NodeTypes.is_reserved_id("map_2"), "Reserved id comparison ignores case")
	var dot := NodeTypes.new_node(&"object", ".", "staticEntity")
	check(_has(SceneRules.check_scene(doc.overlay({dot.id: dot}, [])), "NODE_IDENTITY"), "Invalid object id rejected")
	var twin := other.clone()
	twin.id = "object_2"
	invalid = SceneRules.check_scene(doc.overlay({other.id: other, twin.id: twin}, []))
	check(_has(invalid, "DUPLICATE_NAME", other.id) and _has(invalid, "DUPLICATE_NAME", twin.id), "Duplicate name diagnoses both nodes")
	twin.props.name = "Other"
	check(SceneRules.check_scene(doc.overlay({other.id: other, twin.id: twin}, [])).is_empty(), "Distinct names allowed")
	var event := NodeTypes.new_node(&"eventTrigger", "eventTrigger", "trigger")
	terrain.props.kind_attributes.wall_preset.destroy_event_trigger = "eventTrigger"
	var view := doc.overlay({terrain.id: terrain, event.id: event}, [])
	check(SceneRules.check_scene(view).is_empty(), "Typed node reference accepted")
	terrain.props.kind = ""
	check(_has(SceneRules.check_scene(doc.overlay({terrain.id: terrain}, [])), "NODE_REFERENCE"), "References in unloaded copy still checked")
	terrain.props.kind_attributes.wall_preset.destroy_event_trigger = other.id
	check(_has(SceneRules.check_scene(doc.overlay({terrain.id: terrain, other.id: other}, [])), "NODE_REFERENCE"), "Wrong reference type rejected")
	terrain.props.kind_attributes.wall_preset.destroy_event_trigger = ""
	terrain.props.kind = "wall_preset"
	terrain.props.cells[Vector2i(20, 20)] = true
	terrain.props.kind_attributes.wall_preset.collision_layer = 1 << 31
	twin = terrain.clone()
	twin.id = "terrain_2"
	twin.props.name = "Second terrain"
	twin.props.visible = false
	twin.props.kind_attributes.wall_preset.opacity = 0.0
	twin.props.kind_attributes.wall_preset.collision_mask = 0
	twin.props.kind_attributes.wall_preset.priority = 999.0
	invalid = SceneRules.check_scene(doc.overlay({terrain.id: terrain, twin.id: twin}, []))
	check(_has(invalid, "TERRAIN_OVERLAP", terrain.id) and _has(invalid, "TERRAIN_OVERLAP", twin.id) and invalid.size() == 2, "32nd-bit overlap diagnoses both; visibility/Mask/Priority/opacity do not exempt it")
	check(invalid[0].message.contains("Layer 32") and invalid[0].message.contains("<20,20>"), "Overlap reports shared layer and preserved out-of-grid cell")
	var conflict := TerrainRules.occupancy_conflict(doc.overlay({terrain.id: terrain, twin.id: twin}, []), twin.id, twin.props.cells, "wall_preset", 1 << 31)
	check(conflict.cell == Vector2i(20, 20) and conflict.layer == 32 and conflict.other_id == terrain.id, "Preview uses same conflict information")
	twin.props.kind_attributes.wall_preset.collision_layer = 1
	check(SceneRules.check_scene(doc.overlay({terrain.id: terrain, twin.id: twin}, [])).is_empty(), "Different layer bits may share cells")
	twin.props.kind = ""
	check(SceneRules.check_scene(doc.overlay({terrain.id: terrain, twin.id: twin}, [])).is_empty(), "Unloaded terrain does not occupy")
	check(TerrainRules.occupancy_conflict(view, "terrain", {}, "", 0).is_empty(), "Unloaded preview has no occupancy")

func _transactions() -> void:
	var doc := _document()
	var references := {}
	for id in doc.ids(): references[id] = doc.node(id)
	var original := _snapshot(doc)
	for build in [func(tx: SceneTransaction): tx.set_value("grid", "columns", 0),
		func(tx: SceneTransaction): SceneOps.resize_grid(tx, 201, 50),
		func(tx: SceneTransaction): tx.set_value("map", "name", ""),
		func(tx: SceneTransaction): tx.set_value("map", "extra", true)]:
		var tx := SceneTransaction.new(doc, "Rejected")
		build.call(tx)
		check(not tx.validate().is_empty(), "Invalid transaction rejected")
		for id in doc.ids(): check(is_same(references[id], doc.node(id)), "Rejected transaction preserves node object " + id)
		check(_snapshot(doc) == original, "Rejected transaction preserves properties")
	var populated := _document()
	_edit(populated, func(transaction: SceneTransaction):
		SceneOps.add_node(transaction, "staticEntity", &"terrain")
		SceneOps.add_node(transaction, "staticEntity", &"terrain"))
	_edit(populated, func(transaction: SceneTransaction):
		SceneOps.set_terrain_kind(transaction, "terrain", "wall_preset")
		SceneOps.edit_cells(transaction, "terrain", [Vector2i.ZERO], [])
		SceneOps.edit_cells(transaction, "terrain_2", [Vector2i.ZERO], []))
	var populated_refs := {}
	for id in populated.ids(): populated_refs[id] = populated.node(id)
	for build in [func(transaction: SceneTransaction): SceneOps.set_terrain_kind(transaction, "terrain_2", "wall_preset"),
		func(transaction: SceneTransaction): SceneOps.set_kind_attribute(transaction, "terrain", "destroy_event_trigger", "missing"),
		func(transaction: SceneTransaction): SceneOps.set_terrain_kind(transaction, "terrain", "unknown")]:
		var rejected := SceneTransaction.new(populated, "Reject relationship edit")
		build.call(rejected)
		check(not rejected.validate().is_empty(), "Overlap/reference/kind change rejected")
		for id in populated.ids(): check(is_same(populated_refs[id], populated.node(id)), "Relationship rejection preserves node object " + id)
	var schema := SceneTransaction.new(doc, "Invalid registered shape")
	schema.node("grid").props["extra"] = true
	check(_has(schema.validate(), "UNKNOWN_PROPERTY"), "Writable clone cannot add unregistered property")
	schema = SceneTransaction.new(doc, "Incomplete shape")
	schema.node("grid").props.erase("rows")
	check(_has(schema.validate(), "MISSING_PROPERTY"), "Writable clone cannot omit registered property")
	var tx := SceneTransaction.new(doc, "No op")
	tx.node("grid")
	SceneOps.rename(tx, "map", doc.display_name())
	check(tx.validate().is_empty() and tx.commit() == null, "Untouched clone and equal assignment are no-op")
	var changed := doc.node("map").clone()
	for field in ["id", "type", "parent"]:
		var candidate := changed.clone()
		candidate.set(field, &"Grid" if field == "type" else "different")
		tx = SceneTransaction.new(doc, "Identity")
		tx.replace_node(candidate)
		check(_has(tx.validate(), "IMMUTABLE_IDENTITY"), "Text identity is immutable: " + field)
	tx = SceneTransaction.new(doc, "Identity through clone")
	tx.node("map").type = &"Unknown"
	check(_has(tx.validate(), "IMMUTABLE_IDENTITY"), "Writable clone cannot change identity")
	var occupied := NodeTypes.new_node(&"terrain", "TERRAIN", "staticEntity")
	occupied.props.name = "TerRain"
	var candidate := doc.overlay({occupied.id: occupied}, [])
	tx = SceneTransaction.new(candidate, "Generate")
	var added := tx.add_node("staticEntity", &"terrain")
	check(added.id == "terrain_2" and added.props.name == "terrain (2)", "Generated id/name skip case conflicts")
	var third := tx.add_node("staticEntity", &"terrain")
	check(third.id == "terrain_3" and third.props.name == "terrain (3)", "Generated identities also skip pending additions")
	check(tx.validate().is_empty(), "Generated objects form valid scene")
	var before := _snapshot(candidate)
	var preview := _snapshot(tx.preview())
	check(is_same(tx.preview().node("grid"), candidate.node("grid")), "Overlay shares untouched node objects")
	var edit := tx.commit()
	edit.apply(candidate)
	check(_snapshot(candidate) == preview and edit.structural and edit.changed_ids().size() == 2, "Apply equals transaction preview")
	edit.revert(candidate)
	check(_snapshot(candidate) == before, "Revert restores before data")
	edit.apply(candidate)
	check(_snapshot(candidate) == preview, "Reapply restores after data")
	var order := candidate.ids()
	tx = SceneTransaction.new(candidate, "Remove")
	tx.remove_node(occupied.id)
	tx.remove_node(third.id)
	check(tx.validate().is_empty(), "Object deletion is valid")
	edit = tx.commit()
	edit.apply(candidate)
	edit.revert(candidate)
	check(candidate.ids() == order and _snapshot(candidate) == preview, "Deletion undo restores exact node order")
	tx = SceneTransaction.new(doc, "Add/remove")
	added = tx.add_node("staticEntity", &"object")
	tx.remove_node(added.id)
	check(tx.validate().is_empty() and tx.commit() == null, "Adding then removing is no-op")

func _ops() -> void:
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction): SceneOps.add_node(tx, "staticEntity", &"terrain"))
	var operations := [
		func(tx: SceneTransaction): SceneOps.set_visible(tx, "entity", false),
		func(tx: SceneTransaction): SceneOps.rename(tx, "terrain", "  重命名  "),
		func(tx: SceneTransaction): SceneOps.add_node(tx, "trigger", &"eventTrigger"),
		func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", "wall_preset"),
		func(tx: SceneTransaction): SceneOps.set_kind_attribute(tx, "terrain", "opacity", 0.25),
		func(tx: SceneTransaction): SceneOps.edit_cells(tx, "terrain", [Vector2i(0, 0), Vector2i(2, 1)], []),
		func(tx: SceneTransaction): SceneOps.resize_grid(tx, 5, 4)]
	for operation in operations:
		var before := _snapshot(doc)
		var refs := {}
		for id in doc.ids(): refs[id] = doc.node(id)
		var edit := _edit(doc, operation)
		check(edit != null, "Operation produces an edit")
		var after := _snapshot(doc)
		edit.revert(doc)
		check(_snapshot(doc) == before, "SceneOps undo restores deep data")
		for id in doc.ids(): check(is_same(doc.node(id), refs[id]), "Undo restores exact object identity " + id)
		edit.apply(doc)
		check(_snapshot(doc) == after, "SceneOps redo restores deep data")
	check(not doc.is_visible("terrain") and doc.node("terrain").props.visible, "Inherited hidden state leaves child switch intact")
	var retained := doc.node("terrain").props.duplicate(true)
	_edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", ""))
	check(doc.node("terrain").props.cells == retained.cells and doc.node("terrain").props.kind_attributes == retained.kind_attributes, "Unloading preserves cells and every copy")
	_edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", "ground_preset"))
	_edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", "wall_preset"))
	check(doc.node("terrain").props.kind_attributes.wall_preset.opacity == 0.25, "Reload restores edited copy")
	_edit(doc, func(tx: SceneTransaction): tx.set_value("terrain", "cells", {Vector2i(20, 20): true, Vector2i.ZERO: true}))
	_edit(doc, func(tx: SceneTransaction): SceneOps.edit_cells(tx, "terrain", [Vector2i(1, 1), Vector2i(100, 100)], [Vector2i.ZERO, Vector2i(20, 20)]))
	check(doc.node("terrain").props.cells == {Vector2i(20, 20): true, Vector2i(1, 1): true}, "Cell edits stay in current grid and preserve outside cells")
	check(TerrainRules.line_cells(Vector2i.ZERO, Vector2i(3, 3), Vector2i(4, 4)) == [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3)], "Line includes both endpoints")
	for end in [Vector2i(4, 1), Vector2i(1, 4), Vector2i(4, 4), Vector2i(0, 4), Vector2i(4, 0), Vector2i.ZERO]:
		var line := TerrainRules.line_cells(Vector2i.ZERO, end, Vector2i(5, 5))
		var reverse := TerrainRules.line_cells(end, Vector2i.ZERO, Vector2i(5, 5))
		check(line.front() == Vector2i.ZERO and line.back() == end and reverse.size() == line.size(), "Line handles all directions and degeneracy")
	check(TerrainRules.rectangle_cells(Vector2i(-1, -1), Vector2i(2, 2), Vector2i(2, 2)).size() == 4, "Filled rectangle intersects grid")
	check(TerrainRules.rectangle_outline_cells(Vector2i.ZERO, Vector2i(2, 2), Vector2i(3, 3)).size() == 8, "Outline has only border cells")
	check(TerrainRules.rectangle_outline_cells(Vector2i.ZERO, Vector2i.ZERO, Vector2i.ONE) == [Vector2i.ZERO], "Outline point is not duplicated")
	check(TerrainRules.rectangle_outline_cells(Vector2i.ZERO, Vector2i(0, 2), Vector2i(3, 3)).size() == 3, "Outline single column is not duplicated")
	check(TerrainRules.line_cells(Vector2i(-1, 0), Vector2i(2, 0), Vector2i(2, 2)).size() == 2, "Line filters outside cells")

func _init() -> void:
	_properties()
	_rules()
	_transactions()
	_ops()
	finish("Scene model")
