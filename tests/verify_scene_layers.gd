extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var document := f.context.active.document
	var first := f.context.active
	var children := PackedStringArray()
	for child in f.row("map").get_children(): children.append(child.get_metadata(0))
	check(children == PackedStringArray(["image", "grid", "entity", "semantic", "trigger", "event", "signal", "behavior"])
		and f.row("image").get_text(0) == "底图" and f.row("grid").get_text(0) == "Grid (32 × 24)", "Fixed hierarchy, titles and calibrated Grid dimensions preserve the authored UI")
	var policy := true
	for id in document.ids(): policy = policy and ((f.row(id).get_button_by_id(0, 0) >= 0) == document.supports_visibility(id))
	check(policy and document.children("entity") == PackedStringArray(["staticEntity", "dynamicEntity"]), "Eye availability follows the registry and static entities precede dynamic entities")
	f.context.edit("Measurement fixture", func(tx: SceneTransaction) -> void:
		tx.set_value("image", "measure_start", Vector2(30, 40))
		tx.set_value("image", "measure_end", Vector2(190, 40)))
	f.context.select("semantic")
	await f.tree_click("grid", MOUSE_BUTTON_LEFT, 0)
	check(not f.workspace.map_view.show_grid and not f.workspace.toolbar.grid_btn.button_pressed and f.context.selected_id() == "semantic", "Eye input edits grid visibility without changing selection and synchronizes Toolbar")
	var calibration := document.node("image")
	await f.tree_click("image", MOUSE_BUTTON_LEFT, 0)
	check(not document.is_visible("image") and document.node("image").props.measure_end == calibration.props.measure_end and f.workspace.map_view.has_measurement(), "Hiding an image preserves calibration")
	if f.native:
		await frames()
		var view := f.workspace.map_view
		var point := Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(20, 10)))
		check(root.get_texture().get_image().get_pixelv(point).is_equal_approx(EditorStyle.GRID_BG), "A hidden image exposes the black grid interior")
	await f.tree_click("image", MOUSE_BUTTON_LEFT, 0)
	await f.click(f.workspace.toolbar.grid_btn)
	check(document.is_visible("image") and f.workspace.map_view.show_grid and f.row("grid").get_button(0, 0) == EIcons.tex("eye", 16), "Image restoration and Toolbar input update the same node flags")
	if f.native:
		await frames()
		var view := f.workspace.map_view
		var point := view.global_position + MapView.ORIGIN + view.cam + Vector2(100, 40) * view.zoom
		check(root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * point)).is_equal_approx(Color("91c7ff")), "Restoring the image renders its retained measurement line over the grid")
	var object := f.add_node(&"object")
	var character := f.add_node(&"character")
	var area := f.add_node(&"area")
	var event := f.add_node(&"eventTrigger")
	check(f.row(object).get_button_by_id(0, 0) >= 0 and f.row(event).get_button_by_id(0, 0) < 0, "Object rows inherit their property eye policy")
	await f.tree_click(object, MOUSE_BUTTON_LEFT, 0)
	await f.tree_click("entity", MOUSE_BUTTON_LEFT, 0)
	check(not document.is_visible(character) and document.is_visible(area) and f.row("dynamicEntity").get_button_color(0, 0).a < 0.5, "Parent visibility masks descendants and dims inherited eyes without affecting Semantic")
	await f.tree_click("entity", MOUSE_BUTTON_LEFT, 0)
	check(not document.node(object).props.visible and document.is_visible(character), "Restoring a parent preserves the child's own hidden flag")
	await f.tree_click("map", MOUSE_BUTTON_LEFT, 0)
	check(not document.is_visible(area) and document.node("grid").props.visible, "The root masks descendants without changing local flags")
	await f.tree_click("map", MOUSE_BUTTON_LEFT, 0)
	await f.type_text(f.workspace.tree_panel.filter_edit, object)
	check(f.row("entity").visible and f.row("staticEntity").visible and not f.row("semantic").visible, "Filtering retains matching ancestors")
	await f.tree_click(object, MOUSE_BUTTON_LEFT, 0)
	check(document.is_visible(object) and f.workspace.tree_panel.filter_edit.text == object, "A filtered eye edit preserves the filter and row")
	await f.type_text(f.workspace.tree_panel.filter_edit, "")
	await f.tree_click("image", MOUSE_BUTTON_LEFT, 0)
	f.add_map("Second")
	check(f.workspace.map_view.document.is_visible("image"), "New documents have independent visibility")
	f.context.activate(first)
	check(not document.is_visible("image") and f.row("image").get_button(0, 0) == EIcons.tex("eye_off", 16) and SceneRules.check_scene(document).is_empty(), "Switching restores the first document's flags and valid hierarchy")
	await f.finish("Scene layers")
