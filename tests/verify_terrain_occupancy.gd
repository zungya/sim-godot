## Layer exclusivity across painting, kind loading and inspector changes.
extends SceneTree

const WorkspaceFixture = preload("res://tests/helpers/workspace_fixture.gd")

var checks := 0
var failures: Array[String] = []
var native := false
var view: MapView

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _frames(count := 5) -> void:
	for index in count: await process_frame

func _add(m: Dictionary, kind: String) -> Dictionary:
	var item := MapLayers.add_item(m, "staticEntity", "terrain")
	TerrainRegion.set_preset(item, kind, m)
	return item

func _model_checks() -> void:
	var m := {"scene_items": [], "w": 10, "h": 10}
	var a := _add(m, "ground_preset")
	var b := _add(m, "wall_preset")
	var occupied := Vector2i(2, 2)
	TerrainRegion.apply_cells(a, m, [occupied, Vector2i(8, 8)])
	_check(TerrainRegion.apply_cells(b, m, [occupied]) and a.terrain_cells.has(occupied), "Default ground and wall can occupy one cell on distinct simulation layers")
	TerrainRegion.apply_cells(b, m, [occupied], true)
	TerrainRegion.set_attribute(b, "collision_layer", 1, m)
	var conflict := TerrainRegion.occupancy_conflict(b, m, {occupied: true}, "wall_preset")
	_check(conflict.get("layer") == 1 and conflict.get("cell") == occupied and conflict.get("other_id") == a.id, "The conflict identifies the occupied coordinate, shared Layer and other node")
	var before := b.duplicate(true)
	_check(not TerrainRegion.apply_cells(b, m, [Vector2i(3, 2), occupied]) and b == before, "A conflicting batch adds no cells and changes no revision or attributes")
	_check(TerrainRegion.occupancy_conflict(a, m, {occupied: true}, "ground_preset").is_empty() and not TerrainRegion.apply_cells(a, m, [occupied]), "A node does not conflict with itself and repainting remains idempotent")
	MapLayers.set_visible(m, MapLayers.item_key(a), false)
	TerrainRegion.set_attribute(a, "opacity", 0, m)
	TerrainRegion.set_attribute(a, "collision_mask", 0, m)
	TerrainRegion.set_attribute(b, "collision_mask", 0, m)
	TerrainRegion.set_attribute(b, "priority", 100, m)
	_check(not TerrainRegion.apply_cells(b, m, [occupied]), "Hidden transparent terrain still occupies its Layer regardless of Mask or Priority")
	_check(TerrainRegion.set_attribute(b, "collision_layer", 2, m) and TerrainRegion.apply_cells(b, m, [occupied]), "Different Layers allow overlapping terrain cells")
	before = b.duplicate(true)
	_check(not TerrainRegion.set_attribute(b, "collision_layer", 3, m) and b == before, "Adding any shared Layer bit is rejected without changing the binding")
	_check(TerrainRegion.set_attribute(b, "collision_layer", 1 << 31, m), "Bit 32 can be assigned independently")
	conflict = TerrainRegion.occupancy_conflict(a, m, {occupied: true}, "ground_preset", 1 << 31)
	_check(conflict.get("layer") == 32 and not TerrainRegion.set_attribute(a, "collision_layer", 1 << 31, m), "Bit 32 uses the same exclusivity rule")
	before = b.duplicate(true)
	_check(not TerrainRegion.set_preset(b, "floor_preset", m) and b == before and not b.terrain_attributes.has("floor_preset"), "Switching to a conflicting default kind preserves the old kind and does not create a new attribute copy")
	var selection := _add(m, "")
	_check(TerrainRegion.apply_cells(selection, m, [occupied, Vector2i(4, 4)]), "Unloaded groups can select occupied coordinates")
	before = selection.duplicate(true)
	_check(not TerrainRegion.set_preset(selection, "floor_preset", m) and selection == before, "Loading a kind into a preselected conflict is rejected without changing the selection")
	_check(TerrainRegion.set_preset(a, "", m) and TerrainRegion.set_preset(selection, "floor_preset", m), "Unloading a kind releases occupancy while retaining its coordinates")
	_check(TerrainRegion.apply_cells(selection, m, [occupied], true) and TerrainRegion.set_preset(a, "ground_preset", m), "Erasing releases a cell for another terrain binding")
	_check(TerrainRegion.set_attribute(b, "collision_layer", 0, m) and TerrainRegion.apply_cells(b, m, [Vector2i(4, 4)]), "A group with no Layer bits does not reserve a simulation layer")
	var other_map := {"scene_items": [], "w": 10, "h": 10}
	var same_id := _add(other_map, "floor_preset")
	_check(same_id.id == a.id and TerrainRegion.apply_cells(same_id, other_map, [occupied]), "Occupancy is scoped to the map even when node IDs match")
	var retained := {"scene_items": [], "w": 10, "h": 10}
	var first := _add(retained, "ground_preset")
	var second := _add(retained, "wall_preset")
	TerrainRegion.set_attribute(second, "collision_layer", 2, retained)
	TerrainRegion.apply_cells(first, retained, [Vector2i(8, 8)])
	TerrainRegion.apply_cells(second, retained, [Vector2i(8, 8)])
	retained.w = 4
	retained.h = 4
	_check(TerrainRegion.visible_cells(second, retained).is_empty() and not TerrainRegion.set_attribute(second, "collision_layer", 1, retained), "Retained coordinates also prevent conflicts that would resurface after grid expansion")
	# Save an independent target kind on Layer 3, then switch away before painting.
	var cached := {"scene_items": [], "w": 10, "h": 10}
	var target := _add(cached, "wall_preset")
	TerrainRegion.set_attribute(target, "collision_layer", 4, cached)
	TerrainRegion.set_preset(target, "ground_preset", cached)
	TerrainRegion.apply_cells(target, cached, [occupied])
	var blocker := _add(cached, "floor_preset")
	TerrainRegion.set_attribute(blocker, "collision_layer", 4, cached)
	TerrainRegion.apply_cells(blocker, cached, [occupied])
	before = target.duplicate(true)
	_check(not TerrainRegion.set_preset(target, "wall_preset", cached) and target == before, "Reloading a cached kind checks its saved Layer rather than the preset default")
	_check(TerrainPresets.attributes("wall_preset").collision_layer == 2, "Occupancy handling never edits the preset library defaults")

func _point(cell: Vector2i) -> Vector2:
	return view.global_position + MapView.ORIGIN + view.cam + (Vector2(cell) + Vector2.ONE * 0.5) * float(view.map.cell) * view.zoom

func _motion(point: Vector2) -> void:
	if native:
		Input.warp_mouse(root.get_final_transform() * point)
		await _frames(2)
	var event := InputEventMouseMotion.new()
	event.position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if view.terrain_tool.active else 0
	root.push_input(event, true)
	await _frames(2)

func _mouse(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)
	await _frames(2)

func _click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	await _motion(point)
	await _mouse(point, true)
	await _mouse(point, false)
	await _frames()

func _drag(a: Vector2i, b: Vector2i) -> void:
	await _motion(_point(a))
	await _mouse(_point(a), true)
	await _motion(_point(b))
	await _mouse(_point(b), false)

func _clean(ed: EditorWorkspace) -> void:
	ed._dirty = false
	ed._map_states[ed.current_map_index].dirty = false
	ed.status_bar.set_dirty(false)
	ed.viewport_workspace.set_dirty(ed.current_map_index, str(view.map.name), false)

func _init() -> void:
	native = "--native" in OS.get_cmdline_user_args()
	_model_checks()
	var preview: WorkspacePreview = WorkspaceFixture.create_preview()
	root.add_child(preview)
	await _frames(20)
	if native: root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	await _frames()
	var ed := preview.application.workspace
	view = ed.map_view
	var library := ed.viewport_workspace.terrain_panel
	var panel := ed.inspector.terrain
	var m := view.map
	ed.request_tree_action("staticEntity", "terrain")
	await _click(library.cards.ground_preset)
	await _click(ed.toolbar.tool_buttons.terrain_rect)
	await _drag(Vector2i(8, 8), Vector2i(9, 9))
	var first: Dictionary = m.scene_items.back()
	var first_key := MapLayers.item_key(first)
	_check(first.terrain_cells.size() == 4, "The first loaded group paints a four-cell region")
	ed.request_tree_action("staticEntity", "terrain")
	await _click(library.cards.wall_preset)
	# Move the wall to Layer 1 to exercise same-layer rejection despite its default.
	await _click(panel.layer_edit.buttons[0])
	await _click(panel.layer_edit.buttons[1])
	await _click(ed.toolbar.tool_buttons.terrain_brush)
	var second: Dictionary = m.scene_items.back()
	var second_key := MapLayers.item_key(second)
	_clean(ed)
	var before := second.duplicate(true)
	await _drag(Vector2i(8, 8), Vector2i(8, 8))
	_check(second == before and not ed._dirty and not ed._map_states[0].dirty, "Same-Layer painting is rejected without changing cells or dirty state")
	_check(view.navigation_hint.text.contains("已拒绝") and view.navigation_hint.text.contains("<8, 8>") and view.navigation_hint.text.contains("Layer 1") and view.navigation_hint.text.contains(str(first.name)), "The footer names the conflict coordinate, Layer and occupant")
	_check(not ed.new_map_dialog.visible and not ed.grid_init_window.visible and not ed.grid_size_dialog.visible and not ed.delete_map_dialog.visible, "Occupancy rejection does not open a dialog")
	await _motion(_point(Vector2i(6, 8)))
	await _mouse(_point(Vector2i(6, 8)), true)
	await _motion(_point(Vector2i(7, 8)))
	_check(second.terrain_cells.is_empty() and view.scene._preview_active and view.terrain_cell_count.text == "已选 2 格" and not ed._dirty, "A brush stroke previews cells live without committing them")
	await _motion(_point(Vector2i(8, 8)))
	await _mouse(_point(Vector2i(8, 8)), false)
	_check(second == before and not view.terrain_tool.active and not view.scene._preview_active and view.terrain_cell_count.text == "已选 0 格" and not ed._dirty, "A late conflict rejects the complete brush stroke and clears its preview")
	await _click(ed.toolbar.tool_buttons.terrain_rect)
	await _drag(Vector2i(6, 6), Vector2i(9, 9))
	_check(second == before and not view.scene._preview_active and not ed._dirty, "A partly occupied rectangle is rejected as a whole")
	ed.set_layer_visibility(first_key, false)
	_clean(ed)
	await _drag(Vector2i(8, 8), Vector2i(8, 8))
	_check(second == before and view.navigation_hint.text.contains("已拒绝") and not ed._dirty, "A hidden terrain still blocks painting on its Layer")
	ed.set_layer_visibility(first_key, true)
	await _click(library.cards.wall_preset)
	await _drag(Vector2i(8, 8), Vector2i(9, 9))
	_check(second.terrain_preset.is_empty() and second.terrain_cells.size() == 4, "An unloaded group can preselect coordinates already occupied by terrain")
	_clean(ed)
	before = second.duplicate(true)
	await _click(library.cards.floor_preset)
	_check(second == before and library.selected_preset().is_empty() and view.terrain_preset.is_empty() and panel.preset_id.is_empty() and panel.color_edit.disabled and not ed._dirty, "Conflicting kind loading restores the canceled library, canvas and inspector state")
	_check(not library.cards.floor_preset.button_pressed and not second.terrain_attributes.has("floor_preset") and view.navigation_hint.text.contains("已拒绝"), "A failed load does not leave a selected card or create a default attribute copy")
	if native:
		DirAccess.make_dir_recursive_absolute("res://.godot/previews")
		for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
			root.size = dimensions
			await _frames()
			root.get_texture().get_image().save_png("res://.godot/previews/terrain-conflict-%d.png" % dimensions.x)
			_check(view.navigation_hint.tooltip_text.contains("Layer 1") and not view.navigation_hint.get_global_rect().intersects(view.terrain_cell_count.get_global_rect()), "The conflict footer preserves the count and full hover text at " + str(dimensions))
		root.size = Vector2i(1440, 900)
		await _frames()
	ed.select_entity(first_key)
	await _click(library.cards.ground_preset)
	ed.select_entity(second_key)
	await _click(library.cards.wall_preset)
	_check(second.terrain_preset == "wall_preset" and second.terrain_cells.size() == 4 and view._terrain_notice.is_empty(), "Unloading the occupant allows the preselected group to load successfully")
	await _click(panel.layer_edit.buttons[1])
	await _click(panel.layer_edit.buttons[0])
	ed.select_entity(first_key)
	await _click(library.cards.ground_preset)
	_check(first.terrain_preset == "ground_preset" and TerrainRegion.attributes(second).collision_layer == 2, "Different Layers permit two loaded groups at the same coordinates")
	_clean(ed)
	await _click(panel.layer_edit.buttons[1])
	_check(TerrainRegion.attributes(first).collision_layer == 1 and panel.layer_edit.value == 1 and not panel.layer_edit.buttons[1].button_pressed and not ed._dirty and view.navigation_hint.text.contains("Layer 2"), "A conflicting Layer click restores the model and button state")
	ed.select_entity(second_key)
	_clean(ed)
	before = second.duplicate(true)
	await _click(library.cards.floor_preset)
	_check(second == before and library.selected_preset() == "wall_preset" and library.cards.wall_preset.button_pressed and not library.cards.floor_preset.button_pressed and panel.preset_id == "wall_preset" and panel.layer_edit.value == 2 and not ed._dirty, "A conflicting kind switch restores the previous loaded kind and its saved attributes")
	await _click(panel.mask_edit.buttons[0])
	await _click(panel.mask_edit.buttons[0])
	ed.select_entity(first_key)
	panel.priority.value = 100
	_clean(ed)
	await _click(panel.layer_edit.buttons[1])
	_check(TerrainRegion.attributes(first).collision_layer == 1 and TerrainRegion.attributes(second).collision_mask == 0 and not ed._dirty, "Mask zero and high Priority cannot bypass Layer exclusivity in the inspector")
	ed.select_entity(second_key)
	await _click(ed.toolbar.tool_buttons.terrain_erase_rect)
	await _drag(Vector2i(8, 8), Vector2i(9, 9))
	ed.select_entity(first_key)
	await _click(panel.layer_edit.buttons[1])
	_check(second.terrain_cells.is_empty() and TerrainRegion.attributes(first).collision_layer == 3 and view._terrain_notice.is_empty(), "Erasing releases occupancy and enables a formerly rejected Layer change")
	ed.select_entity(second_key)
	await _click(ed.toolbar.tool_buttons.terrain_brush)
	_clean(ed)
	await _motion(_point(Vector2i(15, 15)))
	await _mouse(_point(Vector2i(15, 15)), true)
	await _motion(_point(Vector2i(16, 15)))
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	escape.pressed = false
	root.push_input(escape, true)
	await _mouse(_point(Vector2i(16, 15)), false)
	_check(second.terrain_cells.is_empty() and not ed._dirty and not view.scene._preview_active, "Canceling a brush gesture leaves no cells or dirty changes")
	await _drag(Vector2i(8, 8), Vector2i(8, 8))
	_check(second.terrain_cells.is_empty() and view.navigation_hint.text.contains("Layer 2"), "The released group cannot paint back into another group's newly assigned Layer")
	view._terrain_notice_time = 0
	await _frames(2)
	_check(view._terrain_notice.is_empty() and view.navigation_hint.text.contains(MapView.navigation_modifier_name()) and view.navigation_hint.tooltip_text.is_empty(), "The rejection notice expires back to camera instructions")
	var other_map := m.duplicate(true)
	other_map.scene_items = []
	other_map.name = "Occupancy other map"
	ed.add_map(other_map)
	ed.request_tree_action("staticEntity", "terrain")
	await _click(library.cards.wall_preset)
	await _drag(Vector2i(8, 8), Vector2i(8, 8))
	_check(other_map.scene_items[0].terrain_cells.size() == 1 and TerrainRegion.attributes(other_map.scene_items[0]).collision_layer == 2 and first.terrain_cells.size() == 4, "Painting a matching Layer and coordinate in another map remains independent")
	ed.select_map(0)
	_check(view._terrain_notice.is_empty() and view.scene.selected == second_key, "Map switching clears the old notice and restores the selected group")
	preview.application.show_project_manager()
	_check(view.map.is_empty() and view._terrain_notice.is_empty() and not view.terrain_tool.active, "Closing the project clears pending strokes and conflict notices")
	print("Terrain occupancy verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
