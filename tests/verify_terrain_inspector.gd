## Composite attribute ownership, inspector input and native rendering.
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

func _frames(count := 6) -> void:
	for index in count: await process_frame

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

func _model_checks() -> void:
	var m := {"scene_items": [], "w": 10, "h": 10}
	var first := MapLayers.add_item(m, "staticEntity", "terrain")
	var second := MapLayers.add_item(m, "staticEntity", "terrain")
	TerrainRegion.set_preset(first, "ground_preset", m)
	TerrainRegion.set_preset(second, "ground_preset", m)
	var defaults := TerrainPresets.attributes("ground_preset")
	_check(TerrainRegion.attributes(first) == defaults and TerrainRegion.attributes(second) == defaults, "Each new binding starts from the complete default template")
	TerrainRegion.set_attribute(first, "color", Color("734c92"), m)
	TerrainRegion.set_attribute(first, "opacity", 0.5, m)
	TerrainRegion.set_attribute(first, "collision_layer", 1 << 31, m)
	TerrainRegion.set_attribute(first, "collision_mask", 0, m)
	TerrainRegion.set_attribute(first, "priority", 3.4, m)
	MapLayers.set_visible(m, MapLayers.item_key(first), false)
	_check(TerrainRegion.attributes(second) == defaults and TerrainPresets.attributes("ground_preset") == defaults, "Changing one node never changes another node or the preset defaults")
	var edited := TerrainRegion.attributes(first).duplicate(true)
	TerrainRegion.set_preset(first, "wall_preset", m)
	_check(TerrainRegion.attributes(first) == TerrainPresets.attributes("wall_preset") and MapLayers.is_local_visible(m, MapLayers.item_key(first)), "A different kind has independent default attributes and visibility")
	TerrainRegion.set_attribute(first, "priority", 7.0, m)
	TerrainRegion.set_preset(first, "ground_preset", m)
	_check(TerrainRegion.attributes(first) == edited and not MapLayers.is_local_visible(m, MapLayers.item_key(first)), "Returning to a node/kind binding restores its attributes and visibility")
	TerrainRegion.set_preset(first, "", m)
	_check(TerrainRegion.attributes(first).is_empty() and not TerrainRegion.set_attribute(first, "color", Color.RED, m), "Unloaded groups have no editable kind binding")
	TerrainRegion.set_preset(first, "ground_preset", m)
	_check(TerrainRegion.attributes(first) == edited, "Unloading and reloading preserves the binding's edited attributes")
	var copy := m.duplicate(true)
	TerrainRegion.set_attribute(MapLayers.find_item(copy, MapLayers.item_key(first)), "priority", 12, copy)
	_check(TerrainRegion.attributes(first).priority == 3.4, "Duplicating a map does not share its binding dictionaries")
	var rendered := TerrainRegion.render_color(first)
	_check(rendered == Color(Color("734c92"), 0.5), "The rendered color combines the group override with its opacity")
	_check(not TerrainRegion.set_attribute(second, "not_an_attribute", 12, m), "Unknown properties cannot enter the template")
	_check(not defaults.can_be_destroyed and defaults.destroy_timecost == 5 and defaults.destroy_event_trigger.is_empty(), "Destruction defaults are disabled, five ticks and no event reference")
	var wall_defaults := TerrainPresets.attributes("wall_preset")
	_check(defaults.collision_layer == 1 and defaults.collision_mask == 0 and wall_defaults.collision_layer == 2 and wall_defaults.collision_mask == 0 and wall_defaults.can_be_destroyed, "Ground and wall templates use distinct simulation layers, empty masks and their requested cell-destruction flags")
	var floor_defaults := TerrainPresets.attributes("floor_preset")
	_check(floor_defaults.collision_layer == 1 and floor_defaults.collision_mask == 1 and not floor_defaults.can_be_destroyed, "The floor template retains its existing defaults")
	var trigger := MapLayers.add_item(m, "trigger", "eventTrigger")
	var timer := MapLayers.add_item(m, "trigger", "timer")
	TerrainRegion.set_attribute(first, "can_be_destroyed", true, m)
	TerrainRegion.set_attribute(first, "destroy_timecost", -4, m)
	_check(TerrainRegion.attributes(first).destroy_timecost == 0, "Destruction time cannot be negative")
	TerrainRegion.set_attribute(first, "destroy_timecost", 8.9, m)
	_check(TerrainRegion.attributes(first).destroy_timecost == 8, "Destruction time is stored in whole ticks")
	_check(not TerrainRegion.set_attribute(first, "destroy_event_trigger", str(timer.id), m) and not TerrainRegion.set_attribute(first, "destroy_event_trigger", "missing", m), "References reject other trigger kinds and missing nodes")
	_check(TerrainRegion.set_attribute(first, "destroy_event_trigger", str(trigger.id), m) and TerrainRegion.attributes(first).destroy_event_trigger == trigger.id, "Destruction references save the event trigger's stable node ID")
	_check(TerrainRegion.attributes(second) == defaults and TerrainPresets.attributes("ground_preset") == defaults, "Destruction edits stay isolated from other groups and default templates")
	_check(not TerrainRegion.set_attribute(second, "destroy_event_trigger", str(trigger.id), {"scene_items": []}), "Event references cannot point into another map")
	_check(TerrainRegion.set_attribute(first, "destroy_event_trigger", "", m), "An event reference can be cleared")

func _popup_number(editor: RGBColorEditor, channel: int, text: String) -> void:
	var input := editor.inputs[channel].get_line_edit()
	input.grab_focus()
	input.text = text
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	editor.popup.push_input(enter, true)
	enter.pressed = false
	editor.popup.push_input(enter, true)
	await _frames()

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
	var view := ed.map_view
	var m := view.map
	var inspector := ed.inspector
	var panel := inspector.terrain
	var library := ed.viewport_workspace.terrain_panel
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var item: Dictionary = m.scene_items.back()
	var key := MapLayers.item_key(item)
	_check(panel.visible and inspector.get_node("ObjectRow/ObjectName").text == item.name and not inspector.get_node("Scroll/Form/Size").visible, "Terrain selection replaces map properties with its group inspector")
	_check(panel.preset_id.is_empty() and panel.color_edit.disabled and not panel.priority.editable and not panel.transparency.editable, "Kind properties stay disabled until a kind is loaded")
	_check(panel.destroy_check.disabled and not panel.destroy_timecost.editable and panel.event_trigger.disabled and not panel.get_node("Destroy/Body").visible, "The destruction section starts folded and has no editable binding before loading a kind")
	var cells: Array[Vector2i] = [Vector2i(5, 3), Vector2i(3, 2), Vector2i(4, 2)]
	TerrainRegion.apply_cells(item, m, cells)
	ed.mark_map_changed(false)
	_check(panel.cells_header.text == "选中单元格 (3)" and panel.cells_list.item_count == 0 and not panel.get_node("Cells/Body").visible, "The cell section is collapsed and defers building its coordinate list")
	await _click(panel.cells_header)
	_check(panel.cells_list.item_count == 3 and panel.cells_list.get_item_text(0) == "<3, 2>" and panel.cells_list.get_item_text(2) == "<5, 3>", "The left-arrow toggle expands the sorted coordinate list")
	TerrainRegion.apply_cells(item, m, [Vector2i(2, 1)])
	ed.mark_map_changed(false)
	_check(panel.cells_list.item_count == 4 and panel.cells_list.get_item_text(0) == "<2, 1>" and panel.cells_header.button_pressed, "Live cell changes refresh the open list without collapsing it")
	await _click(panel.cells_header)
	await _click(library.cards.ground_preset)
	_check(panel.preset_id == "ground_preset" and not panel.color_edit.disabled and panel.visible_check.button_pressed and panel.transparency.value == 0 and panel.priority.value == 1, "Loading a kind binds its default inspector values")
	_check(not panel.destroy_check.disabled and not panel.destroy_check.button_pressed and panel.destroy_timecost.value == 5 and panel.destroy_timecost.suffix == "tick" and panel.event_trigger.text == "<空>", "Loading a kind initializes the destruction controls with their defaults")
	_check(panel.layer_edit.value == 1 and panel.mask_edit.value == 0 and not panel.mask_edit.buttons.any(func(button: Button) -> bool: return button.button_pressed), "Ground initially selects only Layer 1 and no Mask bits")
	var defaults := TerrainPresets.attributes("ground_preset")
	await _click(panel.visible_check)
	_check(not MapLayers.is_local_visible(m, key) and not TerrainRegion.attributes(item).visible and ed.toolbar.tool_buttons.terrain_brush.disabled, "The inspector visibility checkbox synchronizes the node eye and editing availability")
	ed.set_layer_visibility(key, true)
	_check(panel.visible_check.button_pressed and not ed.toolbar.tool_buttons.terrain_brush.disabled, "Tree visibility changes update the inspector in return")
	ed.set_layer_visibility("staticEntity", false)
	_check(panel.visible_check.button_pressed and not MapLayers.is_visible(m, key), "A hidden parent does not overwrite the binding's own visibility")
	ed.set_layer_visibility("staticEntity", true)
	panel.transparency.value = 35
	_check(is_equal_approx(TerrainRegion.attributes(item).opacity, 0.65), "Transparency editing updates only the binding's opacity")
	await _click(panel.color_edit)
	_check(panel.color_edit.popup.visible and panel.color_edit.inputs.size() == 3, "Clicking the color swatch opens the RGB popup")
	_check(panel.color_edit.popup.size.x >= 294 and panel.color_edit.sliders[0].size.x >= 100, "The RGB popup keeps a usable fixed width for sliders and numeric inputs")
	await _popup_number(panel.color_edit, 0, "64")
	panel.color_edit.sliders[1].value = 128
	await _popup_number(panel.color_edit, 2, "192")
	var edited_color := Color(64.0 / 255, 128.0 / 255, 192.0 / 255, 1)
	_check(TerrainRegion.attributes(item).color == edited_color and panel.color_edit.color == edited_color and panel.color_edit.sliders[0].value == 64 and panel.color_edit.inputs[1].value == 128, "RGB sliders and numeric inputs stay synchronized and edit the bound color")
	panel.color_edit.popup.hide()
	_check(library.cards.ground_preset.preset_color == defaults.color and TerrainPresets.attributes("ground_preset") == defaults, "The library swatch and all default attributes remain unchanged")
	await _click(panel.layer_edit.buttons[3])
	_check(TerrainRegion.attributes(item).collision_layer == 9 and panel.layer_edit.buttons[0].button_pressed and panel.layer_edit.buttons[3].button_pressed, "Layer bits can be independently selected")
	await _click(panel.layer_edit.buttons[0])
	_check(TerrainRegion.attributes(item).collision_layer == 8, "Layer bits can be independently cleared")
	await _click(panel.layer_edit.get_node("Expand"))
	await _click(panel.layer_edit.buttons[31])
	_check(TerrainRegion.attributes(item).collision_layer == (8 | (1 << 31)), "Expanding exposes and edits bit 32 without losing the lower bits")
	# Ensure the mask controls are in the scroll viewport after expanding layer rows.
	inspector.get_node("Scroll").ensure_control_visible(panel.mask_edit)
	await _frames()
	await _click(panel.mask_edit.buttons[1])
	_check(TerrainRegion.attributes(item).collision_mask == 2 and TerrainRegion.attributes(item).collision_layer == (8 | (1 << 31)), "Mask edits do not alter Layer")
	panel.priority.value = 2.3
	_check(is_equal_approx(TerrainRegion.attributes(item).priority, 2.3), "Priority accepts and retains a numeric UI value")
	inspector.get_node("Scroll").ensure_control_visible(panel.get_node("Destroy/Header"))
	await _frames()
	await _click(panel.get_node("Destroy/Header"))
	inspector.get_node("Scroll").ensure_control_visible(panel.get_node("Destroy/Body"))
	await _frames()
	_check(panel.get_node("Destroy/Body").visible, "The destruction arrow expands its three property rows")
	await _click(panel.event_trigger)
	_check(panel.empty_trigger_menu.visible and panel.trigger_menu.item_count == 0 and panel.empty_trigger_menu.size.y >= 32, "With no event triggers, the reference arrow opens a visibly empty menu")
	if native:
		DirAccess.make_dir_recursive_absolute("res://.godot/previews")
		root.get_texture().get_image().save_png("res://.godot/previews/terrain-destory-empty.png")
	panel._dismiss_trigger_menu()
	await _click(panel.destroy_check)
	panel.destroy_timecost.get_line_edit().grab_focus()
	panel.destroy_timecost.get_line_edit().text = "12"
	panel.destroy_timecost.get_line_edit().text_submitted.emit("12")
	await _frames()
	_check(TerrainRegion.attributes(item).can_be_destroyed and TerrainRegion.attributes(item).destroy_timecost == 12, "Destruction checkbox and time input update the current node/kind binding")
	var trigger := MapLayers.add_item(m, "trigger", "eventTrigger")
	trigger.name = "Cell terrain destroyed"
	MapLayers.add_item(m, "trigger", "timer")
	MapLayers.add_item(m, "trigger", "detection")
	ed.mark_map_changed(false)
	await _click(panel.event_trigger)
	_check(panel.trigger_menu.item_count == 1 and panel.trigger_menu.get_item_text(0) == trigger.name, "The reference menu lists only current-map eventTrigger nodes")
	panel.trigger_menu.id_pressed.emit(panel.trigger_menu.get_item_id(0))
	_check(TerrainRegion.attributes(item).destroy_event_trigger == trigger.id and panel.event_trigger.text == trigger.name and not panel.trigger_menu.visible, "Picking an event saves its reference and updates the closed field")
	trigger.name = "Renamed event"
	ed.mark_map_changed(false)
	_check(panel.event_trigger.text == "Renamed event" and TerrainRegion.attributes(item).destroy_event_trigger == trigger.id, "Renaming the referenced node refreshes its label without changing the reference")
	await _click(panel.event_trigger)
	_check(panel.trigger_menu.is_item_checked(0), "Opening the reference menu marks the current event selection")
	panel.trigger_menu.id_pressed.emit(panel.trigger_menu.get_item_id(panel.trigger_menu.item_count - 1))
	_check(TerrainRegion.attributes(item).destroy_event_trigger.is_empty() and panel.event_trigger.text == "<空>", "The menu can clear an existing event reference")
	await _click(panel.event_trigger)
	panel.trigger_menu.id_pressed.emit(panel.trigger_menu.get_item_id(0))
	panel.name_edit.text = "terrain courtyard"
	panel.name_edit.text_submitted.emit(panel.name_edit.text)
	_check(item.name == "terrain courtyard" and item.id == "terrain" and inspector.get_node("ObjectRow/ObjectName").text == item.name and ed.tree_panel._find_by_meta(ed.tree_panel.tree.get_root(), key).get_text(0) == item.name, "Renaming updates the tree and inspector without changing binding identity")
	panel.name_edit.text = " "
	panel.name_edit.text_submitted.emit(" ")
	_check(item.name == "terrain courtyard" and panel.name_edit.text == item.name, "Blank names are rejected and restored")
	var edited := TerrainRegion.attributes(item).duplicate(true)
	await _click(library.cards.wall_preset)
	_check(TerrainRegion.attributes(item) == TerrainPresets.attributes("wall_preset") and panel.transparency.value == 0 and panel.priority.value == 1 and panel.color_edit.color == TerrainPresets.KINDS.wall_preset.color, "Switching kinds shows the new binding's defaults")
	_check(panel.destroy_check.button_pressed and panel.destroy_timecost.value == 5 and panel.event_trigger.text == "<空>" and panel.layer_edit.value == 2 and not panel.layer_edit.buttons[0].button_pressed and panel.layer_edit.buttons[1].button_pressed and panel.mask_edit.value == 0, "Wall starts on Layer 2 with no Mask bits and destructible cell terrain")
	await _click(library.cards.ground_preset)
	_check(TerrainRegion.attributes(item) == edited and panel.transparency.value == 35 and panel.priority.value == 2.3 and panel.color_edit.color == edited_color, "Returning to the original kind restores its inspector edits")
	_check(panel.destroy_check.button_pressed and panel.destroy_timecost.value == 12 and panel.event_trigger.text == trigger.name, "Returning to a binding restores its destruction settings and event reference")
	ed.request_tree_action("staticEntity", "terrain")
	await _frames()
	var other: Dictionary = m.scene_items.back()
	var other_key := MapLayers.item_key(other)
	await _click(library.cards.ground_preset)
	_check(TerrainRegion.attributes(other) == defaults and panel.transparency.value == 0 and panel.priority.value == 1 and panel.color_edit.color == defaults.color, "A new terrain with the same kind still starts from unmodified defaults")
	panel.name_edit.text = item.name
	panel.name_edit.text_submitted.emit(item.name)
	_check(other.name != item.name and panel.name_edit.text == other.name, "Duplicate node names are rejected")
	ed.select_entity(key)
	await _frames()
	inspector.filter_edit.text = "priority"
	inspector.filter_edit.text_changed.emit("priority")
	_check(panel.get_node("Collision").visible and not panel.get_node("Visibility").visible and not panel.get_node("Cells").visible, "Filtering terrain properties retains the matching section")
	inspector.filter_edit.text = ""
	inspector.filter_edit.text_changed.emit("")
	_check(panel.get_node("Visibility").visible and not panel.get_node("Cells/Body").visible, "Clearing the filter restores section folding")
	inspector.filter_edit.text = "eventTrigger"
	inspector.filter_edit.text_changed.emit("eventTrigger")
	_check(panel.get_node("Destroy").visible and panel.get_node("Destroy/Body").visible and not panel.get_node("Collision").visible, "Property filtering finds and expands the destruction event reference")
	inspector.filter_edit.text = ""
	inspector.filter_edit.text_changed.emit("")
	await _click(library.cards.ground_preset)
	_check(panel.preset_id.is_empty() and panel.color_edit.disabled and item.terrain_cells.size() == 4, "Unloading disables kind fields and preserves the coordinate set")
	_check(panel.destroy_check.disabled and not panel.destroy_timecost.editable and panel.event_trigger.disabled, "Unloading disables destruction fields without discarding the saved values")
	await _click(library.cards.ground_preset)
	_check(TerrainRegion.attributes(item) == edited, "Reloading restores edited attributes without changing defaults")
	var second_map := m.duplicate(true)
	second_map.name = "Inspector second map"
	ed.add_map(second_map)
	ed.select_entity(key)
	panel.priority.value = 5.6
	ed.select_map(0)
	await _frames()
	_check(panel.priority.value == 2.3 and panel.preset_id == "ground_preset", "Switching maps restores the original map's binding and values")
	ed.set_layer_visibility("image", false)
	view.cam = Vector2(40, 40)
	view.zoom = 1
	view.scene.queue_redraw()
	ed.select_entity("grid")
	await _frames()
	_check(not panel.visible and inspector.get_node("Scroll/Form/Size").visible and not panel.color_edit.popup.visible, "Leaving terrain restores the map inspector and closes its popup")
	if native:
		var point := view.global_position + MapView.ORIGIN + view.cam + Vector2(3.5, 2.5) * float(m.cell)
		var pixel := root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * point))
		var expected := Color.BLACK.blend(TerrainRegion.render_color(item))
		_check(absf(pixel.r - expected.r) < 0.025 and absf(pixel.g - expected.g) < 0.025 and absf(pixel.b - expected.b) < 0.025, "The native terrain uses the inspector color and transparency outside selection highlights")
	ed.select_entity(key)
	panel.layer_edit.get_node("Expand").button_pressed = false
	inspector.get_node("Scroll").scroll_vertical = 0
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = dimensions
		await _frames()
		var scroll: ScrollContainer = inspector.get_node("Scroll")
		_check(scroll.get_h_scroll_bar().max_value <= scroll.size.x + 1, "The inspector fits its width without horizontal overflow at " + str(dimensions))
		_check(panel.layer_edit.buttons[0].size.x >= 24 and panel.color_edit.size.x >= 112, "The bit buttons and color field remain usable at " + str(dimensions))
		if native:
			DirAccess.make_dir_recursive_absolute("res://.godot/previews")
			root.get_texture().get_image().save_png("res://.godot/previews/terrain-inspector-%d.png" % dimensions.x)
	root.size = Vector2i(1440, 900)
	await _frames()
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = dimensions
		inspector.get_node("Scroll").ensure_control_visible(panel.get_node("Destroy/Body"))
		await _frames()
		var scroll: ScrollContainer = inspector.get_node("Scroll")
		_check(scroll.get_h_scroll_bar().max_value <= scroll.size.x + 1 and panel.destroy_timecost.size.x >= 90 and panel.event_trigger.size.x >= 90, "Destruction controls fit and retain usable widths at " + str(dimensions))
		if native:
			root.get_texture().get_image().save_png("res://.godot/previews/terrain-destory-%d.png" % dimensions.x)
	root.size = Vector2i(1440, 900)
	await _frames()
	inspector.get_node("Scroll").ensure_control_visible(panel.event_trigger)
	await _frames()
	await _click(panel.event_trigger)
	ed.select_entity(other_key)
	_check(not panel.trigger_menu.visible and panel.trigger_menu.item_count == 0, "Changing the binding closes and clears its event reference menu")
	ed.select_entity(key)
	inspector.get_node("Scroll").scroll_vertical = 0
	await _frames()
	await _click(panel.color_edit)
	await _frames()
	if native:
		root.get_texture().get_image().save_png("res://.godot/previews/terrain-inspector-rgb.png")
	ed.select_entity(other_key)
	_check(not panel.color_edit.popup.visible and panel.color_edit.color == defaults.color, "Changing the binding closes an open color popup and refreshes its values")
	preview.application.show_project_manager()
	_check(not panel.visible and panel.preset_id.is_empty() and not panel.color_edit.popup.visible, "Closing the project clears the inspector binding")
	print("Terrain inspector verification: ", checks, " checks, ", failures.size(), " failures · ", "native" if native else "headless")
	preview.queue_free()
	await _frames()
	WorkspaceFixture.cleanup()
	quit(0 if failures.is_empty() else 1)
