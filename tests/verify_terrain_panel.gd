## Terrain-only dock page, one kind per group and reversible library selection.
extends SceneTree

const WorkspaceFixture = preload("res://tests/helpers/workspace_fixture.gd")

var checks := 0
var failures: Array[String] = []
var native := false

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _frames(count := 8) -> void:
	for index in count:
		await process_frame

func _click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	if native:
		Input.warp_mouse(root.get_final_transform() * point)
		await _frames(2)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	await _frames()

func _init() -> void:
	native = "--native" in OS.get_cmdline_user_args()
	var preview: WorkspacePreview = WorkspaceFixture.create_preview()
	root.add_child(preview)
	await _frames(20)
	if native:
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	await _frames()
	var ed := preview.application.workspace
	var viewport := ed.viewport_workspace
	var dock := ed.bottom_dock
	var panel := viewport.terrain_panel
	var m := ed.map_view.map
	_check(dock.get_page_count() == 3 and not panel.visible, "Normal selection has three bottom pages independently of the center editor")
	dock.set_current_index(0)
	dock.set_collapsed(true)
	ed.request_tree_action("staticEntity", "entrance")
	await _frames()
	_check(dock.get_page_count() == 3 and dock.collapsed, "Non-terrain children do not open a terrain page")
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var terrain: Dictionary = m.scene_items.back()
	var key := MapLayers.item_key(terrain)
	_check(dock.get_page_count() == 4 and dock.get_page(dock.current_index) == panel and panel.visible and not dock.collapsed, "Selecting terrain adds and automatically opens its dock page")
	_check(dock._tabs.get_tab_title(dock.current_index) == "Terrain", "Contextual page uses the Terrain title")
	viewport.show_script()
	_check(viewport.is_script_active() and panel.visible and dock.get_page_count() == 4 and dock.get_page(dock.current_index) == panel, "Terrain remains an independent bottom page while Script occupies the center")
	viewport.show_2d()
	_check(not viewport.is_script_active() and panel.visible, "Returning to 2D preserves the terrain library context")
	_check(panel.cards.keys() == ["ground_preset", "floor_preset", "wall_preset"] and panel.selected_preset().is_empty(), "The kind library starts with exactly three unselected presets")
	var ground: TerrainPresetCard = panel.cards.ground_preset
	var floor_card: TerrainPresetCard = panel.cards.floor_preset
	var wall: TerrainPresetCard = panel.cards.wall_preset
	_check(ground.preset_color.r > 0.7 and absf(ground.preset_color.b - ground.preset_color.r) < 0.1 and floor_card.preset_color.r > 0.9 and wall.preset_color == Color(0.5, 0.5, 0.5, 1), "Ground is light gray, floor is light white and wall is gray")
	var original_cells: Dictionary = terrain.terrain_cells.duplicate()
	var camera := ed.map_view.capture_view_state()
	await _click(ground)
	_check(panel.selected_preset() == "ground_preset" and ground.button_pressed and not floor_card.button_pressed and not wall.button_pressed, "Clicking a preset selects it")
	await _click(wall)
	_check(panel.selected_preset() == "wall_preset" and wall.button_pressed and not ground.button_pressed, "Selecting another preset switches the single selection")
	await _click(wall)
	_check(panel.selected_preset().is_empty() and not wall.button_pressed and not floor_card.button_pressed and not ground.button_pressed, "Clicking the selected preset cancels selection")
	await _click(floor_card)
	_check(panel.selected_preset() == "floor_preset" and panel.get_node("%SelectionLabel").text == "floor_preset", "The selection label follows the active kind")
	var plus: Button = panel.get_node("%CustomPreset")
	_check(plus.get_index() == wall.get_index() + 1 and plus.visible and plus.disabled and plus.icon != null, "The custom-kind + is the final reserved entry after wall")
	await _click(plus)
	_check(panel.selected_preset() == "floor_preset" and terrain.terrain_preset == "floor_preset" and terrain.terrain_cells == original_cells and ed.map_view.cam == camera.cam and ed.map_view.zoom == camera.zoom, "Preset selection binds one kind without painting cells or moving the camera")
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = dimensions
		await _frames()
		var bounds: Rect2 = panel.get_node("Scroll").get_global_rect()
		for card in [ground, floor_card, wall, plus]:
			_check(bounds.grow(1).encloses(card.get_global_rect()), "Every kind and + fits the library at " + str(dimensions))
		_check(not panel.get_global_rect().intersects(ed.map_view.get_global_rect()), "The library remains below the canvas at " + str(dimensions))
		if native:
			DirAccess.make_dir_recursive_absolute("res://.godot/previews")
			var image := root.get_texture().get_image()
			image.save_png("res://.godot/previews/terrain-panel-%d.png" % dimensions.x)
			var swatch: ColorRect = wall.get_node("Margin/Content/SwatchCenter/Swatch")
			var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * swatch.get_global_rect().get_center()))
			_check(absf(pixel.g - wall.preset_color.g) < 0.02 and absf(pixel.r - wall.preset_color.r) < 0.02, "The native swatch renders its configured color")
	root.size = Vector2i(1440, 900)
	await _frames()
	ed.select_entity("grid")
	await _frames()
	_check(dock.get_page_count() == 3 and not panel.visible and dock.current_index == 0 and dock.collapsed, "Leaving terrain removes its tab and restores the earlier dock state")
	ed.select_entity(key)
	await _frames()
	_check(panel.visible and not dock.collapsed and panel.selected_preset() == "floor_preset", "Reselecting terrain reopens the page with its last selected kind")
	dock.set_current_index(1)
	_check(dock.get_page_count() == 4 and not panel.visible, "Other bottom pages remain available while terrain is selected")
	ed.select_entity("semantic")
	_check(dock.get_page_count() == 3 and dock.current_index == 1 and not dock.collapsed, "Leaving terrain preserves a manually selected base page")
	ed.select_entity(key)
	ed.set_layer_visibility(key, false)
	_check(dock.get_page_count() == 4 and panel.selected_preset() == "floor_preset", "Group visibility does not reset or disable the kind library")
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var second_terrain: Dictionary = m.scene_items.back()
	_check(panel.selected_preset().is_empty() and second_terrain.id != terrain.id, "A second terrain group has its own preset selection")
	await _click(wall)
	ed.select_entity(key)
	_check(panel.selected_preset() == "floor_preset", "Returning to the first terrain group restores its independent selection")
	var second_map := m.duplicate(true)
	second_map.name = "Another map"
	ed.add_map(second_map)
	await _frames()
	_check(dock.get_page_count() == 3 and not panel.visible, "A newly selected map does not inherit the old terrain context")
	ed.select_entity(key)
	await _frames()
	_check(panel.selected_preset() == "floor_preset", "A map with existing terrain data initializes its library from its own bound kind")
	await _click(ground)
	ed.select_map(0)
	await _frames()
	_check(panel.visible and panel.selected_preset() == "floor_preset" and ed.map_view.scene.selected == key, "Map switching restores the selected terrain group and its kind")
	preview.application.show_project_manager()
	_check(dock.get_page_count() == 3 and not panel.visible and panel.node_id.is_empty() and panel.selected_preset().is_empty(), "Closing the project clears the temporary terrain context")
	print("Terrain panel verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
