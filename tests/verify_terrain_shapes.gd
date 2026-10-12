## Anchored line and outline gestures, cancellation, occupancy and document persistence.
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

func _frames(count := 4) -> void:
	for frame in count: await process_frame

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

func _key(code: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	root.push_input(event, true)
	await _frames(2)

func _click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	await _motion(point)
	await _mouse(point, true)
	await _mouse(point, false)

func _drag(a: Vector2i, b: Vector2i) -> void:
	await _motion(_point(a))
	await _mouse(_point(a), true)
	await _motion(_point(b))
	await _mouse(_point(b), false)

func _cells(values: Array[Vector2i]) -> Dictionary:
	var result := {}
	for cell in values: result[cell] = true
	return result

func _geometry_checks() -> void:
	var m := {"w": 10, "h": 10}
	var outline := TerrainRegion.rectangle_outline_cells(Vector2i(2, 3), Vector2i(6, 7), m)
	_check(outline.size() == 16 and _cells(outline).size() == 16 and not outline.has(Vector2i(4, 5)), "A 5 by 5 outline has sixteen unique perimeter cells and no interior")
	_check(_cells(outline) == _cells(TerrainRegion.rectangle_outline_cells(Vector2i(6, 7), Vector2i(2, 3), m)), "Reversing a rectangle drag preserves its perimeter")
	_check(TerrainRegion.rectangle_outline_cells(Vector2i(3, 3), Vector2i(3, 3), m) == [Vector2i(3, 3)], "A click produces one outline cell")
	_check(TerrainRegion.rectangle_outline_cells(Vector2i(2, 3), Vector2i(6, 3), m).size() == 5 and TerrainRegion.rectangle_outline_cells(Vector2i(2, 3), Vector2i(2, 7), m).size() == 5, "Single-row and single-column outlines contain no duplicate corners")
	var clipped := TerrainRegion.rectangle_outline_cells(Vector2i(-3, -2), Vector2i(2, 2), m)
	_check(clipped.size() == 8 and _cells(clipped).size() == 8 and not clipped.has(Vector2i(1, 1)), "Clipped outlines stay inside the grid and retain an empty interior")
	_check(TerrainRegion.rectangle_outline_cells(Vector2i(11, 11), Vector2i(14, 14), m).is_empty(), "An outline wholly outside the grid produces no cells")
	var all_octants := true
	for end in [Vector2i(8, 5), Vector2i(2, 5), Vector2i(5, 8), Vector2i(5, 2), Vector2i(8, 7), Vector2i(7, 8), Vector2i(2, 7), Vector2i(3, 8), Vector2i(8, 3), Vector2i(7, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(5, 5)]:
		var line := TerrainRegion.line_cells(Vector2i(5, 5), end)
		all_octants = all_octants and line[0] == Vector2i(5, 5) and line[-1] == end and line.size() == maxi(absi(end.x - 5), absi(end.y - 5)) + 1 and _cells(line).size() == line.size()
		for index in range(1, line.size()):
			var step := line[index] - line[index - 1]
			all_octants = all_octants and absi(step.x) <= 1 and absi(step.y) <= 1
	_check(all_octants, "Lines include both endpoints with continuous unique cells in every octant")

func _init() -> void:
	native = "--native" in OS.get_cmdline_user_args()
	_geometry_checks()
	var preview := WorkspaceFixture.create_preview()
	root.add_child(preview)
	await _frames(20)
	if native: root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	await _frames()
	var ed := preview.application.workspace
	view = ed.map_view
	var toolbar := ed.toolbar
	var m := view.map
	ed.set_layer_visibility("image", false)
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var item: Dictionary = m.scene_items.back()
	var node_key := MapLayers.item_key(item)
	_check(toolbar.tool_buttons.terrain_line.visible and not toolbar.tool_buttons.terrain_line.disabled and toolbar.tool_buttons.terrain_rect_outline.visible and not toolbar.tool_buttons.terrain_rect_outline.disabled, "Both new tools are available without loading a terrain kind")
	toolbar.set_map_size_text(10000, 1)
	toolbar.set_zoom_text(16)
	await _frames()
	_check(toolbar.get_combined_minimum_size().x <= ed.viewport_workspace.custom_minimum_size.x, "All tools and the widest valid map size fit the center's minimum width")
	toolbar.set_map_size_text(m.w, m.h)
	toolbar.set_zoom_text(view.zoom)
	var split: HSplitContainer = ed.get_node("%InspectorSplit")
	var previous_offset := split.split_offset
	split.split_offset = -10000
	await _frames(8)
	_check(toolbar.get_global_rect().end.x <= view.get_global_rect().end.x + 1 and toolbar.get_global_rect().grow(1).encloses(toolbar.map_size_lbl.get_global_rect()), "Narrowing the center keeps the complete toolbar within the canvas width")
	split.split_offset = previous_offset
	await _frames(8)
	await _click(toolbar.tool_buttons.terrain_line)
	_check(view.interaction == "terrain_line" and view.navigation_hint.text.contains("直线") and view.navigation_hint.text.contains("未加载地形"), "The line button switches the tool and its contextual hint")
	await _motion(_point(Vector2i(3, 3)))
	await _mouse(_point(Vector2i(3, 3)), true)
	await _motion(_point(Vector2i(7, 3)))
	_check(item.terrain_cells.is_empty() and view.scene.terrain_selection_cell_count() == 5, "A line previews from its fixed starting cell without changing the model")
	await _motion(_point(Vector2i(7, 7)))
	_check(view.terrain_tool._pending.size() == 5 and not view.terrain_tool._pending.has(Vector2i(7, 3)) and view.terrain_tool._pending.has(Vector2i(5, 5)), "Moving the endpoint replaces the previous line instead of keeping the cursor trail")
	await _mouse(_point(Vector2i(7, 7)), false)
	_check(item.terrain_cells == _cells(TerrainRegion.line_cells(Vector2i(3, 3), Vector2i(7, 7))) and not view.scene._preview_active, "Release commits exactly the inclusive diagonal line")
	var before: Dictionary = item.terrain_cells.duplicate()
	await _motion(_point(Vector2i(10, 3)))
	await _mouse(_point(Vector2i(10, 3)), true)
	await _motion(_point(Vector2i(14, 6)))
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	await _mouse(_point(Vector2i(14, 6)), false)
	_check(item.terrain_cells == before and not view.scene._preview_active and view.terrain_cell_count.text == "已选 5 格", "Escape discards a line preview and restores its committed count")
	await _drag(Vector2i(10, 8), Vector2i(10, 4))
	await _drag(Vector2i(12, 4), Vector2i(12, 4))
	_check(item.terrain_cells.size() == 11 and item.terrain_cells.has(Vector2i(10, 6)) and item.terrain_cells.has(Vector2i(12, 4)), "Reverse vertical lines and a single-cell line both commit correctly")
	await _click(toolbar.tool_buttons.terrain_rect_outline)
	_check(view.interaction == "terrain_rect_outline" and view.navigation_hint.text.contains("矩形边缘"), "The outline button switches the tool and its hint")
	await _motion(_point(Vector2i(15, 10)))
	await _mouse(_point(Vector2i(15, 10)), true)
	await _motion(_point(Vector2i(21, 16)))
	await _motion(_point(Vector2i(19, 14)))
	_check(item.terrain_cells.size() == 11 and view.terrain_tool._pending.size() == 16 and not view.terrain_tool._pending.has(Vector2i(21, 16)) and view.terrain_cell_count.text == "已选 27 格", "Resizing an outline replaces its preview and counts only the four edges")
	await _mouse(_point(Vector2i(19, 14)), false)
	_check(item.terrain_cells.size() == 27 and item.terrain_cells.has(Vector2i(15, 12)) and item.terrain_cells.has(Vector2i(17, 14)) and not item.terrain_cells.has(Vector2i(17, 12)), "An outline commits one-cell-wide edges with an empty interior")
	var revision: int = item.terrain_revision
	await _drag(Vector2i(19, 14), Vector2i(15, 10))
	_check(item.terrain_cells.size() == 27 and item.terrain_revision == revision, "Reverse outline drags are identical and repainting is idempotent")
	for tool in ["terrain_line", "terrain_rect_outline"]:
		await _click(toolbar.tool_buttons[tool])
		before = item.terrain_cells.duplicate()
		await _motion(_point(Vector2i(25, 10)))
		await _mouse(_point(Vector2i(25, 10)), true)
		await _motion(_point(Vector2i(29, 14)))
		await _key(KEY_ESCAPE, true)
		await _key(KEY_ESCAPE, false)
		await _mouse(_point(Vector2i(29, 14)), false)
		_check(item.terrain_cells == before and not view.terrain_tool.active and not view.scene._preview_active, "Escape cancels the complete " + tool + " gesture")
		await _mouse(_point(Vector2i(25, 10)), true)
		await _motion(_point(Vector2i(29, 14)))
		await _key(KEY_META if OS.get_name() == "macOS" else KEY_CTRL, true)
		await _mouse(_point(Vector2i(29, 14)), false)
		await _key(KEY_META if OS.get_name() == "macOS" else KEY_CTRL, false)
		_check(item.terrain_cells == before and not view.scene._preview_active, "Camera navigation cancels pending " + tool + " additions")
	var text := SceneCodec.parse_document(ed.scene_documents.session.source_for(m, node_key))
	_check(text.ok and text.document.properties.terrain_cells.size() == 27 and ed.inspector.terrain.cells_header.text == "选中单元格 (27)", "Shape edits synchronize node text and Inspector coordinates")
	await _click(ed.viewport_workspace.terrain_panel.cards.wall_preset)
	_check(item.terrain_preset == "wall_preset" and item.terrain_cells.size() == 27, "A kind can load onto the existing line and outline selection")
	_check(ed.save_project(), "A project containing both new shapes saves successfully")
	var restored := ProjectStore.load_project(ed.project_path)
	var saved_item := MapLayers.find_item(restored.maps[0], node_key) if restored.ok else {}
	_check(restored.ok and saved_item.get("terrain_cells", {}) == item.terrain_cells and saved_item.get("terrain_preset", "") == "wall_preset", "Saved line and outline cells reopen with their exact coordinates and kind")
	if native:
		DirAccess.make_dir_recursive_absolute("res://.godot/previews")
		for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
			root.size = dimensions
			await _frames(12)
			root.get_texture().get_image().save_png("res://.godot/previews/terrain-shapes-%d.png" % dimensions.x)
			for tool in ["terrain_line", "terrain_rect_outline"]:
				_check(toolbar.get_global_rect().grow(1).encloses(toolbar.tool_buttons[tool].get_global_rect()), "The new tool button fits at " + str(dimensions) + ": " + tool)
		root.size = Vector2i(1440, 900)
		await _frames()
	var blocker := MapLayers.add_item(m, "staticEntity", "terrain")
	TerrainRegion.set_preset(blocker, "ground_preset", m)
	TerrainRegion.apply_cells(blocker, m, [Vector2i(4, 4), Vector2i(8, 6)])
	ed.mark_map_changed()
	ed.request_tree_action("staticEntity", "terrain")
	var blocked: Dictionary = m.scene_items.back()
	var blocked_key := MapLayers.item_key(blocked)
	await _click(ed.viewport_workspace.terrain_panel.cards.ground_preset)
	_check(ed.save_project(), "A clean saved occupancy baseline is available for the new tools")
	blocked = MapLayers.find_item(m, blocked_key)
	await _click(toolbar.tool_buttons.terrain_line)
	await _drag(Vector2i(2, 2), Vector2i(6, 6))
	_check(blocked.terrain_cells.is_empty() and not ed.has_unsaved_changes() and not view.scene._preview_active and view.navigation_hint.text.contains("Layer 1"), "A line crossing an occupied cell is rejected atomically without dirty changes")
	await _click(toolbar.tool_buttons.terrain_rect_outline)
	await _drag(Vector2i(2, 2), Vector2i(6, 6))
	_check(blocked.terrain_cells.size() == 16 and not blocked.terrain_cells.has(Vector2i(4, 4)), "An occupant inside a hollow rectangle does not block its unoccupied edges")
	_check(ed.save_project(), "The valid outline saves before checking an edge conflict")
	blocked = MapLayers.find_item(m, blocked_key)
	before = blocked.terrain_cells.duplicate()
	await _click(toolbar.tool_buttons.terrain_rect_outline)
	await _drag(Vector2i(6, 6), Vector2i(10, 10))
	_check(blocked.terrain_cells == before and not ed.has_unsaved_changes() and not view.scene._preview_active and view.navigation_hint.text.contains("<8, 6>"), "An occupied rectangle edge rejects the whole outline and preserves the saved selection")
	ed.set_layer_visibility("staticEntity", false)
	_check(toolbar.tool_buttons.terrain_line.disabled and toolbar.tool_buttons.terrain_rect_outline.disabled, "Inherited hiding disables both shape tools")
	ed.select_entity("grid")
	_check(not toolbar.tool_buttons.terrain_line.visible and not toolbar.tool_buttons.terrain_rect_outline.visible and view.interaction == "select", "Leaving terrain removes both shape tools")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	print("Terrain shapes verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	quit(0 if failures.is_empty() else 1)
