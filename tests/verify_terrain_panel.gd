extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var viewport := f.workspace.viewport_workspace
	var dock := f.workspace.bottom_dock
	var panel := viewport.terrain_panel
	check(dock.get_page_count() == 3 and not panel.visible, "Ordinary selection has three independent bottom pages")
	dock.set_current_index(0)
	dock.set_collapsed(true)
	f.add_node(&"object")
	check(dock.collapsed and dock.get_page_count() == 3, "A non-terrain object does not open the library")
	var id := f.add_node(&"terrain")
	await frames()
	check(dock.get_page_count() == 4 and dock.get_page(dock.current_index) == panel and not dock.collapsed, "Selecting terrain adds and opens its independent page")
	viewport.show_script()
	check(panel.visible and viewport.is_script_active(), "Script and the terrain library remain visible together")
	viewport.show_2d()
	check(panel.cards.keys() == ["ground_preset", "floor_preset", "wall_preset", "entrance_preset"] and f.context.selected_node().props.kind.is_empty(), "Exactly four presets begin unselected")
	if f.native:
		var colors_match := true
		for kind in panel.cards:
			var swatch: ColorRect = panel.cards[kind].get_node("Margin/Content/SwatchCenter/Swatch")
			var pixel := root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * swatch.get_global_rect().get_center()))
			var expected: Color = TerrainPresets.KINDS[kind].color
			colors_match = colors_match and Vector3(pixel.r, pixel.g, pixel.b).distance_to(Vector3(expected.r, expected.g, expected.b)) < 0.01
		check(colors_match, "All four native library swatches render their registered preset colors")
	var camera := f.workspace.map_view.capture_view()
	await f.click(panel.cards.ground_preset)
	await f.click(panel.cards.wall_preset)
	check(f.context.selected_node().props.kind == "wall_preset" and panel.cards.wall_preset.button_pressed and not panel.cards.ground_preset.button_pressed, "Real card input switches the model's single kind")
	await f.click(panel.cards.wall_preset)
	check(f.context.selected_node().props.kind.is_empty() and not panel.cards.wall_preset.button_pressed, "Clicking the selected card unloads the kind")
	await f.click(panel.cards.floor_preset)
	check(panel.get_node("%SelectionLabel").text == "floor_preset" and f.workspace.map_view.cam == camera.cam and f.workspace.map_view.zoom == camera.zoom, "Kind binding updates its label without painting or moving the camera")
	var plus: Button = panel.get_node("%CustomPreset")
	check(plus.disabled and plus.visible and plus.get_index() == panel.cards.entrance_preset.get_index() + 1, "Custom-kind + remains the final reserved entry")
	var fits := true
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		await frames()
		for card: Control in panel.cards.values(): fits = fits and panel.get_global_rect().grow(1).encloses(card.get_global_rect())
		fits = fits and not panel.get_global_rect().intersects(f.workspace.map_view.get_global_rect())
	check(fits, "The library fits below the canvas at representative and boundary sizes")
	f.context.select("grid")
	check(dock.get_page_count() == 3 and dock.current_index == 0 and dock.collapsed, "Leaving terrain restores the previous bottom page and folding")
	f.context.select(id)
	check(panel.visible and panel.cards.floor_preset.button_pressed, "Reselection restores the node's actual kind")
	dock.set_current_index(1)
	f.context.select("image")
	check(dock.current_index == 1 and not dock.collapsed, "Leaving after a manually selected base page preserves that page")
	f.context.select(id)
	f.context.edit("Hidden group", SceneOps.set_visible.bind("staticEntity", false))
	check(not panel.cards.floor_preset.disabled and panel.cards.floor_preset.button_pressed, "Inherited hiding keeps the kind library available")
	var first := f.context.active
	var second_id := f.add_node(&"terrain")
	check(f.context.selected_node().props.kind.is_empty(), "Each terrain has an independent kind")
	f.context.select(id)
	check(panel.cards.floor_preset.button_pressed, "Switching groups restores the first kind")
	f.add_map("Other")
	check(dock.get_page_count() == 3, "New maps do not inherit another map's terrain context")
	f.add_node(&"terrain", "wall_preset")
	f.context.activate(first)
	check(f.context.selected_id() == id and panel.cards.floor_preset.button_pressed, "Map switching restores its own selection and kind")
	f.application.show_project_manager()
	check(dock.get_page_count() == 3 and not panel.visible and f.context.active == null, "Closing clears the library context")
	await f.finish("Terrain panel")
