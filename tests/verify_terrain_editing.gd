extends VerifySuite

func _topology() -> void:
	var all_ok := true
	# Exhaust every 3x3 configuration, including corner contacts, holes and islands.
	for mask in 512:
		var cells := {}
		for bit in 9:
			if mask & (1 << bit): cells[Vector2i(bit % 3, bit / 3)] = true
		var geometry := CellGeometry.build(cells)
		var area := 0
		for run: Rect2i in geometry.runs: area += run.get_area()
		var perimeter := 0
		for cell in cells:
			for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				if not cells.has(cell + direction): perimeter += 1
		var outlined := 0
		var signed_area := 0.0
		for contour: PackedVector2Array in geometry.contours:
			all_ok = all_ok and contour.size() >= 5 and contour[0] == contour[-1]
			for index in range(contour.size() - 1):
				var a := contour[index]
				var b := contour[index + 1]
				outlined += roundi(absf(b.x - a.x) + absf(b.y - a.y))
				signed_area += a.cross(b) * 0.5
		all_ok = all_ok and area == cells.size() and outlined == perimeter and is_equal_approx(signed_area, area)
	check(all_ok, "All 512 cell layouts preserve fill area, holes, closed contours and exposed-edge perimeter")
	var diagonal := CellGeometry.build({Vector2i(0, 0): true, Vector2i(1, 1): true})
	check(diagonal.contours.size() == 2, "Diagonal contact produces two polygons without crossing outlines")
	var full := {}
	for y in 100:
		for x in 100: full[Vector2i(x, y)] = true
	var started := Time.get_ticks_msec()
	var maximum := CellGeometry.build(full)
	check(maximum.contours.size() == 1 and maximum.contours[0].size() == 5 and maximum.runs.size() == 100, "10,000 connected cells reduce to one rectangular boundary and 100 fill runs")
	print("10,000-cell geometry: ", Time.get_ticks_msec() - started, " ms")

func _init() -> void: call_deferred("_run")

func _same_rgb(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.025 and absf(a.g - b.g) < 0.025 and absf(a.b - b.b) < 0.025

func _rendering(f: UIFixture) -> void:
	f.add_map("Rendering")
	var id := f.add_node(&"terrain")
	var ring: Array[Vector2i] = []
	for y in range(4, 9):
		for x in range(4, 9):
			if x != 6 or y != 6: ring.append(Vector2i(x, y))
	f.edit_cells(id, ring)
	f.context.edit("Hide image and grid", func(tx: SceneTransaction) -> void:
		SceneOps.set_visible(tx, "image", false)
		SceneOps.set_visible(tx, "grid", false))
	var view := f.workspace.map_view
	await f.move(Vector2(5, 5))
	var point := Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(5, 5)))
	var presets_ok := true
	for kind in TerrainPresets.KINDS:
		await f.click(f.workspace.viewport_workspace.terrain_panel.cards[kind])
		await frames()
		var pixel := root.get_texture().get_image().get_pixelv(point)
		presets_ok = presets_ok and _same_rgb(pixel, TerrainPresets.KINDS[kind].color.blend(MapScene.CELL_FILL))
	check(presets_ok, "All preset fills render their library color beneath the selection tint")
	var image := root.get_texture().get_image()
	var hole := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(6, 6))))
	var edge_point := f.cell_point(view, Vector2i(4, 5)) - Vector2(view.document.cell_px() * view.zoom * 0.5, 0)
	var edge := image.get_pixelv(Vector2i(root.get_final_transform() * edge_point))
	check(_same_rgb(hole, Color.BLACK) and edge.r > 0.6 and edge.r > edge.g + 0.12, "Native holes stay dark and exposed polygon boundaries remain pink")
	await f.click(f.workspace.viewport_workspace.terrain_panel.cards[f.context.selected_node().props.kind])
	check(_same_rgb(root.get_texture().get_image().get_pixelv(point), Color.BLACK.blend(MapScene.CELL_FILL)), "An unloaded selection renders only its translucent tint")
	f.context.select("grid")
	await frames()
	check(_same_rgb(root.get_texture().get_image().get_pixelv(point), Color.BLACK), "An unloaded unselected group contributes no fill")
	f.context.select(id)
	f.context.edit("Color and opacity", func(tx: SceneTransaction) -> void:
		SceneOps.set_terrain_kind(tx, id, "floor_preset")
		tx.set_value(id, "color", Color("734c92"))
		tx.set_value(id, "opacity", 0.65))
	f.context.select("grid")
	await frames()
	check(_same_rgb(root.get_texture().get_image().get_pixelv(point), Color.BLACK.blend(Color(Color("734c92"), 0.65))), "An unselected loaded group renders its edited color and opacity without selection tint")

func _empty_preview(f: UIFixture) -> void:
	f.add_map("Empty preview")
	var id := f.add_node(&"terrain")
	f.edit_cells(id, [Vector2i(4, 4)])
	await frames()
	var view := f.workspace.map_view
	var original := f.context.selected_node()
	await f.click(f.workspace.toolbar.tool_buttons.terrain_erase)
	var point := f.cell_point(view, Vector2i(4, 4))
	await f.move(point)
	f.mouse_button(point, true)
	await frames()
	check(view.tool.preview_active and view.tool.preview_cells().is_empty() and view.tool.selection_count() == 0
		and f.context.selected_node() == original, "Erasing the last cell shows an empty preview without changing the model")
	f.mouse_button(point, false)
	check(f.context.selected_node().props.cells.is_empty() and not view.tool.preview_active, "Release commits the empty selection and clears its preview")
	f.context.undo()
	check(f.context.selected_node() == original, "One undo restores the last erased cell exactly")

func _edit_cancellation(f: UIFixture) -> void:
	var view := f.workspace.map_view
	var id := f.context.selected_id()
	f.context.set_tool(&"terrain_brush")
	var point := f.cell_point(view, Vector2i(7, 7))
	await f.move(point)
	f.mouse_button(point, true)
	await f.move(f.cell_point(view, Vector2i(9, 7)), root, Vector2.ZERO, true)
	f.context.edit("During gesture", SceneOps.rename.bind(id, "Changed during gesture"))
	f.mouse_button(point, false)
	check(not view.tool.active and f.context.selected_node().props.cells == {Vector2i(4, 4): true}, "A document edit cancels the unfinished brush before release")
	await f.move(point)
	f.mouse_button(point, true)
	f.context.undo()
	f.mouse_button(point, false)
	check(not view.tool.active and f.context.selected_node().props.name == "terrain"
		and f.context.selected_node().props.cells == {Vector2i(4, 4): true}, "Undo cancels the brush and restores only the committed edit")

func _switch_cancellation(f: UIFixture) -> void:
	var session := f.context.active
	var id := f.context.selected_id()
	var original := f.context.selected_node()
	var view := f.workspace.map_view
	var failed := PackedStringArray()
	var reasons := ["selection", "tool", "document"]
	if f.native: reasons.append("focus")
	for reason in reasons:
		if reason == "focus":
			root.grab_focus()
			var deadline := Time.get_ticks_msec() + 3000
			while not root.has_focus() and Time.get_ticks_msec() < deadline: await frames(1)
			if not root.has_focus(): failed.append("focus acquisition")
		f.context.select(id)
		f.context.set_tool(&"terrain_brush")
		var tool := view.tool
		var point := f.cell_point(view, Vector2i(7, 7))
		await f.move(point)
		f.mouse_button(point, true)
		await f.move(f.cell_point(view, Vector2i(9, 7)), root, Vector2.ZERO, true)
		if not tool.active: failed.append(reason + " start")
		match reason:
			"selection": f.context.select("grid")
			"tool": f.context.set_tool(&"terrain_line")
			"document":
				f.add_map("Cancel switch")
				f.context.activate(session)
			"focus":
				f.workspace.new_map_dialog.load_basemap(f.image_path)
				f.workspace.grid_init_window.grab_focus()
				await frames()
				f.workspace.grid_init_window.cancel()
				root.grab_focus()
				await frames()
		f.mouse_button(point, false)
		if tool.active or tool.preview_active or session.document.node(id) != original: failed.append(reason)
	check(failed.is_empty(), "Selection/tool/document/focus changes cancel without committing; failing triggers: " + str(failed))

func _run() -> void:
	_topology()
	var f := UIFixture.new(self)
	await f.start()
	var view := f.workspace.map_view
	check(not f.workspace.toolbar.tool_buttons.terrain_brush.visible and not view.selection_count_label.visible, "Terrain tools and count stay absent outside terrain")
	var id := f.add_node(&"terrain")
	await frames()
	check(view.selection_count_label.text == "0 cells selected" and not f.workspace.toolbar.tool_buttons.terrain_brush.disabled, "An unloaded group enables selection tools with an empty count")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_brush)
	var events := {"edit": 0}
	f.context.document_edited.connect(func(_session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void: events.edit += 1)
	await f.drag(view, [Vector2i(2, 2), Vector2i(3, 2), Vector2i(5, 2)])
	check(f.context.selected_node().props.cells.size() == 4 and events.edit == 1 and f.context.selected_node().props.kind.is_empty(), "Multiple brush movements interpolate cells and commit exactly one edit without requiring a kind")
	var before := f.context.selected_node()
	var geometry := view.scene.cell_geometry(CellTarget.for_node(before))
	await f.drag(view, [Vector2i(2, 2), Vector2i(5, 2)])
	check(f.context.selected_node() == before and events.edit == 1, "Repainting existing cells is a history no-op")
	f.context.edit("Rename", SceneOps.rename.bind(id, "Brush group"))
	check(is_same(geometry, view.scene.cell_geometry(f.context.cell_target())), "Renaming reuses geometry when cells are unchanged")
	var saved_view := view.capture_view()
	view.zoom_step(1.2)
	view.cam += Vector2(13, -7)
	view.scene.queue_redraw()
	await frames()
	check(is_same(geometry, view.scene.cell_geometry(f.context.cell_target())), "Zooming and moving the camera reuse the same cell topology")
	view.restore_view(saved_view)
	f.context.edit("Display only", func(tx: SceneTransaction) -> void:
		tx.set_value(id, "color", Color(0.3, 0.4, 0.5))
		tx.set_value(id, "opacity", 0.6))
	check(is_same(geometry, view.scene.cell_geometry(f.context.cell_target())), "Color and opacity edits keep cached geometry")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_rect)
	await f.drag(view, [Vector2i(8, 4), Vector2i(6, 6)])
	check(f.context.selected_node().props.cells.size() == 13 and view.scene.cell_geometry(f.context.cell_target()).contours.size() == 2, "Reverse rectangles commit their union as separate islands")
	check(not is_same(geometry, view.scene.cell_geometry(f.context.cell_target())), "Changing the addressed cells rebuilds cached geometry")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_erase)
	var start := f.cell_point(view, Vector2i(2, 2))
	await f.move(start)
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press, true)
	await f.move(f.cell_point(view, Vector2i(4, 2)), root, Vector2.ZERO, true)
	check(f.context.selected_node().props.cells.size() == 13 and view.tool.selection_count() == 10, "Brush erase previews removals without changing the committed cells")
	press.pressed = false
	press.position = f.cell_point(view, Vector2i(4, 2))
	root.push_input(press, true)
	check(f.context.selected_node().props.cells.size() == 10, "Releasing brush erase commits one removal batch")
	f.context.undo()
	check(f.context.selected_node().props.cells.size() == 13, "One undo restores the entire erase gesture")
	f.context.redo()
	await f.click(f.workspace.toolbar.tool_buttons.terrain_erase_rect)
	await f.drag(view, [Vector2i(6, 4), Vector2i(8, 6)])
	check(f.context.selected_node().props.cells.size() == 1, "Rectangle erase removes one island and preserves the other")
	await f.click(f.workspace.viewport_workspace.terrain_panel.cards.floor_preset)
	check(f.context.selected_node().props.kind == "floor_preset" and f.context.selected_node().props.cells.size() == 1, "Loading a kind retains the coordinate selection")
	await f.click(f.workspace.viewport_workspace.terrain_panel.cards.floor_preset)
	check(f.context.selected_node().props.kind.is_empty() and not f.workspace.toolbar.tool_buttons.terrain_rect.disabled, "Unloading retains coordinates and keeps paint tools available")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_rect)
	await f.drag(view, [Vector2i(12, 10), Vector2i(14, 12)], true)
	check(f.context.selected_node().props.cells.size() == 10 and not view.tool.active, "Release outside the canvas commits the last valid preview")
	var first := f.context.active
	var first_cells: Dictionary = f.context.selected_node().props.cells
	var other := f.add_node(&"terrain", "wall_preset")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_brush)
	await f.drag(view, [Vector2i(12, 10)])
	check(f.context.selected_node().props.cells.size() == 1 and first.document.node(id).props.cells == first_cells, "Different groups preserve independent overlapping coordinates")
	f.context.edit("Hidden", SceneOps.set_visible.bind("staticEntity", false))
	before = f.context.selected_node()
	await f.drag(view, [Vector2i(10, 10)])
	check(f.context.selected_node() == before and f.workspace.toolbar.tool_buttons.terrain_brush.disabled, "Inherited hiding blocks paint gestures")
	f.add_map("Second")
	f.add_node(&"terrain", "ground_preset")
	f.context.activate(first)
	check(f.context.selected_id() == other and view.selection_count_label.text == "1 cells selected", "Map switching restores the selected group's count and data")
	f.context.select("grid")
	check(not f.workspace.toolbar.tool_buttons.terrain_rect.visible and view.tool.id == &"select" and not view.selection_count_label.visible, "Leaving terrain hides tools and resets incompatible interactions")
	await _empty_preview(f)
	await _edit_cancellation(f)
	await _switch_cancellation(f)
	if f.native: await _rendering(f)
	await f.finish("Terrain editing")
