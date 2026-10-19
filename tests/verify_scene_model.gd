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
		[NodeTypes.spec(&"jump", "start"), [2, 3], Vector2i(2, 3), [2.0, 3], [-1, 0]],
		[NodeTypes.spec(&"Basemap", "size"), [2, 3], Vector2i(2, 3), [2.0, 3], [0, 1]],
		[NodeTypes.spec(&"terrain", "color"), [0.25, 0.5, 1.0], Color(0.25, 0.5, 1), [0, 0], [0, 2, 0]],
		[NodeTypes.spec(&"terrain", "collision_layer"), 4294967295, 4294967295, 1.0, -1],
		[NodeTypes.spec(&"terrain", "cells"), [[2, 3], [1, 0]], {Vector2i(2, 3): true, Vector2i(1, 0): true}, "cells", [[-1, 0]]],
		[NodeTypes.spec(&"terrain", "destroy_event_trigger"), "eventTrigger", "eventTrigger", 1, "bad:id"],
		[NodeTypes.spec(&"Basemap", "path"), ASSET, ASSET, false, "../image.png"]]
	for case in cases:
		var spec: PropertySpec = case[0]
		var value: Variant = spec.decode(case[1])
		check(not value is PropertySpec.DecodeError and value == case[2], "Decode " + String(spec.kind))
		check(spec.decode(spec.encode(value)) == value, "Encode/decode roundtrip " + String(spec.kind))
		check(spec.check(value).is_empty(), "Check accepts runtime " + String(spec.kind))
		var error: Variant = spec.decode(case[3])
		check(error is PropertySpec.DecodeError and RegEx.create_from_string("[一-鿿]").search(error.message) != null, "Type rejection with Chinese diagnostic " + String(spec.kind))
		check(not spec.check(case[3]).is_empty(), "Runtime type rejection " + String(spec.kind))
		check(spec.decode(case[4]) is PropertySpec.DecodeError, "Range/schema rejection " + String(spec.kind))
		check(spec.decode(null) is PropertySpec.DecodeError and not spec.check(null).is_empty(), "Null rejection " + String(spec.kind))
	check(not NodeTypes.spec(&"Grid", "columns").check(1.0).is_empty(), "Runtime int does not coerce float")
	check(not NodeTypes.spec(&"Grid", "cell_m").check(1).is_empty(), "Runtime float does not coerce int")
	check(NodeTypes.spec(&"terrain", "collision_layer").decode(4294967296) is PropertySpec.DecodeError, "Bitmask over 32 bits is rejected")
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
	check(not cells.check({Vector2i.ZERO: false}).is_empty(), "Cell set cannot contain false entries")
	check(not NodeTypes.spec(&"terrain", "color").check(Color(0, 0, 0, 0.5)).is_empty(), "Opacity is separate from RGB color")
	for kind in TerrainPresets.KINDS:
		var first := TerrainPresets.kind_attributes(kind)
		var second := TerrainPresets.kind_attributes(kind)
		check(not first.has("visible") and first == second, "Kind attributes omit node visibility")
		first.opacity = 0.1
		check(second.opacity == 1.0, "Kind defaults are independent copies")

func _rules() -> void:
	for id in ["a", "A_0.-", "a".repeat(128)]:
		check(NodeTypes.is_valid_id(id), "Central id rule accepts portable ids including the 128 character boundary")
	for id in ["", ".", "..", "a".repeat(129), "a/b", "a:b", "中文"]:
		check(not NodeTypes.is_valid_id(id), "Central id rule rejects unsafe and overlong ids")
	var doc := _document()
	check(SceneRules.check_scene(doc).is_empty(), "Valid fixed structure")
	check(doc.ids().size() == 11 and doc.uid[14] == "4" and doc.uid[19] in "89ab", "Eleven fixed nodes and UUID v4")
	check(is_equal_approx(doc.meters_per_pixel(), 0.2) and is_equal_approx(doc.cell_px(), 10), "Calibration values are derived")
	check(doc.children("map") == PackedStringArray(["image", "grid", "entity", "semantic", "trigger", "event", "signal", "behavior"]), "Children follow node order")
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
	check(SceneRules.check_node(terrain).is_empty(), "Unloaded terrain has complete registered properties")
	terrain.props.kind = "wall_preset"
	check(SceneRules.check_node(terrain).is_empty(), "Loading a kind keeps top-level attributes structurally complete")
	check(NodeTypes.spec(&"terrain", "color").requires == "kind", "Kind attributes declare their dependency")
	var other := NodeTypes.new_node(&"object", "object", "map")
	check(_has(SceneRules.check_scene(doc.overlay({other.id: other}, [])), "NODE_PARENT"), "Object parent rejected")
	other.parent = "staticEntity"
	check(SceneRules.check_scene(doc.overlay({other.id: other}, [])).is_empty(), "Allowed object parent")
	var wrong_type := NodeTypes.new_node(&"Layer", "grid", "map")
	check(_has(SceneRules.check_scene(doc.overlay({"grid": wrong_type}, [])), "NODE_TYPE"), "Wrong registered fixed type rejected")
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
	terrain.props.destroy_event_trigger = "eventTrigger"
	var view := doc.overlay({terrain.id: terrain, event.id: event}, [])
	check(SceneRules.check_scene(view).is_empty(), "Typed node reference accepted")
	terrain.props.kind = ""
	check(_has(SceneRules.check_scene(doc.overlay({terrain.id: terrain}, [])), "NODE_REFERENCE"), "References on unloaded terrain still checked")
	terrain.props.destroy_event_trigger = other.id
	check(_has(SceneRules.check_scene(doc.overlay({terrain.id: terrain, other.id: other}, [])), "NODE_REFERENCE"), "Wrong reference type rejected")
	terrain.props.destroy_event_trigger = ""
	terrain.props.kind = "wall_preset"
	terrain.props.cells[Vector2i(7, 5)] = true
	terrain.props.collision_layer = 1 << 31
	twin = terrain.clone()
	twin.id = "terrain_2"
	twin.props.name = "Second terrain"
	twin.props.visible = false
	twin.props.opacity = 0.0
	twin.props.collision_mask = 0
	invalid = SceneRules.check_scene(doc.overlay({terrain.id: terrain, twin.id: twin}, []))
	check(_has(invalid, "OCCUPANCY_OVERLAP", terrain.id) and _has(invalid, "OCCUPANCY_OVERLAP", twin.id) and invalid.size() == 2, "32nd-bit overlap diagnoses both; visibility/Mask/opacity do not exempt it")
	check(invalid[0].message == "对象「Second terrain」与「terrain」在坐标 [7,5] 的 Layer 32 重叠。", "Overlap reports both names, shared layer and in-grid cell in Chinese")
	var conflict := CellOccupancy.conflict(doc.overlay({terrain.id: terrain, twin.id: twin}, []), CellTarget.for_node(twin), twin.props.cells)
	check(conflict.cell == Vector2i(7, 5) and conflict.layer == 32 and conflict.other_id == terrain.id, "Preview uses same conflict information")
	twin.props.collision_layer = 1
	check(SceneRules.check_scene(doc.overlay({terrain.id: terrain, twin.id: twin}, [])).is_empty(), "Different layer bits may share cells")
	twin.props.kind = ""
	check(SceneRules.check_scene(doc.overlay({terrain.id: terrain, twin.id: twin}, [])).is_empty(), "Unloaded terrain does not occupy")
	check(CellOccupancy.conflict(doc.overlay({twin.id: twin}, []), CellTarget.for_node(twin), twin.props.cells).is_empty(), "Unloaded preview has no occupancy")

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
		func(transaction: SceneTransaction): transaction.set_value("terrain", "destroy_event_trigger", "missing"),
		func(transaction: SceneTransaction): SceneOps.set_terrain_kind(transaction, "terrain", "unknown")]:
		var rejected := SceneTransaction.new(populated, "Reject relationship edit")
		build.call(rejected)
		check(not rejected.validate().is_empty(), "Overlap/reference/kind change rejected")
		for id in populated.ids(): check(is_same(populated_refs[id], populated.node(id)), "Relationship rejection preserves node object " + id)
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
		func(tx: SceneTransaction): tx.set_value("terrain", "opacity", 0.25),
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
	retained.kind = ""
	check(doc.node("terrain").props == retained, "Unloading preserves cells and all top-level attributes")
	_edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", "ground_preset"))
	_edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", "wall_preset"))
	check(doc.node("terrain").props.opacity == 1.0, "Reload writes preset values instead of restoring prior edits")
	_edit(doc, func(tx: SceneTransaction): tx.set_value("terrain", "cells", {Vector2i(4, 3): true, Vector2i.ZERO: true}))
	_edit(doc, func(tx: SceneTransaction): SceneOps.edit_cells(tx, "terrain", [Vector2i(1, 1)], [Vector2i.ZERO]))
	check(doc.node("terrain").props.cells == {Vector2i(4, 3): true, Vector2i(1, 1): true}, "Cell editing adds and removes exactly the requested coordinates")
	var before_range := _snapshot(doc)
	var rejected := SceneTransaction.new(doc, "Outside cell")
	SceneOps.edit_cells(rejected, "terrain", [Vector2i(100, 100)], [])
	check(_has(rejected.validate(), "CELLS_RANGE", "terrain") and _snapshot(doc) == before_range, "Out-of-grid additions are rejected without silently filtering or modifying the document")
	var resized := _edit(doc, func(tx: SceneTransaction): SceneOps.resize_grid(tx, 3, 2))
	check(doc.grid_size() == Vector2i(3, 2) and doc.node("terrain").props.cells == {Vector2i(1, 1): true}, "Shrink deletes out-of-grid cells in the same edit")
	resized.revert(doc)
	check(_snapshot(doc) == before_range, "One resize undo restores both grid dimensions and every cell")
	resized.apply(doc)
	check(doc.node("terrain").props.cells == {Vector2i(1, 1): true}, "Resize redo removes outside cells again")
	check(CellShapes.line_cells(Vector2i.ZERO, Vector2i(3, 3), Vector2i(4, 4)) == [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3)], "Line includes both endpoints")
	for end in [Vector2i(4, 1), Vector2i(1, 4), Vector2i(4, 4), Vector2i(0, 4), Vector2i(4, 0), Vector2i.ZERO]:
		var line := CellShapes.line_cells(Vector2i.ZERO, end, Vector2i(5, 5))
		var reverse := CellShapes.line_cells(end, Vector2i.ZERO, Vector2i(5, 5))
		check(line.front() == Vector2i.ZERO and line.back() == end and reverse.size() == line.size(), "Line handles all directions and degeneracy")
	check(CellShapes.rectangle_cells(Vector2i(-1, -1), Vector2i(2, 2), Vector2i(2, 2)).size() == 4, "Filled rectangle intersects grid")
	check(CellShapes.rectangle_outline_cells(Vector2i.ZERO, Vector2i(2, 2), Vector2i(3, 3)).size() == 8, "Outline has only border cells")
	check(CellShapes.rectangle_outline_cells(Vector2i.ZERO, Vector2i.ZERO, Vector2i.ONE) == [Vector2i.ZERO], "Outline point is not duplicated")
	check(CellShapes.rectangle_outline_cells(Vector2i.ZERO, Vector2i(0, 2), Vector2i(3, 3)).size() == 3, "Outline single column is not duplicated")
	check(CellShapes.line_cells(Vector2i(-1, 0), Vector2i(2, 0), Vector2i(2, 2)).size() == 2, "Line filters outside cells")

func _registry_and_freeze() -> void:
	var types := PackedStringArray(["Map", "Basemap", "Grid", "Layer", "LogicLayer"])
	for fixed in NodeTypes.FIXED_NODES:
		for type in NodeTypes.item_types_for(fixed.id):
			types.append(type)
			check(NodeTypes.is_item_type(type) and NodeTypes.item_parent(type) == fixed.id, "Registry owns each object's parent")
	for type in types:
		var names := PackedStringArray()
		for spec in NodeTypes.props(type):
			check(not names.has(spec.name) and NodeTypes.spec(type, spec.name) == spec and spec.check(spec.default).is_empty(), "Registered property has unique name and valid runtime default: " + type + "." + spec.name)
			names.append(spec.name)
			if spec.name == "visible" or type == "Basemap": check(not spec.sim, "Editor display properties are excluded from simulation")
			if not spec.requires.is_empty(): check(NodeTypes.has_prop(type, spec.requires), "Property dependency is registered on the same node")
	var terrain_specs := NodeTypes.props(&"terrain")
	check(terrain_specs.size() == 13 and NodeTypes.spec(&"terrain", "opacity").requires == "kind" and not NodeTypes.spec(&"terrain", "color").sim and NodeTypes.spec(&"terrain", "collision_layer").sim, "Terrain has nine flat kind attributes with explicit simulation metadata")
	var doc := _document()
	for id in doc.ids(): check(doc.node(id).props.is_read_only(), "Created document freezes node properties: " + id)
	var edit := _edit(doc, func(tx: SceneTransaction):
		SceneOps.add_node(tx, "staticEntity", &"terrain")
		SceneOps.edit_cells(tx, "terrain", [Vector2i.ONE], []))
	var original := doc.node("terrain")
	check(original.props.is_read_only() and original.props.cells.is_read_only() and is_same(edit.after.terrain, original), "Commit freezes properties and cells without copying the edit's node")
	var copy := original.clone()
	check(not copy.props.is_read_only() and not copy.props.cells.is_read_only(), "Clone is writable including its nested cell dictionary")
	copy.props.name = "副本"
	copy.props.cells[Vector2i(2, 2)] = true
	check(original.props.name == "terrain" and not original.props.cells.has(Vector2i(2, 2)), "Writable clone does not alias frozen source properties or cells")
	var tx := SceneTransaction.new(doc, "可写事务")
	check(not tx.node("terrain").props.is_read_only() and not tx.node("terrain").props.cells.is_read_only(), "Transaction clones remain writable before commit")
	tx.set_value("terrain", "opacity", 0.25)
	check(tx.validate().is_empty(), "Frozen document can be edited by transaction")
	var second := tx.commit()
	second.apply(doc)
	check(is_same(second.after.terrain, doc.node("terrain")) and doc.node("terrain").props.is_read_only(), "Committed replacement is the same frozen node held in history")
	second.revert(doc)
	check(is_same(second.before.terrain, doc.node("terrain")) and is_same(original, doc.node("terrain")) and original.props.cells.is_read_only(), "Undo returns the original frozen node and cells")
	second.apply(doc)
	check(is_same(second.after.terrain, doc.node("terrain")) and doc.node("terrain").props.cells.is_read_only(), "Redo returns the exact frozen replacement")
	var readonly := original.clone()
	for name in ["path", "size"]:
		readonly = doc.node("image").clone()
		readonly.props[name] = "assets/" + "f".repeat(64) + ".png" if name == "path" else Vector2i(120, 100)
		tx = SceneTransaction.new(doc, "只读属性文本")
		tx.replace_node(readonly)
		check(_has(tx.validate(), "READONLY_PROPERTY", "image"), "Replacement refuses readonly property: " + name)
	var ranged := doc.node("terrain").clone()
	ranged.props.cells = {Vector2i(10, 0): true, Vector2i(0, 8): true, Vector2i(9, 7): true}
	var errors := SceneRules.check_scene(doc.overlay({ranged.id: ranged}, []))
	check(_has(errors, "CELLS_RANGE", "terrain") and errors.size() == 1 and errors[0].message.contains("2"), "Range error counts all out-of-grid cells and reports once per terrain")
	check(_has(SceneRules.check_scene(doc.overlay({}, ["grid"])), "MISSING_NODE", "grid"), "Missing grid with terrain reports structure failure without reading its absent dimensions")
	ranged.props.cells = {Vector2i(9, 7): true}
	check(not _has(SceneRules.check_scene(doc.overlay({ranged.id: ranged}, [])), "CELLS_RANGE"), "Last in-grid coordinate is allowed")
	var renamed := _edit(doc, func(transaction: SceneTransaction): SceneOps.rename(transaction, "terrain", "待删除"))
	var before_delete := doc.ids()
	var removed := _edit(doc, func(transaction: SceneTransaction): transaction.remove_node("terrain"))
	renamed.merge(removed)
	renamed.revert(doc)
	check(doc.ids() == before_delete and is_same(doc.node("terrain"), renamed.before.terrain), "Merging change and later deletion retains original node position and object")

func _terrain_changes() -> void:
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction):
		SceneOps.add_node(tx, "staticEntity", &"terrain")
		SceneOps.add_node(tx, "staticEntity", &"terrain")
		SceneOps.set_terrain_kind(tx, "terrain", "wall_preset")
		SceneOps.edit_cells(tx, "terrain", [Vector2i(9, 7)], [])
		SceneOps.edit_cells(tx, "terrain_2", [Vector2i(9, 7), Vector2i.ONE], [])
		tx.set_value("terrain", "opacity", 0.25)
		tx.set_value("terrain", "collision_mask", 15))
	var before := _snapshot(doc)
	var switch := _edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", "ground_preset"))
	var expected := TerrainPresets.kind_attributes("ground_preset")
	for name in expected:
		check(doc.node("terrain").props[name] == expected[name], "Switching kind overwrites each attribute from the new preset: " + name)
	var after := _snapshot(doc)
	switch.revert(doc)
	check(_snapshot(doc) == before, "Undo kind switch restores prior edited values and cells")
	switch.apply(doc)
	check(_snapshot(doc) == after, "Redo kind switch restores exact preset values")
	var retained := doc.node("terrain").props.duplicate(true)
	var unload := _edit(doc, func(tx: SceneTransaction): SceneOps.set_terrain_kind(tx, "terrain", ""))
	retained.kind = ""
	check(doc.node("terrain").props == retained, "Unload retains every flat attribute and cell")
	unload.revert(doc)
	check(_snapshot(doc) == after, "Unloading remains undoable")
	unload.apply(doc)
	var before_resize := _snapshot(doc)
	var resized := _edit(doc, func(tx: SceneTransaction): SceneOps.resize_grid(tx, 3, 2))
	check(doc.node("terrain").props.cells.is_empty() and doc.node("terrain_2").props.cells == {Vector2i.ONE: true}, "Resize clips every terrain, including unloaded kinds")
	resized.revert(doc)
	check(_snapshot(doc) == before_resize and doc.grid_size() == Vector2i(10, 8), "Resize undo restores dimensions and both terrain cell sets")
	resized.apply(doc)
	check(doc.grid_size() == Vector2i(3, 2) and doc.node("terrain_2").props.cells == {Vector2i.ONE: true}, "Resize redo applies all clipping again")

func _generic_cell_targets() -> void:
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.add_node("staticEntity", &"terrain")
		tx.add_node("semantic", &"detection")
		SceneOps.set_terrain_kind(tx, "terrain", "ground_preset")
		tx.set_value("terrain", "cells", {Vector2i.ONE: true, Vector2i(9, 7): true})
		tx.set_value("detection", "cells", {Vector2i.ONE: true, Vector2i(8, 6): true}))
	var target := CellTarget.for_node(doc.node("detection"))
	check(target.node_id == "detection" and target.property == "cells" and target.kind == &"cells"
		and is_same(target.cells(doc), doc.node("detection").props.cells), "A real detection target reads its registered cell set without copying")
	check(CellOccupancy.conflict(doc, target, target.cells(doc)).is_empty(), "Detection cells may overlap terrain without occupancy")
	var before := _snapshot(doc)
	var tx := SceneTransaction.new(doc, "Detection range")
	SceneOps.edit_cell_target(tx, target, [Vector2i(10, 0)], [])
	var errors := tx.validate()
	check(errors.size() == 1 and errors[0].code == "CELLS_RANGE" and errors[0].node_id == "detection"
		and errors[0].field == "properties.cells" and _snapshot(doc) == before and not errors[0].message.contains("地形"),
		"Detection range refusal locates the property with a neutral message and preserves the model")
	var resized := _edit(doc, func(candidate: SceneTransaction) -> void: SceneOps.resize_grid(candidate, 3, 3))
	check(doc.node("terrain").props.cells == {Vector2i.ONE: true} and doc.node("detection").props.cells == {Vector2i.ONE: true}, "Resize clips real terrain and detection together")
	resized.revert(doc)
	check(_snapshot(doc) == before, "One undo restores both real cell sets")
	_edit(doc, func(candidate: SceneTransaction) -> void: SceneOps.place_node(candidate, "semantic", &"jump", [Vector2i(9, 7), Vector2i.ZERO]))
	before = _snapshot(doc)
	var jump := doc.node("jump")
	tx = SceneTransaction.new(doc, "Endpoint shrink")
	SceneOps.resize_grid(tx, 3, 3)
	errors = tx.validate()
	check(errors.size() == 1 and errors[0].code == "CELL_RANGE" and errors[0].node_id == "jump" and errors[0].field == "properties.start"
		and _snapshot(doc) == before and is_same(jump, doc.node("jump")), "A dangling endpoint rejects the entire shrink without changing object identity")
	var cell := NodeTypes.spec(&"jump", "start")
	for invalid in [[true, 0], [1.0, 0], [-1, 0], [2147483648, 0], [0], [0, 0, 0], null]:
		check(cell.decode(invalid) is PropertySpec.DecodeError, "Cell decoding rejects invalid shape, type and bounds")
	check(cell.decode([2147483647, 2147483647]) == Vector2i(2147483647, 2147483647), "Cell preserves the int32 coordinate upper bound")
	_edit(doc, func(candidate: SceneTransaction) -> void:
		candidate.add_node("staticEntity", &"terrain")
		SceneOps.set_terrain_kind(candidate, "terrain_2", "ground_preset")
		candidate.set_value("terrain_2", "independent_occupy", false)
		candidate.set_value("terrain_2", "cells", {Vector2i.ONE: true}))
	before = _snapshot(doc)
	tx = SceneTransaction.new(doc, "Reoccupy")
	tx.set_value("terrain_2", "independent_occupy", true)
	check(_has(tx.validate(), "OCCUPANCY_OVERLAP", "terrain_2") and _snapshot(doc) == before, "Re-enabling IndependentOccupy refuses an existing overlap")
	_edit(doc, func(candidate: SceneTransaction) -> void: candidate.set_value("terrain", "independent_occupy", false))
	check(CellOccupancy.conflict(doc, CellTarget.for_node(doc.node("terrain_2")), {Vector2i.ONE: true}).is_empty(), "A non-independent occupant reserves no cell")
	tx = SceneTransaction.new(doc, "Fixed deletion")
	SceneOps.delete_node(tx, "grid")
	check(_has(tx.validate(), "FIXED_NODE") and doc.has("grid"), "The transaction explicitly refuses fixed-node deletion")

func _camera() -> void:
	var expected := {"name": "camera", "visible": true, "position": Vector2i.ZERO, "faction": "blue", "opacity": 1.0, "color": Color(0.3, 0.75, 1.0), "collision_layer": 4, "collision_mask": 0, "independent_occupy": true, "can_be_destroyed": false, "destroy_quota_cost": 5, "destroy_event_trigger": "", "detection_action": [{"ticks": 1, "cells": {}}], "enemy_enter_event_trigger": "", "enemy_exit_event_trigger": ""}
	var properties := NodeTypes.props(&"camera")
	var names: Array = []
	for property in properties: names.append(property.name)
	check(names == expected.keys() and NodeTypes.new_node(&"camera", "camera", "dynamicEntity").props == expected, "Camera property order and every runtime default match the plan")
	var groups := {"Visibility": ["visible", "opacity", "color"], "Collision": ["collision_layer", "collision_mask", "independent_occupy"], "destory": ["can_be_destroyed", "destroy_quota_cost", "destroy_event_trigger"], "detectionAction": ["detection_action", "enemy_enter_event_trigger", "enemy_exit_event_trigger"]}
	for group in groups:
		var actual: Array = []
		for property in properties:
			if property.group == group: actual.append(property.name)
		check(actual == groups[group], "Camera Inspector group matches the plan: " + group)
	for property in properties:
		check(property.sim == (property.name not in ["visible", "opacity", "color"]) and property.requires.is_empty(), "Camera simulation metadata: " + property.name)
	var spec := NodeTypes.spec(&"camera", "detection_action")
	var frames: Array = [{"ticks": 1, "cells": {}}, {"ticks": 2147483647, "cells": {Vector2i(9, 7): true, Vector2i.ONE: true}}]
	check(spec.decode(spec.encode(frames)) == frames and spec.encode(frames)[1].cells == [[1, 1], [9, 7]], "Frames preserve order and ticks while encoding cells in y/x order")
	for invalid in [[], [{"ticks": 1}], [{"ticks": 1, "cells": [], "extra": 0}], [{"ticks": true, "cells": []}], [{"ticks": 1.0, "cells": []}], [{"ticks": 0, "cells": []}], [{"ticks": 2147483648, "cells": []}], [{"ticks": 1, "cells": [[1, 1], [1, 1]]}], [{"ticks": 1, "cells": [[-1, 0]]}], [null], null]:
		check(spec.decode(invalid) is PropertySpec.DecodeError, "Strict frame shape, integer tick and cell validation")
	var maximum: Array = []
	for index in 100: maximum.append({"ticks": 1, "cells": []})
	check(not spec.decode(maximum) is PropertySpec.DecodeError, "100 frames accepted")
	maximum.append({"ticks": 1, "cells": []})
	check(spec.decode(maximum) is PropertySpec.DecodeError, "101 frames refused")
	var cells: Array = []
	for x in 10000: cells.append([x, 0])
	check(not spec.decode([{"ticks": 1, "cells": cells}]) is PropertySpec.DecodeError, "10000 cells per frame accepted")
	cells.append([10000, 0])
	check(spec.decode([{"ticks": 1, "cells": cells}]) is PropertySpec.DecodeError, "10001 cells per frame refused")
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.add_node("dynamicEntity", &"camera")
		tx.set_value("camera", "position", Vector2i.ONE)
		tx.set_value("camera", "detection_action", frames))
	var original := doc.node("camera")
	check(original.props.detection_action.is_read_only() and original.props.detection_action[1].is_read_only() and original.props.detection_action[1].cells.is_read_only(), "Committed frame array, frame dictionaries and cells are frozen")
	frames[1].cells.clear()
	check(original.props.detection_action[1].cells.size() == 2, "Transaction clones caller-owned nested frames")
	var copy := original.clone()
	copy.props.detection_action[1].cells.clear()
	check(original.props.detection_action[1].cells.size() == 2 and not copy.props.detection_action[1].is_read_only(), "Writable clone does not alias any frame containers")
	var resized := _edit(doc, SceneOps.resize_grid.bind(5, 4))
	check(doc.node("camera").props.detection_action[1].cells == {Vector2i.ONE: true}, "Grid shrink trims every detection frame")
	resized.revert(doc)
	check(is_same(original, doc.node("camera")), "Undo shrink restores the exact frozen camera")
	var rejected := SceneTransaction.new(doc, "Position outside shrink")
	SceneOps.resize_grid(rejected, 1, 1)
	check(_has(rejected.validate(), "CELL_RANGE", "camera") and is_same(original, doc.node("camera")), "Outside camera position rejects the entire shrink")
	for preset in TerrainPresets.KINDS:
		var tx := SceneTransaction.new(doc, "Preset overlap")
		var terrain := tx.add_node("staticEntity", &"terrain")
		SceneOps.set_terrain_kind(tx, terrain.id, preset)
		tx.set_value(terrain.id, "cells", {Vector2i.ONE: true})
		check(tx.validate().is_empty(), "Default camera Layer 3 permits all terrain presets")
	_edit(doc, func(tx: SceneTransaction) -> void:
		var terrain := tx.add_node("staticEntity", &"terrain")
		SceneOps.set_terrain_kind(tx, terrain.id, "ground_preset")
		tx.set_value(terrain.id, "collision_layer", 4)
		tx.set_value(terrain.id, "cells", {Vector2i(2, 2): true})
		var other := tx.add_node("dynamicEntity", &"camera")
		tx.set_value(other.id, "position", Vector2i(3, 3)))
	for point in [Vector2i(2, 2), Vector2i(3, 3)]:
		var tx := SceneTransaction.new(doc, "Camera overlap")
		tx.set_value("camera", "position", point)
		check(_has(tx.validate(), "OCCUPANCY_OVERLAP", "camera") and is_same(original, doc.node("camera")), "Camera refuses terrain or camera in the same independent layer")
		for field in ["independent_occupy", "collision_layer"]:
			tx = SceneTransaction.new(doc, "Allow overlap")
			tx.set_value("camera", "position", point)
			tx.set_value("camera", field, false if field == "independent_occupy" else 2)
			check(tx.validate().is_empty(), "IndependentOccupy off or different layer permits sharing")
	var target := CellTarget.for_node(doc.node("camera"))
	var conflict := CellOccupancy.conflict(doc, target, {Vector2i(3, 3): true, Vector2i(2, 2): true})
	check(conflict.other_id == "terrain", "Multiple real occupants choose document order, regardless of proposed cell order")
	conflict = CellOccupancy.conflict(doc, target, {Vector2i(2, 2): true, Vector2i(3, 3): true})
	check(conflict.other_id == "terrain", "Reversing proposed cells preserves the first document occupant")
	var frame_target := CellTarget.new("camera", "detection_action", &"cells", 1)
	check(CellOccupancy.conflict(doc, frame_target, {Vector2i(2, 2): true}).is_empty(), "Frame selection never reserves cells or checks position occupancy")
	_edit(doc, func(tx: SceneTransaction) -> void: SceneOps.edit_cell_target(tx, frame_target, [Vector2i(2, 2)], []))
	check(doc.node("camera").props.detection_action[0].cells.is_empty() and doc.node("camera").props.detection_action[1].cells.has(Vector2i(2, 2)), "Frame target edits only its addressed frame")

func _event_layer() -> void:
	check(NodeTypes.item_types_for("event") == PackedStringArray(["passEvent", "signalEvent"]), "Event owns exactly its two executable types")
	check(NodeTypes.item_parent(&"detection") == "semantic" and NodeTypes.item_types_for("trigger") == PackedStringArray(["timer", "eventTrigger"]), "Detection belongs only to semantic")
	check(NodeTypes.is_reserved_id("event") and NodeTypes.is_reserved_id("EVENT") and not NodeTypes.has_prop(&"LogicLayer", "visible"), "Event is reserved without a visibility property")
	var terrain_properties: Array = []
	for property in NodeTypes.props(&"terrain"): terrain_properties.append(property.name)
	check(terrain_properties.find("pass_event") == terrain_properties.find("independent_occupy") + 1 and NodeTypes.spec(&"terrain", "pass_event").group == "Collision" and NodeTypes.spec(&"terrain", "pass_event").requires == "kind" and NodeTypes.spec(&"terrain", "pass_event").targets == PackedStringArray(["passEvent"]), "Terrain PassEvent is conditional and immediately after IndependentOccupy")
	var wall := TerrainPresets.kind_attributes("wall_preset")
	var door := TerrainPresets.kind_attributes("entrance_preset")
	check(door.color == Color(0.55, 0.38, 0.22) and wall.pass_event.is_empty() and door.pass_event.is_empty(), "Door preset is brown and new kinds reset PassEvent")
	door.color = wall.color
	check(door == wall, "Door and wall have identical remaining preset values")
	check(NodeTypes.new_node(&"passEvent", "passEvent", "event").props == {"name": "passEvent"} and NodeTypes.new_node(&"signalEvent", "signalEvent", "event").props == {"name": "signalEvent", "signals": []}, "Event types have exactly the planned defaults")
	for type in [&"eventTrigger", &"passEvent", &"signalEvent"]:
		for property in NodeTypes.props(type): check(property.sim, "All event data is simulation input")
	var spec := NodeTypes.spec(&"eventTrigger", "events")
	check(spec.default == [] and spec.targets == PackedStringArray(["passEvent", "signalEvent"]) and spec.decode(["second", "first"]) == ["second", "first"], "Event references preserve order with an empty default and explicit target types")
	for invalid in [null, "passEvent", [1], [true], [""], ["bad:id"], ["passEvent", "passEvent"]]:
		check(spec.decode(invalid) is PropertySpec.DecodeError, "Reference list rejects wrong shape, item type, identity or duplicates")
	var hundred: Array = []
	for index in 100: hundred.append("event_%d" % index)
	check(spec.check(hundred).is_empty(), "Reference list accepts 100 unique ids")
	hundred.append("event_100")
	var limit: Variant = spec.decode(hundred)
	check(limit is PropertySpec.DecodeError and limit.path == "[100]", "101st reference is rejected at its own index")
	var message := NodeTypes.signal_payload(&"noticeCli")[0]
	check(message.check("信".repeat(256)).is_empty(), "Signal text accepts the 256-codepoint boundary")
	for invalid in ["", "  ", "two\nlines", "two\rlines", "信".repeat(257)]: check(not message.check(invalid).is_empty(), "Signal text follows strict single-line string rules")
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.add_node("event", &"passEvent")
		tx.add_node("event", &"signalEvent")
		tx.add_node("trigger", &"eventTrigger")
		tx.add_node("signal", &"noticeCli")
		tx.add_node("staticEntity", &"terrain")
		tx.add_node("semantic", &"detection")
		SceneOps.set_terrain_kind(tx, "terrain", "entrance_preset")
		tx.set_value("terrain", "pass_event", "passEvent")
		tx.set_value("eventTrigger", "events", ["signalEvent", "passEvent"])
		tx.set_value("signalEvent", "signals", [{"target": "noticeCli", "payload": {"message": "测试信号"}}]))
	var original := doc.node("eventTrigger")
	check(original.props.events.is_read_only() and original.clone().props.events == ["signalEvent", "passEvent"] and not original.clone().props.events.is_read_only(), "Committed reference arrays freeze and clone into independent editable arrays")
	for invalid in [["missing"], ["passEvent", "noticeCli"], ["passEvent", "passEvent"]]:
		var tx := SceneTransaction.new(doc, "Invalid references")
		tx.set_value("eventTrigger", "events", invalid)
		var errors := tx.validate()
		check(not errors.is_empty() and errors[0].field.begins_with("properties.events[") and is_same(original, doc.node("eventTrigger")), "Invalid reference candidates keep the original node and locate an item")
	for case in [["terrain", "pass_event", "signalEvent"]]:
		var tx := SceneTransaction.new(doc, "Wrong single reference type")
		tx.set_value(case[0], case[1], case[2])
		check(_has(tx.validate(), "NODE_REFERENCE", case[0]), "Single event links enforce their target types")
	var tx := SceneTransaction.new(doc, "Referenced removal")
	tx.remove_node("signalEvent")
	var errors := tx.validate()
	check(errors.size() == 1 and errors[0].field == "properties.events[0]" and errors[0].message == "不能删除「signalEvent」：对象「eventTrigger」仍引用它。", "Deleting an event list target gives a named item diagnostic")
	_edit(doc, SceneOps.set_visible.bind("semantic", false))
	check(not doc.is_visible("detection") and doc.node("detection").props.visible, "Detection inherits semantic visibility")
	_edit(doc, SceneOps.set_terrain_kind.bind("terrain", "floor_preset"))
	check(doc.node("terrain").props.pass_event.is_empty(), "Switching kinds clears the old door event binding")

func _object_signals() -> void:
	var expected := {"name": "object", "position": Vector2i.ZERO, "visible": true, "opacity": 1.0, "color": Color(0.95, 0.75, 0.25), "collision_layer": 2, "collision_mask": 0, "can_be_destroyed": false, "destroy_quota_cost": 5, "destroy_event_trigger": "", "can_be_picked": true, "pickup_event_trigger": "", "custom_properties": []}
	var names: Array = []
	for spec in NodeTypes.props(&"object"):
		names.append(spec.name)
		check(spec.sim == (spec.name not in ["visible", "opacity", "color"]) and spec.requires.is_empty(), "Object sim and enables: " + spec.name)
	check(names == expected.keys() and NodeTypes.new_node(&"object", "object", "staticEntity").props == expected and not NodeTypes.has_prop(&"object", "independent_occupy"), "Object property order and all defaults match the table, with no IndependentOccupy")
	for group in {"Visibility": ["visible", "opacity", "color"], "Collision": ["collision_layer", "collision_mask"], "destory": ["can_be_destroyed", "destroy_quota_cost", "destroy_event_trigger"], "pickup": ["can_be_picked", "pickup_event_trigger"], "property": ["custom_properties"]}:
		var grouped: Array = []
		for spec in NodeTypes.props(&"object"):
			if spec.group == group: grouped.append(spec.name)
		var groups := {"Visibility": ["visible", "opacity", "color"], "Collision": ["collision_layer", "collision_mask"], "destory": ["can_be_destroyed", "destroy_quota_cost", "destroy_event_trigger"], "pickup": ["can_be_picked", "pickup_event_trigger"], "property": ["custom_properties"]}
		check(grouped == groups[group], "Object group: " + group)
	check(NodeTypes.new_node(&"area", "area", "semantic").props == {"name": "area", "visible": true, "cells": {}, "opacity": 0.5, "color": Color(0.35, 0.8, 0.45), "collision_mask": 0}, "Area has the planned green selection fields and no event reference")
	check(NodeTypes.new_node(&"timer", "timer", "trigger").props == {"name": "timer", "interval": 1, "events": []} and NodeTypes.spec(&"timer", "events").targets == NodeTypes.spec(&"eventTrigger", "events").targets, "Timer shares the registered ordered event list")
	for invalid in [0, -1, 1.5, true, 2147483648]: check(NodeTypes.spec(&"timer", "interval").decode(invalid) is PropertySpec.DecodeError, "Invalid interval is refused without coercion")
	check(NodeTypes.spec(&"timer", "interval").decode(2147483647) == 2147483647, "Interval includes the integer upper boundary")
	var custom := NodeTypes.spec(&"object", "custom_properties")
	var accepted: Array = [{"key": "Key", "value": ""}, {"key": "key", "value": " true "}, {"key": "字".repeat(64), "value": "值".repeat(256)}]
	check(custom.decode(custom.encode(accepted)) == accepted, "Custom fields retain order, case-sensitive keys, empty/whitespace values and Unicode limits")
	for invalid in [null, {}, [null], [{"value": ""}], [{"key": "x"}], [{"key": "x", "value": "", "extra": 1}], [{"key": "", "value": ""}], [{"key": " x", "value": ""}], [{"key": "x ", "value": ""}], [{"key": "　x", "value": ""}], [{"key": "x\n", "value": ""}], [{"key": "x".repeat(65), "value": ""}], [{"key": "x", "value": "x".repeat(257)}], [{"key": "x", "value": "a\rb"}], [{"key": 1, "value": ""}], [{"key": "x", "value": false}], [{"key": "x", "value": "1"}, {"key": "x", "value": "2"}]]:
		check(custom.decode(invalid) is PropertySpec.DecodeError, "Custom field structure, key/value type, length, whitespace, newline and duplicate validation")
	var maximum: Array = []
	for index in 100: maximum.append({"key": "field_%d" % index, "value": ""})
	check(not custom.decode(maximum) is PropertySpec.DecodeError, "100 custom fields are accepted")
	maximum.append({"key": "field_100", "value": ""})
	check(custom.decode(maximum) is PropertySpec.DecodeError, "101 custom fields are refused")
	var signals := NodeTypes.spec(&"signalEvent", "signals")
	check(signals.targets == NodeTypes.signal_types() and NodeTypes.max_count(&"noticeCli") == 1 and NodeTypes.signal_payload(&"noticeCli")[0].default == "测试信号", "Signal targets, payload defaults and count limit derive from the type registry")
	for invalid in [null, {}, [null], [{"payload": {}}], [{"target": "noticeCli"}], [{"target": "noticeCli", "payload": {}, "extra": 0}], [{"target": "", "payload": {}}], [{"target": 1, "payload": {}}], [{"target": "noticeCli", "payload": []}]]:
		check(signals.decode(invalid) is PropertySpec.DecodeError, "Signal structural validation is independent of target lookup")
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.add_node("staticEntity", &"terrain")
		SceneOps.set_terrain_kind(tx, "terrain", "wall_preset")
		tx.set_value("terrain", "cells", {Vector2i.ONE: true})
		tx.add_node("dynamicEntity", &"camera")
		tx.set_value("camera", "position", Vector2i.ONE)
		for index in 2:
			var node := tx.add_node("staticEntity", &"object")
			tx.set_value(node.id, "position", Vector2i.ONE)
		tx.set_value("object", "custom_properties", accepted)
		tx.add_node("semantic", &"area")
		tx.set_value("area", "cells", {Vector2i.ONE: true, Vector2i(7, 5): true})
		tx.add_node("signal", &"noticeCli")
		tx.add_node("event", &"passEvent")
		tx.add_node("trigger", &"timer")
		tx.set_value("timer", "events", ["passEvent"])
		tx.add_node("event", &"signalEvent")
		tx.set_value("signalEvent", "signals", [{"target": "noticeCli", "payload": {"message": "A"}}, {"target": "noticeCli", "payload": {"message": "B"}}]))
	check(CellOccupancy.layer_bits(doc.node("object")) == 0 and SceneRules.check_scene(doc).is_empty(), "Objects and area may overlap walls, cameras and other objects; repeated signal targets are valid")
	check(doc.node("object").props.custom_properties.is_read_only() and doc.node("object").props.custom_properties[0].is_read_only() and doc.node("signalEvent").props.signals.is_read_only() and doc.node("signalEvent").props.signals[0].is_read_only() and doc.node("signalEvent").props.signals[0].payload.is_read_only(), "Both new container kinds freeze every nested container")
	var clone := doc.node("signalEvent").clone()
	clone.props.signals[0].payload.message = "changed"
	check(doc.node("signalEvent").props.signals[0].payload.message == "A", "Writable signal clone does not alias frozen payloads")
	var tx := SceneTransaction.new(doc, "Second output")
	tx.add_node("signal", &"noticeCli")
	check(_has(tx.validate(), "NODE_COUNT") and not SceneRules.creation_error(doc, &"noticeCli").is_empty() and not doc.has("noticeCli_2"), "Any transaction adding a second noticeCli fails and uses the same creation limit")
	for row in [{"target": "missing", "payload": {"message": "x"}}, {"target": "passEvent", "payload": {"message": "x"}}, {"target": "noticeCli", "payload": {}}, {"target": "noticeCli", "payload": {"extra": "x", "message": "x"}}, {"target": "noticeCli", "payload": {"message": " "}}, {"target": "noticeCli", "payload": {"message": "a\nb"}}, {"target": "noticeCli", "payload": {"message": "x".repeat(257)}}, {"target": "noticeCli", "payload": {"message": true}}]:
		tx = SceneTransaction.new(doc, "Invalid output")
		tx.set_value("signalEvent", "signals", [row])
		var errors := tx.validate()
		check(not errors.is_empty() and errors[0].field.begins_with("properties.signals[0]."), "Scene validation enforces target and registered payload fields")
	maximum.clear()
	for index in 100: maximum.append({"target": "noticeCli", "payload": {"message": "message %d" % index}})
	tx = SceneTransaction.new(doc, "100 outputs")
	tx.set_value("signalEvent", "signals", maximum)
	check(tx.validate().is_empty(), "100 repeated-target messages are accepted")
	maximum.append({"target": "noticeCli", "payload": {"message": "overflow"}})
	check(signals.decode(maximum) is PropertySpec.DecodeError, "101 signal rows are refused")
	for target in ["noticeCli", "passEvent"]:
		tx = SceneTransaction.new(doc, "Referenced removal")
		tx.remove_node(target)
		var errors := tx.validate()
		check(not errors.is_empty() and errors[0].message.contains("仍引用") and (errors[0].field == "properties.signals[0].target" if target == "noticeCli" else errors[0].field == "properties.events[0]"), "Signal and timer references reject removal with a named nested diagnostic")
	var resized := _edit(doc, SceneOps.resize_grid.bind(4, 3))
	check(doc.node("area").props.cells == {Vector2i.ONE: true}, "Grid shrink clips the registered area selection")
	resized.revert(doc)
	check(doc.node("area").props.cells.size() == 2, "Undo shrink restores the full area")

func _character() -> void:
	var node := NodeTypes.new_node(&"character", "c", "dynamicEntity")
	var expected := {"name": "character", "position": Vector2i.ZERO, "faction": "red", "visible": true, "opacity": 1.0, "color": Color(0.9, 0.3, 0.3), "collision_layer": 2, "collision_mask": 0, "independent_occupy": true, "facing": "up", "vision_range": 5, "vision_angle": 90, "awareness_range": 1, "observation_level": "local", "action_priority": 1, "actions": [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}], "quota": 1, "controller": "directInput", "behavior": "", "route": [], "route_mode": "loop"}
	check(node.props == expected and node.props.keys() == expected.keys(), "Character has exactly the planned defaults and property order")
	var groups := {"Visibility": ["visible", "opacity", "color"], "Collision": ["collision_layer", "collision_mask", "independent_occupy"], "vision": ["facing", "vision_range", "vision_angle", "awareness_range", "observation_level"], "controller": ["action_priority", "actions", "quota", "controller", "behavior"], "patrol": ["route", "route_mode"]}
	for group in groups:
		var names: Array = []
		for spec in NodeTypes.props(&"character"):
			if spec.group == group: names.append(spec.name)
		check(names == groups[group], "Character ordered group: " + group)
	for spec in NodeTypes.props(&"character"): check(spec.sim == (spec.name not in ["visible", "opacity", "color"]), "Character simulation metadata: " + spec.name)
	for type in [&"terrain", &"camera", &"object", &"jump"]:
		var spec := NodeTypes.spec(type, "quota_cost" if type == &"jump" else "destroy_quota_cost")
		check(spec.default == (1 if type == &"jump" else 5) and spec.label == "QuotaCost" and spec.suffix == "quota" and spec.editor == &"integer" and spec.decode(100) == 100, "QuotaCost definition: " + String(type))
		for invalid in [0, 101, 1.5, true, "1"]: check(spec.decode(invalid) is PropertySpec.DecodeError, "QuotaCost rejects invalid runtime/JSON values")
	for type in [&"character", &"camera", &"detection"]:
		var spec := NodeTypes.spec(type, "faction")
		check(spec.default == ("red" if type == &"character" else "blue") and spec.options == PackedStringArray(["red", "blue"]) and spec.option_labels == {"red": "红方", "blue": "蓝方"} and spec.decode("green") is PropertySpec.DecodeError, "Factions are registered with display names: " + String(type))
	var actions := NodeTypes.spec(&"character", "actions")
	var unordered := [{"name": "destroy"}, {"name": "pick", "quota": 100}, {"name": "wait", "quota": 1}, {"name": "up", "quota": 2}]
	var ordered := [{"name": "up", "quota": 2}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 100}, {"name": "destroy"}]
	check(actions.decode(unordered) == ordered and actions.encode(unordered) == ordered, "Action decode and encode use fixed canonical order")
	for invalid in [null, {}, [], [null], [{}], [{"name": "unknown"}], [{"name": "wait", "quota": 1}, {"name": "wait", "quota": 2}], [{"name": "destroy", "quota": 1}], [{"name": "wait"}], [{"name": "wait", "quota": 1, "extra": 1}], [{"name": "wait", "quota": 0}], [{"name": "wait", "quota": 101}], [{"name": "wait", "quota": 1.0}], [{"name": "wait", "quota": true}]]:
		check(actions.decode(invalid) is PropertySpec.DecodeError, "Action list structure, required wait, identity and strict costs are checked")
	var doc := _document()
	_edit(doc, func(tx: SceneTransaction) -> void:
		tx.add_node("dynamicEntity", &"character")
		tx.set_value("character", "actions", unordered)
		for index in range(2, 11):
			var added := tx.add_node("dynamicEntity", &"character")
			tx.set_value(added.id, "position", Vector2i(index - 1, 0)))
	check(doc.node("character").props.actions == ordered and doc.node("character").props.actions.is_read_only() and doc.node("character").props.actions[0].is_read_only(), "Runtime actions are canonical and deeply frozen")
	unordered[2].quota = 9
	var copy := doc.node("character").clone()
	copy.props.actions[1].quota = 8
	check(doc.node("character").props.actions[1].quota == 1 and not copy.props.actions[1].is_read_only(), "Action candidates and clones do not alias frozen rows")
	for index in range(1, 11): check(doc.node("character" if index == 1 else "character_%d" % index).props.action_priority == index, "Unique defaults allocate the smallest free value")
	var tx := SceneTransaction.new(doc, "Eleventh character")
	tx.add_node("dynamicEntity", &"character")
	check(_has(tx.validate(), "NODE_COUNT"), "An eleventh character is rejected without inventing a priority")
	var swap := _edit(doc, SceneOps.set_unique_value.bind("character", "action_priority", 7))
	check(doc.node("character").props.action_priority == 7 and doc.node("character_7").props.action_priority == 1, "Unique property operation swaps two nodes atomically")
	swap.revert(doc)
	check(doc.node("character").props.action_priority == 1 and doc.node("character_7").props.action_priority == 7, "Single undo restores both priorities")
	tx = SceneTransaction.new(doc, "Duplicate priority")
	tx.set_value("character", "action_priority", 7)
	var errors := tx.validate()
	check(errors.size() == 2 and errors[0].code == "UNIQUE_VALUE" and errors[1].code == "UNIQUE_VALUE" and errors[0].field == "properties.action_priority" and errors[1].field == errors[0].field, "Duplicate priority diagnoses both characters at the property")
	_edit(doc, func(edit: SceneTransaction) -> void: edit.remove_node("character_3"))
	_edit(doc, func(edit: SceneTransaction) -> void:
		var added := edit.add_node("dynamicEntity", &"character")
		check(added.props.action_priority == 3, "Creation reuses the smallest freed unique value")
		edit.set_value(added.id, "position", Vector2i(2, 0)))

func _interaction_rules() -> void:
	var specs := NodeTypes.props(&"Map")
	check(specs.map(func(spec: PropertySpec) -> String: return spec.name) == ["name", "visible", "interaction_rule", "capture_catcher", "fps_health", "fps_attack_quota", "fps_attack_damage"], "Map rule properties follow the contracted order")
	check(specs.slice(2).map(func(spec: PropertySpec) -> Variant: return spec.default) == ["none", "red", 4, 1, 1] and specs.slice(2).all(func(spec: PropertySpec) -> bool: return spec.sim) and specs.slice(2).map(func(spec: PropertySpec) -> String: return spec.rule) == ["", "capture", "fps", "fps", "fps"], "Map rule defaults, ownership and sim flags are registered")
	check(specs[2].options == PackedStringArray(["none", "capture", "fps"]) and specs[2].group == "交互规则" and specs[3].group == "追逃" and specs[3].option_labels == {"red": "红方", "blue": "蓝方"} and specs[5].label == "attack 耗时（quota）" and specs[6].label == "attack 伤害（health）", "Rule names, labels, factions and groups come from the registry")
	var doc := _document()
	var original := doc.node("map")
	for field in ["fps_health", "fps_attack_quota", "fps_attack_damage"]:
		for value in [0, 101, 1.0, true]:
			var tx := SceneTransaction.new(doc, "Reject invalid rule input")
			tx.set_value("map", field, value)
			var errors := tx.validate()
			check(not errors.is_empty() and errors[0].field == "properties." + field and is_same(doc.node("map"), original), "Invalid integer rule setting rejects without changing the model: %s/%s" % [field, value])
	check(NodeTypes.spec(&"character", "actions").decode([{"name": "wait", "quota": 1}, {"name": "attack", "quota": 1}]) is PropertySpec.DecodeError and NodeTypes.spec(&"behaviorTree", "root").decode({"type": "act", "action": "attack"}) == {"type": "act", "action": "attack"}, "Rule action is valid in behavior act while persisted Action rows remain the eight standard actions")

func _init() -> void:
	_interaction_rules()
	_properties()
	_rules()
	_transactions()
	_ops()
	_registry_and_freeze()
	_terrain_changes()
	_generic_cell_targets()
	_camera()
	_event_layer()
	_object_signals()
	_character()
	finish("Scene model")
