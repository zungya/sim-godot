## Tabs bind sessions and retain separate camera/selection state.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _tab(f: UIFixture, index: int) -> void:
	var tabs := f.workspace.viewport_workspace.map_tabs
	await f.pointer(tabs.global_position + tabs.get_tab_rect(index).position + Vector2(24, tabs.size.y * 0.5))

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var tabs := f.workspace.viewport_workspace.map_tabs
	check(tabs.tab_count == 0 and tabs.current_tab == -1 and not tabs.add_button.disabled, "Empty projects have an unselected enabled + tab")
	await f.click(tabs.add_button)
	check(f.workspace.new_map_dialog.visible and tabs.current_tab == -1, "The + tab opens creation without becoming a document")
	f.workspace.new_map_dialog.dismiss()
	var first := f.add_map()
	await frames()
	check(tabs.tab_count == 1 and tabs.get_tab_button_icon(0) != null and tabs.get_tab_tooltip(0).contains("32 × 24"), "A map has inline information and calibrated dimensions in its tooltip")
	f.context.select("grid")
	await frames()
	var view := f.workspace.map_view
	view.zoom_step(1.4)
	view.cam += Vector2(27, -13)
	view.set_show_coords(true)
	f.context.edit("Grid visibility", SceneOps.set_visible.bind("grid", false))
	var first_view := view.capture_view()
	await f.click(tabs.add_button)
	check(f.workspace.new_map_dialog.visible and f.context.active == first and view.cam == first_view.cam, "Creating from + preserves the active session and view")
	f.workspace.new_map_dialog.dismiss()
	f.workspace.new_map_dialog.load_basemap(f.image_path)
	await frames()
	f.workspace.grid_init_window.cancel()
	check(f.context.documents.size() == 1 and view.document == first.document and view.cam == first_view.cam, "Cancelling calibration preserves existing documents and views")
	var second := f.add_map("example", Vector2i(320, 240), 15.0)
	await frames()
	check(second.display_name() == "example (2)" and tabs.get_tab_button_icon(0) == null and tabs.get_tab_button_icon(1) != null, "Duplicate names are numbered and only the active tab has an info button")
	view.zoom_step(1.2)
	view.cam += Vector2(-33, 14)
	var second_view := view.capture_view()
	await _tab(f, 0)
	check(f.context.active == first and view.cam.is_equal_approx(first_view.cam) and is_equal_approx(view.zoom, first_view.zoom)
		and view.show_coords and not view.show_grid and f.context.selected_id() == "grid", "A real tab click restores the first document's camera, selection and visibility")
	await _tab(f, 0)
	check(f.context.active == first and first.is_dirty() and second.is_dirty(), "Selecting the active tab preserves the independent modification marks")
	await _tab(f, 1)
	check(view.cam.is_equal_approx(second_view.cam) and is_equal_approx(view.zoom, second_view.zoom) and not view.show_coords, "The second document keeps its own camera and coordinates")
	var fits := true
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		await frames()
		fits = fits and not view.get_node("NavigationBar").get_global_rect().intersects(view.canvas.get_global_rect())
		fits = fits and root.get_visible_rect().grow(1).encloses(tabs.get_global_rect())
	check(fits and view.navigation_hint.text.contains(MapView.navigation_modifier_name()), "Tabs and the separate navigation footer fit both window sizes")
	f.add_map()
	check(f.context.documents[2].display_name() == "example (3)" and tabs.tab_count == 3 and tabs.add_button.visible, "Further maps append before the always-last + entry")
	# Equal widths, retained identity and fixed slots at two window sizes.
	for index in 7: f.add_map("Long map title %d - abcdefghijklmnopqrstuvwxyz" % index)
	for window_size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = window_size
		await frames()
		var identities: Array = []
		var equal := true
		for index in 10:
			identities.append(tabs.tab_control(index))
			equal = equal and is_equal_approx(tabs.get_tab_rect(index).size.x, tabs.tab_width)
		check(equal and tabs.tab_width == MapTabs.MIN_WIDTH, "Ten maps shrink uniformly to the lower bound before scrolling " + str(window_size))
		var forced_ellipsis := true
		for index in 10:
			var title := tabs.tab_control(index).title
			forced_ellipsis = forced_ellipsis and title.clip_text and title.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
		check(forced_ellipsis, "R5 narrow map names force an ellipsis even when fewer than six characters fit")
		check(tabs.get_global_rect().encloses(tabs.add_button.get_global_rect()), "Overflow keeps + inside the header")
		var active := f.context.active
		var scroll_position := tabs.scroll.scroll_horizontal
		var positions: Array = []
		for index in 10: positions.append(tabs.get_tab_rect(index))
		f.context.edit("Rename", SceneOps.rename.bind("map", "A different long map name"))
		check(f.workspace.project_controller.save(), "Saving the tab fixture succeeds")
		await frames()
		var stable := tabs.scroll.scroll_horizontal == scroll_position
		for index in 10: stable = stable and tabs.tab_control(index) == identities[index] and tabs.get_tab_rect(index) == positions[index]
		check(stable, "Rename, dirty and save retain controls and geometry")
		# The previous map is already visible beside the last; switching must not scroll.
		await _tab(f, 8)
		check(tabs.scroll.scroll_horizontal == scroll_position and f.context.active != active, "Selecting a visible map leaves scrolling unchanged")
		await f.click(tabs.add_button)
		check(f.workspace.new_map_dialog.visible, "Pinned + is clickable while maps overflow")
		f.workspace.new_map_dialog.dismiss()
		f.context.activate(active)
		await frames()
	# With fewer maps, all tabs grow equally and + follows their actual end.
	while f.context.documents.size() > 3: f.context.remove_document(f.context.documents[-1])
	root.size = Vector2i(1440, 900)
	await frames()
	check(tabs.tab_width <= MapTabs.MAX_WIDTH and tabs.tab_width > MapTabs.MIN_WIDTH and is_equal_approx(tabs.add_button.position.x, tabs.tab_width * 3), "Fitting tabs grow equally and + follows the last tab")
	f.application.show_project_manager()
	check(tabs.tab_count == 0 and tabs.add_button.disabled and f.context.documents.is_empty(), "Closing clears documents and disables +")
	f.application.project_manager.open_project(f.folder)
	check(f.context.documents.size() == 10 and FileAccess.file_exists(f.folder.path_join(ProjectStorage.MANIFEST)), "Saved maps reopen normally")
	await f.finish("Map tabs")
