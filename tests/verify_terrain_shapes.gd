extends VerifySuite

func _init() -> void: call_deferred("_run")

func _occupancy(f: UIFixture) -> void:
	f.add_map("Shape conflicts")
	var occupied := f.add_node(&"terrain", "ground_preset")
	f.edit_cells(occupied, [Vector2i(8, 8)])
	var id := f.add_node(&"terrain", "ground_preset")
	f.workspace.project_controller.save()
	var node := f.context.selected_node()
	var state := f.context.active.history.state_id()
	var view := f.workspace.map_view
	await f.click(f.workspace.toolbar.tool_buttons.terrain_line)
	await f.drag(view, [Vector2i(6, 8), Vector2i(10, 8)])
	check(f.context.selected_node() == node and f.context.active.history.state_id() == state and not f.context.is_project_dirty(), "A line crossing an occupied cell is rejected atomically at the saved baseline")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_rect_outline)
	await f.drag(view, [Vector2i(7, 7), Vector2i(9, 9)])
	check(f.context.selected_node().props.cells.size() == 8 and not f.context.selected_node().props.cells.has(Vector2i(8, 8)), "An occupant inside an outline does not block its unoccupied edges")
	f.workspace.project_controller.save()
	node = f.context.selected_node()
	await f.drag(view, [Vector2i(6, 6), Vector2i(8, 8)])
	check(f.context.selected_node() == node and not f.context.is_project_dirty() and f.workspace.map_view.scene.terrain_selection_cell_count() == 8, "An occupied outline edge rejects the whole gesture and restores its count")

func _run() -> void:
	var size := Vector2i(32, 24)
	var outline := TerrainRules.rectangle_outline_cells(Vector2i(2, 3), Vector2i(6, 7), size)
	check(outline.size() == 16 and not outline.has(Vector2i(4, 5)) and outline == TerrainRules.rectangle_outline_cells(Vector2i(6, 7), Vector2i(2, 3), size), "Outlines have unique one-cell edges and preserve reversed drags")
	check(TerrainRules.rectangle_outline_cells(Vector2i(3, 3), Vector2i(3, 3), size).size() == 1 and TerrainRules.rectangle_outline_cells(Vector2i(2, 3), Vector2i(6, 3), size).size() == 5, "Degenerate outlines produce a point or a single row")
	var lines := true
	for end in [Vector2i(10, 5), Vector2i(10, 9), Vector2i(5, 10), Vector2i(1, 9), Vector2i(0, 5), Vector2i(1, 1), Vector2i(5, 0), Vector2i(10, 1)]:
		var cells := TerrainRules.line_cells(Vector2i(5, 5), end, size)
		lines = lines and cells.has(Vector2i(5, 5)) and cells.has(end) and cells.size() == maxi(absi(end.x - 5), absi(end.y - 5)) + 1
	check(lines and TerrainRules.rectangle_outline_cells(Vector2i(-2, -2), Vector2i(2, 2), size).size() == 8, "All line octants and clipped boundary outlines retain their exact cells")
	var f := UIFixture.new(self)
	await f.start()
	var id := f.add_node(&"terrain")
	var tools := CanvasTools.available_for(f.context.selected_node())
	check(tools == [&"select", &"terrain_brush", &"terrain_line", &"terrain_rect", &"terrain_rect_outline", &"terrain_erase", &"terrain_erase_rect"]
		and CanvasTools.available_for(f.context.active.document.node("grid")) == [&"select"]
		and CanvasTools.default_for(f.context.selected_node(), &"measure") == &"terrain_brush"
		and CanvasTools.default_for(f.context.selected_node(), &"terrain_line") == &"terrain_line"
		and CanvasTools.default_for(f.context.selected_node(), &"select") == &"select"
		and CanvasTools.default_for(null, &"terrain_line") == &"select", "Registry supplies available tools and the single compatible/default selection rule")
	await frames()
	var view := f.workspace.map_view
	await f.click(f.workspace.toolbar.tool_buttons.terrain_line)
	await f.drag(view, [Vector2i(3, 3), Vector2i(7, 3), Vector2i(7, 7)])
	check(f.context.selected_node().props.cells.size() == 5 and not f.context.selected_node().props.cells.has(Vector2i(7, 3)), "Line previews replace the prior endpoint trail and commit the final diagonal")
	await f.click(f.workspace.toolbar.tool_buttons.terrain_rect_outline)
	await f.drag(view, [Vector2i(15, 12), Vector2i(19, 16)])
	check(f.context.selected_node().props.cells.size() == 21 and not f.context.selected_node().props.cells.has(Vector2i(17, 14)), "Outline input adds only the perimeter")
	var original := f.context.selected_node()
	await f.drag(view, [Vector2i(19, 16), Vector2i(15, 12)])
	check(f.context.selected_node() == original, "Repainting reversed outlines is a no-op")
	for tool in ["terrain_line", "terrain_rect_outline"]:
		f.context.set_tool(tool)
		var point := f.cell_point(view, Vector2i(2, 10))
		await f.move(point)
		f.mouse_button(point, true)
		await f.move(f.cell_point(view, Vector2i(8, 15)), root, Vector2.ZERO, true)
		f.key(KEY_ESCAPE)
		f.mouse_button(point, false)
		check(f.context.selected_node() == original and not view.tool.active, "Esc cancels the complete " + tool + " preview")
	var cancelled := true
	for tool in ["terrain_line", "terrain_rect_outline"]:
		f.context.set_tool(tool)
		var point := f.cell_point(view, Vector2i(2, 10))
		await f.move(point)
		f.mouse_button(point, true)
		await f.move(f.cell_point(view, Vector2i(8, 15)), root, Vector2.ZERO, true)
		f.key(KEY_META if OS.get_name() == "macOS" else KEY_CTRL)
		f.mouse_button(point, false)
		cancelled = cancelled and f.context.selected_node() == original and not view.tool.active
	check(cancelled, "Beginning camera navigation cancels either shape preview without adding cells")
	f.context.edit("Kind", SceneOps.set_terrain_kind.bind(id, "wall_preset"))
	check(f.workspace.project_controller.save(), "Line and outline data save through the controller")
	var saved := ProjectStorage.load_project(f.folder).scenes[0].document
	check(saved.node(id).props.cells == f.context.selected_node().props.cells and saved.node(id).props.kind == "wall_preset", "Saved shapes reopen with their exact cells and kind")
	f.context.edit("Hide", SceneOps.set_visible.bind("staticEntity", false))
	check(f.workspace.toolbar.tool_buttons.terrain_line.disabled and f.workspace.toolbar.tool_buttons.terrain_rect_outline.disabled, "Inherited hiding disables both shape controls")
	f.context.select("grid")
	check(not f.workspace.toolbar.tool_buttons.terrain_line.visible and view.tool.id == &"select", "Leaving terrain removes shape tools and resets the interaction")
	f.context.select(id)
	f.context.edit("Widest dimensions", SceneOps.resize_grid.bind(10000, 1))
	var toolbar := f.workspace.toolbar
	var fits := toolbar.get_combined_minimum_size().x <= f.workspace.viewport_workspace.custom_minimum_size.x
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = dimensions
		await frames()
		for button: Control in toolbar.tool_buttons.values(): fits = fits and toolbar.get_global_rect().grow(1).encloses(button.get_global_rect())
		fits = fits and toolbar.get_global_rect().grow(1).encloses(toolbar.map_size_lbl.get_global_rect())
	check(fits, "All terrain tools and the widest valid dimensions fit the minimum center width and both windows")
	await _occupancy(f)
	await f.finish("Terrain shapes")
