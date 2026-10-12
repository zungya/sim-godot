## Restricted context menus, typed children, grid resizing and map deletion.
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

func _right_click(panel: SceneTreePanel, id: String, button := MOUSE_BUTTON_RIGHT) -> void:
	panel.dismiss_context_menu()
	var item := _item(panel, id)
	panel.tree.scroll_to_item(item)
	await _frames(2)
	var area := panel.tree.get_item_area_rect(item, 0)
	var local := Vector2(120, area.get_center().y)
	_check(panel.tree.get_item_at_position(local) == item, "Pointer identifies the context row: " + id)
	var point := panel.tree.global_position + local
	if native:
		Input.warp_mouse(root.get_final_transform() * point)
		await _frames(3)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	# Native Tree signals obtain their position from the OS cursor.
	if not native:
		panel.tree.item_mouse_selected.emit(local, button)
	await _frames()
	if native and panel.context_menu.visible:
		_check(panel.context_menu.get_screen_transform().origin.distance_to(panel.tree.get_screen_transform() * local) < 12, "Context menu appears at the cursor: " + id)

func _actions(panel: SceneTreePanel) -> PackedStringArray:
	var result := PackedStringArray()
	for index in panel.context_menu.item_count:
		result.append(str(panel.context_menu.get_item_metadata(index)))
	return result

func _activate(panel: SceneTreePanel, action: String) -> void:
	var index := _actions(panel).find(action)
	_check(index >= 0, "Action exists in the active menu: " + action)
	if index < 0:
		quit(1)
		await process_frame
		return
	if index >= 0:
		panel.context_menu.id_pressed.emit(panel.context_menu.get_item_id(index))
	await _frames()

func _set_size(dialog: GridSizeDialog, columns: String, rows: String) -> void:
	dialog.columns_edit.text = columns
	dialog.rows_edit.text = rows
	dialog.columns_edit.text_changed.emit(columns)
	dialog.rows_edit.text_changed.emit(rows)

func _capture(name: String) -> void:
	if not native:
		return
	DirAccess.make_dir_recursive_absolute("res://.godot/previews")
	await _frames()
	root.get_texture().get_image().save_png("res://.godot/previews/context-" + name + ".png")

func _init() -> void:
	native = "--native" in OS.get_cmdline_user_args()
	var preview: WorkspacePreview = WorkspaceFixture.create_preview()
	var original := FileAccess.get_file_as_bytes(preview.image_path)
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
	for entry in [["", ["delete_map"]], ["grid", ["resize_grid"]],
		["staticEntity", ["terrain", "entrance", "object"]],
		["dynamicEntity", ["character", "camera", "laser"]], ["semantic", ["area", "jump"]],
		["trigger", ["timer", "detection", "eventTrigger"]], ["signal", ["noticeCli"]]]:
		await _right_click(panel, entry[0])
		_check(panel.context_menu.visible and _actions(panel) == PackedStringArray(entry[1]), "Right click opens exactly the allowed actions in order: " + entry[0])
		_check(view.scene.selected == entry[0], "Right click selects its target row: " + entry[0])
		if entry[0] == "staticEntity":
			await _capture("static-menu")
	await _right_click(panel, "staticEntity", MOUSE_BUTTON_LEFT)
	_check(not panel.context_menu.visible, "Left click never opens a context menu")
	for id in ["image", "entity"]:
		await _right_click(panel, id)
		_check(not panel.context_menu.visible, "Unsupported group has no context menu: " + id)
	# Every declared type creates a child in the right category with the right eye policy.
	for layer in MapLayers.ITEM_LAYERS:
		for type_name in MapLayers.NODE_TYPES[layer]:
			await _right_click(panel, layer)
			await _activate(panel, type_name)
			var data: Dictionary = m.scene_items.back()
			var row := _item(panel, MapLayers.item_key(data))
			_check(data.type == type_name and data.layer == layer and row.get_parent() == _item(panel, layer), "Menu creates a typed child in its own group: " + type_name)
			_check((row.get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) >= 0) == (layer in MapLayers.VISUAL_LAYERS), "Created child's eye follows its category: " + type_name)
			_check(view.scene.selected == MapLayers.item_key(data) and row.visible and not row.get_parent().collapsed, "New child is selected and revealed: " + type_name)
	await _right_click(panel, "item:terrain")
	_check(not panel.context_menu.visible, "Concrete child nodes have no context menu")
	await _right_click(panel, "staticEntity")
	await _activate(panel, "terrain")
	_check(m.scene_items.back().id == "terrain_2" and m.scene_items.back().name == "terrain (2)", "Repeated types receive independent IDs and names")
	_check(MapLayers.add_item(m, "entity", "terrain").is_empty() and MapLayers.add_item(m, "signal", "terrain").is_empty(), "Invalid category/type combinations create nothing")
	panel.filter_edit.text = "entrance"
	panel.filter_edit.text_changed.emit("entrance")
	await _right_click(panel, "staticEntity")
	await _activate(panel, "object")
	_check(panel.filter_edit.text.is_empty() and panel.tree.get_selected().visible, "A filtered creation reveals the new child")
	ed.set_layer_visibility("staticEntity", false)
	await _right_click(panel, "staticEntity")
	await _activate(panel, "terrain")
	_check(not MapLayers.is_visible(m, MapLayers.item_key(m.scene_items.back())) and MapLayers.is_local_visible(m, MapLayers.item_key(m.scene_items.back())), "Creating in a hidden group preserves inherited visibility")
	ed.set_layer_visibility("image", false)
	ed.set_grid(false)
	var retained := [m.cell, m.cell_m, m.meters_per_pixel, m.image_offset, m.measure_start, m.measure_end, m.real_length_m, m.scene_items.duplicate(true), m.visibility.duplicate(true)]
	await _right_click(panel, "grid")
	await _activate(panel, "resize_grid")
	var dialog := ed.grid_size_dialog
	_check(dialog.visible and dialog.columns_edit.text == "45" and dialog.rows_edit.text == "45", "Grid dialog starts with the map's current dimensions")
	for dimensions in [["", "12"], ["0", "12"], ["-1", "12"], ["2.5", "12"], ["abc", "12"], ["10001", "1"], ["101", "100"]]:
		_set_size(dialog, dimensions[0], dimensions[1])
		_check(dialog.get_ok_button().disabled, "Invalid dimensions cannot apply: " + str(dimensions))
		var old_size := Vector2i(m.w, m.h)
		dialog.confirmed.emit()
		_check(Vector2i(m.w, m.h) == old_size and dialog.visible, "Invalid confirmation keeps the map intact")
	_set_size(dialog, "100", "100")
	_check(not dialog.get_ok_button().disabled, "Exactly 10,000 cells is allowed")
	_set_size(dialog, "60", "24")
	await _capture("grid-size")
	dialog.get_cancel_button().pressed.emit()
	await _frames()
	_check(not dialog.visible and m.w == 45 and m.h == 45, "Cancelling grid size leaves dimensions unchanged")
	await _right_click(panel, "grid")
	await _activate(panel, "resize_grid")
	_check(dialog.columns_edit.text == "45" and dialog.rows_edit.text == "45", "Reopening discards cancelled input")
	_set_size(dialog, "60", "24")
	dialog.confirmed.emit()
	await _frames()
	_check(not dialog.visible and m.w == 60 and m.h == 24 and view.grid_canvas_rect().size.is_equal_approx(Vector2(60, 24) * float(m.cell) * view.zoom), "Grid dimensions resize the shared canvas")
	_check(retained == [m.cell, m.cell_m, m.meters_per_pixel, m.image_offset, m.measure_start, m.measure_end, m.real_length_m, m.scene_items, m.visibility], "Grid resizing preserves calibration, objects and local visibility")
	_check(ed.inspector.get_node("%MapSize").text == "60 × 24" and ed.inspector.get_node("%CellCount").text == "1440" and ed.toolbar.map_size_lbl.text == "60 × 24" and ed.status_bar.map_lbl.text == "60 × 24", "Inspector, toolbar and status dimensions stay synchronized")
	_check(ed.viewport_workspace.map_tabs.get_tab_tooltip(0).contains("60 × 24") and _item(panel, "grid").get_text(0) == "Grid (60 × 24)", "Tree and tab tooltip reflect the new dimensions")
	_check(ed._dirty and MapValidation.check(m).is_empty(), "Grid edit marks only this map modified and passes validation")
	# A second map retains its own view; stale menus/dialogs cannot act across tabs.
	var second := m.duplicate(true)
	second.name = "Second map"
	second.scene_items = []
	second.visibility = {}
	ed.add_map(second)
	view.zoom_step(1.3)
	view.cam += Vector2(24, -16)
	var second_state := view.capture_view_state()
	ed.select_map(0)
	await _frames()
	_check(view.map.w == 60 and view.map.h == 24 and not view.show_grid and not MapLayers.is_visible(view.map, "image"), "Map switching restores resized dimensions and visibility")
	await _right_click(panel, "grid")
	await _activate(panel, "resize_grid")
	ed.select_map(1)
	_check(not dialog.visible, "Changing maps dismisses a pending grid dialog")
	ed._resize_grid(8, 8)
	_check(second.w == 60 and second.h == 24, "A stale grid callback cannot resize another map")
	ed.select_map(0)
	await _right_click(panel, "staticEntity")
	ed.select_map(1)
	_check(not panel.context_menu.visible and panel.context_menu.item_count == 0, "Switching maps dismisses and clears the old context menu")
	ed.select_map(0)
	await _right_click(panel, "")
	await _activate(panel, "delete_map")
	_check(ed.delete_map_dialog.visible and ed.maps.size() == 2 and ed.delete_map_dialog.dialog_text.contains("example"), "Delete action targets this map and allows cancellation")
	ed.delete_map_dialog.get_cancel_button().pressed.emit()
	await _frames()
	_check(ed.maps.size() == 2 and not ed.delete_map_dialog.visible, "Cancelling deletion retains the map")
	await _right_click(panel, "")
	await _activate(panel, "delete_map")
	ed.select_map(1)
	ed._delete_map()
	_check(ed.maps.size() == 2 and not ed.delete_map_dialog.visible, "A stale delete callback cannot remove another map")
	ed.select_map(0)
	await _right_click(panel, "")
	await _activate(panel, "delete_map")
	ed.delete_map_dialog.confirmed.emit()
	await _frames()
	_check(ed.maps.size() == 1 and is_same(view.map, second) and ed.current_map_index == 0 and ed.viewport_workspace.map_tabs.tab_count == 2, "Deleting a map selects its neighbor and retains the + tab")
	_check(view.cam.is_equal_approx(second_state.cam) and is_equal_approx(view.zoom, second_state.zoom), "Deletion preserves the remaining map's camera snapshot")
	await _right_click(panel, "")
	await _activate(panel, "delete_map")
	ed.delete_map_dialog.confirmed.emit()
	await _frames()
	_check(ed.maps.is_empty() and ed.current_map_index == -1 and view.map.is_empty() and panel.tree.get_root() == null, "Deleting the last map restores the empty workspace")
	_check(ed.viewport_workspace.map_tabs.tab_count == 1 and ed.viewport_workspace.map_tabs.current_tab == -1 and not ed.viewport_workspace.map_tabs.is_tab_disabled(0) and not view.create_map_button.disabled, "An open project can create a new map after deleting its last map")
	_check(ed.toolbar.grid_btn.disabled and ed.status_bar.map_lbl.text == "No map", "Empty-workspace controls and status are reset")
	_check(FileAccess.get_file_as_bytes(preview.image_path) == original, "Map deletion and node edits leave the source image unchanged")
	preview.application.show_project_manager()
	_check(not panel.context_menu.visible and not dialog.visible and not ed.delete_map_dialog.visible, "Closing the project leaves no context popups")
	print("Scene context verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
