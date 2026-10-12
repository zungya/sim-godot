## Scene-tree eye input, inherited visibility, map switching and native pixel checks.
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

func _item(panel: SceneTreePanel, id: String) -> TreeItem:
	return panel._find_by_meta(panel.tree.get_root(), id)

func _click_eye(panel: SceneTreePanel, id: String) -> void:
	var item := _item(panel, id)
	panel.tree.scroll_to_item(item)
	await _frames(2)
	var area := panel.tree.get_item_area_rect(item, 0, 0)
	_check(area.has_area() and panel.tree.get_button_id_at_position(area.get_center()) == 0, "Eye button has a matching input rectangle: " + id)
	# Tree's native button release uses a rendered hit region and the OS cursor.
	# Headless checks its action route; desktop checks actual pointer input.
	if not native:
		panel.tree.button_clicked.emit(item, 0, 0, MOUSE_BUTTON_LEFT)
		await _frames()
		return
	var point := root.get_final_transform() * (panel.tree.global_position + area.get_center())
	Input.warp_mouse(point)
	await _frames(3)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	Input.parse_input_event(motion)
	await _frames(2)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(2)
	event.pressed = false
	Input.parse_input_event(event)
	await _frames()

func _pixel(view: MapView, point: Vector2) -> Vector2i:
	return Vector2i(root.get_final_transform() * (view.global_position + MapView.ORIGIN + view.cam + point * view.zoom))

func _has_measurement_color(image: Image, point: Vector2i) -> bool:
	for y in range(point.y - 3, point.y + 4):
		for x in range(point.x - 3, point.x + 4):
			var color := image.get_pixel(x, y)
			if color.b > 0.8 and color.b - color.r > 0.15 and color.b - color.g > 0.05:
				return true
	return false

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
	var panel := ed.tree_panel
	var view := ed.map_view
	var m := view.map
	var root_item := panel.tree.get_root()
	var child_ids: Array[String] = []
	for child in root_item.get_children():
		child_ids.append(str(child.get_metadata(0)))
	_check(child_ids == ["image", "grid", "entity", "semantic", "trigger", "signal"], "Map has basemap, Grid, Entity, Semantic, Trigger and Signal in order")
	var entity_children := _item(panel, "entity").get_children()
	_check(entity_children.size() == 2 and entity_children[0].get_text(0) == "staticEntity" and entity_children[1].get_text(0) == "dynamicEntity", "Static entities precede dynamic entities")
	for id in ["", "image", "grid", "entity", "staticEntity", "dynamicEntity", "semantic"]:
		_check(_item(panel, id).get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) >= 0, "Visual row has a right-hand eye: " + id)
	for id in ["trigger", "signal"]:
		_check(_item(panel, id).get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) < 0 and not MapLayers.set_visible(m, id, false), "Logical group has no visibility action: " + id)
	ed.select_entity("semantic")
	await _click_eye(panel, "grid")
	_check(not view.show_grid and not ed.toolbar.grid_btn.button_pressed, "Eye action hides grid lines and synchronizes the toolbar")
	_check(view.scene.selected == "semantic" and panel.tree.get_selected() == _item(panel, "semantic"), "Clicking an eye preserves row selection")
	_check(ed._dirty and ed.viewport_workspace.map_tabs.get_tab_title(0).ends_with("(*)"), "Visibility edits mark only the current map as modified")
	var measurement := [view.measure_start, view.measure_end, m.real_length_m]
	if native:
		var image := root.get_texture().get_image()
		_check(image.get_pixelv(_pixel(view, Vector2(500, 100))).r > 0.9, "Visible basemap paints a white interior")
		_check(_has_measurement_color(image, _pixel(view, Vector2(110, 420))), "Measurement line paints above the basemap")
	await _click_eye(panel, "image")
	_check(not MapLayers.is_visible(m, "image") and view.has_measurement(), "Hiding the basemap keeps measurement data intact")
	_check([view.measure_start, view.measure_end, m.real_length_m] == measurement, "Visibility does not change calibrated lengths")
	if native:
		var image := root.get_texture().get_image()
		_check(image.get_pixelv(_pixel(view, Vector2(500, 100))).is_equal_approx(EditorStyle.GRID_BG), "Hidden basemap reveals the black grid background")
		_check(not _has_measurement_color(image, _pixel(view, Vector2(110, 420))), "Hidden basemap also hides the measurement line")
	await _click_eye(panel, "image")
	_check(MapLayers.is_visible(m, "image"), "The same eye restores the basemap")
	ed.toolbar.grid_btn.toggled.emit(true)
	_check(view.show_grid and _item(panel, "grid").get_button(0, 0) == EIcons.tex("eye", 16), "Toolbar changes synchronize the tree eye")
	m.scene_items = [
		{"id": "building", "name": "Building", "layer": "staticEntity"},
		{"id": "agent", "name": "Agent", "layer": "dynamicEntity"},
		{"id": "area", "name": "Area", "layer": "semantic"},
		{"id": "event", "name": "Event", "layer": "trigger"},
		{"id": "channel", "name": "Channel", "layer": "signal"}]
	ed.mark_map_changed()
	await _frames()
	for id in ["building", "agent", "area"]:
		_check(_item(panel, "item:" + id).get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) >= 0, "Placed visual item reuses the eye control: " + id)
	for id in ["event", "channel"]:
		_check(_item(panel, "item:" + id).get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) < 0, "Placed logical item has no eye: " + id)
	await _click_eye(panel, "item:building")
	await _click_eye(panel, "entity")
	_check(not MapLayers.is_visible(m, "item:agent") and not MapLayers.is_visible(m, "staticEntity") and MapLayers.is_visible(m, "item:area"), "Entity visibility masks both entity kinds and preserves Semantic")
	_check(_item(panel, "dynamicEntity").get_button_color(0, 0).a < 0.5, "Inherited hidden eye is dimmed")
	await _click_eye(panel, "entity")
	_check(not MapLayers.is_visible(m, "item:building") and MapLayers.is_visible(m, "item:agent"), "Restoring a parent preserves a child's own hidden state")
	await _click_eye(panel, "")
	_check(not MapLayers.is_visible(m, "image") and not MapLayers.is_visible(m, "grid") and not MapLayers.is_visible(m, "item:area"), "Map root masks all its visual descendants")
	_check(MapLayers.is_local_visible(m, "grid") and MapLayers.is_visible(m, "item:event"), "Root hiding preserves local flags and logical items")
	await _click_eye(panel, "")
	panel.filter_edit.text = "Building"
	panel.filter_edit.text_changed.emit("Building")
	await _frames()
	_check(_item(panel, "entity").visible and _item(panel, "staticEntity").visible and not _item(panel, "semantic").visible, "Filtering retains the matching item's ancestor path")
	await _click_eye(panel, "item:building")
	_check(MapLayers.is_visible(m, "item:building") and panel.filter_edit.text == "Building", "Filtered eye input works without rebuilding or clearing the filter")
	panel.filter_edit.text = ""
	panel.filter_edit.text_changed.emit("")
	await _click_eye(panel, "image")
	var second := m.duplicate(true)
	second.name = "Second map"
	second.visibility = {}
	second.scene_items = []
	ed.add_map(second)
	await _frames()
	_check(MapLayers.is_visible(view.map, "image") and view.show_grid, "New maps have independent visibility defaults")
	ed.select_map(0)
	await _frames()
	_check(not MapLayers.is_visible(view.map, "image") and _item(panel, "image").get_button(0, 0) == EIcons.tex("eye_off", 16), "Map switching restores the first map's hidden basemap and eye")
	_check(MapLayers.is_visible(view.map, "item:building") and _item(panel, "item:building").get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) >= 0, "Map switching restores placed item rows and visibility")
	_check(MapValidation.check(view.map).is_empty(), "Hidden layers still pass map data validation")
	print("Scene layers verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
