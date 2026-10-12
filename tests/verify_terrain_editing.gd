## Terrain cell editing through Window input, boundary topology and group isolation.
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

func _point(cell: Vector2i) -> Vector2:
	return view.global_position + MapView.ORIGIN + view.cam + (Vector2(cell) + Vector2.ONE * 0.5) * float(view.map.cell) * view.zoom

func _modifier(event: InputEventWithModifiers, on: bool) -> void:
	if OS.get_name() == "macOS": event.meta_pressed = on
	else: event.ctrl_pressed = on

func _mouse(point: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT, navigation := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = pressed
	_modifier(event, navigation)
	root.push_input(event, true)
	await _frames(2)

func _motion(point: Vector2, previous: Vector2, navigation := false) -> void:
	if native:
		Input.warp_mouse(root.get_final_transform() * point)
		await _frames(2)
	var event := InputEventMouseMotion.new()
	event.position = point
	event.relative = point - previous
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	_modifier(event, navigation)
	root.push_input(event, true)
	await _frames(2)

func _drag(a: Vector2i, b: Vector2i) -> void:
	var start := _point(a)
	var end := _point(b)
	await _motion(start, start)
	await _mouse(start, true)
	await _motion(end, start)
	await _mouse(end, false)

func _click(control: Control) -> void:
	var p := control.get_global_rect().get_center()
	await _motion(p, p)
	await _mouse(p, true)
	await _mouse(p, false)

func _pixel(cell: Vector2i) -> Color:
	return root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * _point(cell)))

func _same_rgb(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.025 and absf(a.g - b.g) < 0.025 and absf(a.b - b.b) < 0.025

func _topology() -> void:
	var all_ok := true
	# Exhaust every 3x3 configuration, including corner contacts, holes and islands.
	for mask in 512:
		var cells := {}
		for bit in 9:
			if mask & (1 << bit): cells[Vector2i(bit % 3, bit / 3)] = true
		var geometry := TerrainGeometry.build(cells)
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
	_check(all_ok, "All 512 cell layouts preserve fill area, holes, closed contours and exposed-edge perimeter")
	var diagonal := TerrainGeometry.build({Vector2i(0, 0): true, Vector2i(1, 1): true})
	_check(diagonal.contours.size() == 2, "Diagonal contact produces two polygons without crossing outlines")
	var full := {}
	for y in 100:
		for x in 100: full[Vector2i(x, y)] = true
	var started := Time.get_ticks_msec()
	var maximum := TerrainGeometry.build(full)
	_check(maximum.contours.size() == 1 and maximum.contours[0].size() == 5 and maximum.runs.size() == 100, "10,000 connected cells reduce to one rectangular boundary and 100 fill runs")
	print("10,000-cell geometry: ", Time.get_ticks_msec() - started, " ms")

func _init() -> void:
	native = "--native" in OS.get_cmdline_user_args()
	_topology()
	var preview: WorkspacePreview = WorkspaceFixture.create_preview()
	root.add_child(preview)
	await _frames(20)
	if native: root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	await _frames()
	var ed := preview.application.workspace
	view = ed.map_view
	var toolbar := ed.toolbar
	var panel := ed.viewport_workspace.terrain_panel
	var m := view.map
	var counter := view.terrain_cell_count
	_check(not toolbar.tool_buttons.terrain_brush.visible, "Terrain tools are absent before selecting a terrain group")
	_check(not counter.visible, "The selected-cell count is absent outside a terrain context")
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var terrain: Dictionary = m.scene_items.back()
	var key := MapLayers.item_key(terrain)
	_check(counter.visible and counter.text == "已选 0 格", "An empty terrain starts with a visible zero-cell count")
	_check(toolbar.tool_buttons.terrain_brush.visible and not toolbar.tool_buttons.terrain_brush.disabled and not toolbar.tool_buttons.terrain_rect.disabled and not toolbar.tool_buttons.terrain_erase.disabled, "Selecting terrain enables every selection tool without requiring a kind")
	await _drag(Vector2i(3, 3), Vector2i(6, 3))
	_check(terrain.terrain_cells.size() == 4 and terrain.terrain_preset.is_empty() and view.scene.selected == key, "An unloaded terrain accepts brush selection while keeping its kind empty")
	_check(counter.text == "已选 4 格", "Unloaded brush selection updates the footer count")
	await _click(toolbar.tool_buttons.terrain_rect)
	await _drag(Vector2i(12, 4), Vector2i(13, 5))
	_check(terrain.terrain_cells.size() == 8 and terrain.terrain_preset.is_empty(), "An unloaded terrain also accepts rectangle selection")
	await _click(toolbar.tool_buttons.terrain_erase_rect)
	await _drag(Vector2i(12, 4), Vector2i(13, 5))
	_check(terrain.terrain_cells.size() == 4 and not terrain.terrain_cells.has(Vector2i(12, 4)), "Rectangle erase works on an unloaded coordinate selection")
	await _click(toolbar.tool_buttons.terrain_brush)
	await _click(panel.cards.ground_preset)
	_check(terrain.terrain_preset == "ground_preset" and terrain.terrain_cells.size() == 4, "Choosing a kind loads the existing coordinate selection without changing it")
	await _drag(Vector2i(3, 3), Vector2i(8, 3))
	_check(terrain.terrain_cells.size() == 6 and terrain.terrain_cells.has(Vector2i(5, 3)), "Fast brush motion interpolates every intervening cell")
	var revision: int = terrain.terrain_revision
	await _drag(Vector2i(3, 3), Vector2i(8, 3))
	_check(terrain.terrain_cells.size() == 6 and terrain.terrain_revision == revision, "Repainting existing cells is idempotent")
	_check(counter.text == "已选 6 格", "Repainting cells does not inflate the unique selection count")
	await _click(toolbar.tool_buttons.terrain_rect)
	_check(view.interaction == "terrain_rect", "The native toolbar switches to rectangle editing")
	var start := _point(Vector2i(8, 5))
	var end := _point(Vector2i(5, 7))
	await _motion(start, start)
	await _mouse(start, true)
	await _motion(end, start)
	_check(terrain.terrain_cells.size() == 6 and view.scene._preview_active, "Rectangle drags preview a union without mutating cell data")
	_check(counter.text == "已选 18 格", "A pending rectangle shows the complete preview selection count")
	await _mouse(end, false)
	_check(terrain.terrain_cells.size() == 18 and not view.scene._preview_active and terrain.terrain_cells.has(Vector2i(5, 7)), "Release adds the inclusive rectangle, including reverse-direction drags")
	_check(view.scene.terrain_geometry(terrain).contours.size() == 2, "Separated painted areas remain separate polygons")
	await _click(toolbar.tool_buttons.terrain_erase)
	await _drag(Vector2i(6, 5), Vector2i(6, 7))
	_check(terrain.terrain_cells.size() == 15 and not terrain.terrain_cells.has(Vector2i(6, 6)), "Brush erase removes only intersected cells and can split a region")
	_check(counter.text == "已选 15 格", "Brush erase decreases the selected-cell count")
	await _click(toolbar.tool_buttons.terrain_erase_rect)
	await _drag(Vector2i(3, 3), Vector2i(8, 3))
	_check(terrain.terrain_cells.size() == 9, "Rectangle erase removes the first island while preserving the others")
	await _click(panel.cards.floor_preset)
	_check(terrain.terrain_preset == "floor_preset" and terrain.terrain_cells.size() == 9 and TerrainRegion.identity(terrain) == PackedStringArray([terrain.id, "floor_preset"]), "Switching kinds reclassifies the whole group without changing coordinates")
	await _click(panel.cards.floor_preset)
	_check(panel.selected_preset().is_empty() and terrain.terrain_preset.is_empty() and terrain.terrain_cells.size() == 9 and not toolbar.tool_buttons.terrain_brush.disabled and not toolbar.tool_buttons.terrain_rect.disabled, "Unloading terrain preserves coordinates and keeps selection tools enabled")
	_check(counter.text == "已选 9 格", "Changing or unloading the kind leaves the coordinate count unchanged")
	await _click(toolbar.tool_buttons.terrain_brush)
	await _drag(Vector2i(2, 12), Vector2i(4, 12))
	_check(terrain.terrain_cells.size() == 12 and terrain.terrain_preset.is_empty(), "Brush selection can continue after unloading a kind")
	await _click(toolbar.tool_buttons.terrain_erase)
	await _drag(Vector2i(2, 12), Vector2i(4, 12))
	_check(terrain.terrain_cells.size() == 9 and terrain.terrain_preset.is_empty(), "Brush erase can continue after unloading a kind")
	ed.select_entity("grid")
	ed.select_entity(key)
	_check(panel.selected_preset().is_empty(), "Reselecting a group preserves an explicit canceled library selection")
	await _click(panel.cards.floor_preset)
	await _click(toolbar.tool_buttons.terrain_rect)
	start = _point(Vector2i(12, 10))
	end = _point(Vector2i(15, 13))
	await _motion(start, start)
	await _mouse(start, true)
	await _motion(end, start)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	await _mouse(end, false)
	_check(terrain.terrain_cells.size() == 9 and not view.scene._preview_active, "Escape cancels pending rectangle edits")
	_check(counter.text == "已选 9 格", "Canceling a rectangle restores the committed selection count")
	await _mouse(start, true)
	await _motion(end, start)
	await _mouse(Vector2(10, 10), false)
	_check(terrain.terrain_cells.size() == 25 and not view.terrain_tool.active, "Release outside the canvas commits the last preview and ends the drag")
	var before: Dictionary = terrain.terrain_cells.duplicate()
	var camera := view.cam
	start = _point(Vector2i(15, 15))
	end = start + Vector2(28, 19)
	await _motion(start, start)
	await _mouse(start, true, MOUSE_BUTTON_LEFT, true)
	await _motion(end, start, true)
	await _mouse(end, false, MOUSE_BUTTON_LEFT, true)
	_check(view.cam != camera and terrain.terrain_cells == before, "Command/Ctrl drag pans the camera without painting terrain")
	var zoom := view.zoom
	await _mouse(end, true, MOUSE_BUTTON_WHEEL_UP, true)
	await _mouse(end, false, MOUSE_BUTTON_WHEEL_UP, true)
	_check(view.zoom > zoom and terrain.terrain_cells == before, "Command/Ctrl wheel zooms without changing terrain")
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var second: Dictionary = m.scene_items.back()
	_check(counter.text == "已选 0 格", "Selecting a second terrain shows that group's independent count")
	await _click(panel.cards.floor_preset)
	ed.inspector.terrain.layer_edit.buttons[1].button_pressed = true
	ed.inspector.terrain.layer_edit.buttons[0].button_pressed = false
	await _click(toolbar.tool_buttons.terrain_brush)
	await _drag(Vector2i(5, 5), Vector2i(5, 5))
	_check(second.terrain_cells.size() == 1 and terrain.terrain_cells == before and TerrainRegion.identity(second) != TerrainRegion.identity(terrain), "Same-kind terrain nodes on different Layers retain independent overlapping cell sets and composite identities")
	_check(counter.text == "已选 1 格", "Overlapping cells in another terrain are excluded from the current group's count")
	await _click(toolbar.tool_buttons.terrain_erase)
	await _drag(Vector2i(5, 5), Vector2i(5, 5))
	_check(second.terrain_cells.is_empty() and terrain.terrain_cells == before, "Erasing one group leaves an overlapping same-kind group intact")
	ed.select_entity(key)
	ed.set_layer_visibility("staticEntity", false)
	await _frames()
	await _drag(Vector2i(18, 18), Vector2i(18, 18))
	_check(toolbar.tool_buttons.terrain_brush.disabled and terrain.terrain_cells == before, "Inherited visibility hides terrain and blocks invisible canvas edits")
	ed.set_layer_visibility("staticEntity", true)
	await _click(toolbar.tool_buttons.terrain_rect)
	await _drag(Vector2i(19, 18), Vector2i(26, 25))
	await _click(toolbar.tool_buttons.terrain_erase_rect)
	await _drag(Vector2i(21, 20), Vector2i(24, 23))
	_check(not terrain.terrain_cells.has(Vector2i(22, 21)) and terrain.terrain_cells.has(Vector2i(19, 18)), "Rectangle erasing supports holes without deleting the surrounding polygon")
	var coordinates: Dictionary = terrain.terrain_cells.duplicate()
	if native:
		ed.set_layer_visibility("image", false)
		view.reset_view()
		await _frames(12)
	for id in TerrainPresets.KINDS:
		await _click(panel.cards[id])
		_check(terrain.terrain_preset == id and terrain.terrain_cells == coordinates, "Loading " + id + " changes the whole group's kind and preserves its selection")
		if native:
			var kind_color: Color = TerrainPresets.KINDS[id].color
			_check(_same_rgb(_pixel(Vector2i(19, 18)), kind_color.lerp(MapScene.TERRAIN_FILL, MapScene.TERRAIN_FILL.a)), "Native " + id + " uses the library color underneath the selection overlay")
	await _click(panel.cards[terrain.terrain_preset])
	_check(terrain.terrain_preset.is_empty() and terrain.terrain_cells == coordinates, "Unloading terrain keeps the selection and clears only its kind")
	if native:
		_check(_same_rgb(_pixel(Vector2i(19, 18)), Color.BLACK.lerp(MapScene.TERRAIN_FILL, MapScene.TERRAIN_FILL.a)), "Canceling a kind removes its color and leaves only the translucent selection")
	await _click(toolbar.tool_buttons.terrain_brush)
	await _drag(Vector2i(32, 30), Vector2i(34, 30))
	_check(terrain.terrain_cells.size() == coordinates.size() + 3 and terrain.terrain_preset.is_empty(), "More coordinates can be selected after unloading without reloading a kind")
	coordinates = terrain.terrain_cells.duplicate()
	if native:
		_check(_same_rgb(_pixel(Vector2i(33, 30)), Color.BLACK.lerp(MapScene.TERRAIN_FILL, MapScene.TERRAIN_FILL.a)), "New unloaded cells render only the translucent selection")
	ed.select_entity("grid")
	await _frames()
	if native:
		_check(_same_rgb(_pixel(Vector2i(19, 18)), Color.BLACK), "Unloaded terrain also stays undrawn when its group is not selected")
	ed.select_entity(key)
	await _frames()
	_check(panel.selected_preset().is_empty() and terrain.terrain_cells == coordinates, "Reselecting an unloaded terrain does not reload a previous kind")
	await _click(panel.cards.floor_preset)
	if native:
		ed.select_entity("grid")
		await _frames()
		_check(_same_rgb(_pixel(Vector2i(19, 18)), TerrainPresets.KINDS.floor_preset.color), "A loaded unselected group keeps its actual kind color without the selection tint")
		_check(_same_rgb(_pixel(Vector2i(33, 30)), TerrainPresets.KINDS.floor_preset.color), "Reloading a kind colors cells added while terrain was unloaded")
		ed.select_entity(key)
		await _frames()
	if native:
		await _frames(12)
		var image := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute("res://.godot/previews")
		image.save_png("res://.godot/previews/terrain-selection-1440.png")
		var inside := image.get_pixelv(Vector2i(root.get_final_transform() * _point(Vector2i(19, 18))))
		var hole := image.get_pixelv(Vector2i(root.get_final_transform() * _point(Vector2i(22, 21))))
		var expected: Color = TerrainPresets.KINDS.floor_preset.color.lerp(MapScene.TERRAIN_FILL, MapScene.TERRAIN_FILL.a)
		_check(absf(inside.r - expected.r) < 0.025 and absf(inside.g - expected.g) < 0.025 and absf(inside.b - expected.b) < 0.025 and hole.r < 0.12, "Native floor colors fill the cells under the translucent selection overlay while holes stay dark")
		var edge_point := _point(Vector2i(19, 18)) - Vector2(float(m.cell) * view.zoom * 0.5, 0)
		var edge := image.get_pixelv(Vector2i(root.get_final_transform() * edge_point))
		_check(edge.r > 0.6 and edge.r > edge.g + 0.12, "Native polygon boundaries remain visibly pink against the loaded terrain")
		root.size = Vector2i(960, 600)
		await _frames(12)
		image = root.get_texture().get_image()
		image.save_png("res://.godot/previews/terrain-selection-960.png")
		_check(toolbar.get_global_rect().size.x <= view.size.x + 1 and toolbar.tool_buttons.terrain_erase_rect.get_global_rect().end.x <= view.get_global_rect().end.x, "All contextual terrain tools fit the smaller workspace")
		var bar: Control = view.get_node("NavigationBar")
		_check(counter.get_global_rect().end.x > bar.get_global_rect().end.x - 10 and bar.get_global_rect().grow(1).encloses(counter.get_global_rect()) and not counter.get_global_rect().intersects(view.navigation_hint.get_global_rect()), "The count stays at the footer's right edge without overlapping camera instructions in a small window")
	var other := m.duplicate(true)
	other.name = "Other map"
	ed.add_map(other)
	ed.select_entity(key)
	await _click(panel.cards.floor_preset)
	await _click(toolbar.tool_buttons.terrain_erase_rect)
	await _drag(Vector2i(12, 10), Vector2i(15, 13))
	_check(terrain.terrain_preset == "floor_preset" and terrain.terrain_cells.has(Vector2i(12, 10)), "Same IDs in a different map cannot mutate the original kind or coordinate set")
	ed.select_map(0)
	_check(view.scene.selected == key and panel.selected_preset() == "floor_preset", "Returning to the original map restores its terrain selection and kind")
	_check(counter.visible and counter.text == "已选 %d 格" % terrain.terrain_cells.size(), "Map switching restores the selected terrain's own count")
	ed.select_entity("grid")
	_check(not toolbar.tool_buttons.terrain_rect.visible and view.interaction == "select", "Selecting another layer removes terrain tools and resets editing")
	_check(not counter.visible, "Selecting another layer hides the selected-cell count")
	preview.application.show_project_manager()
	_check(not view.terrain_tool.active and view.map.is_empty() and not toolbar.tool_buttons.terrain_brush.visible, "Closing the project clears pending terrain interactions")
	print("Terrain editing verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
