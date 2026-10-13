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
	check(tabs.tab_count == 1 and tabs.current_tab == -1 and not tabs.is_tab_disabled(0), "Empty projects have an unselected enabled + tab")
	await _tab(f, 0)
	check(f.workspace.new_map_dialog.visible and tabs.current_tab == -1, "The + tab opens creation without becoming a document")
	f.workspace.new_map_dialog.dismiss()
	var first := f.add_map()
	await frames()
	check(tabs.tab_count == 2 and tabs.get_tab_button_icon(0) != null and tabs.get_tab_tooltip(0).contains("32 × 24"), "A map has inline information and calibrated dimensions in its tooltip")
	f.context.select("grid")
	await frames()
	var view := f.workspace.map_view
	view.zoom_step(1.4)
	view.cam += Vector2(27, -13)
	view.set_show_coords(true)
	f.context.edit("Grid visibility", SceneOps.set_visible.bind("grid", false))
	var first_view := view.capture_view()
	await _tab(f, 1)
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
	check(f.context.documents[2].display_name() == "example (3)" and tabs.get_tab_title(3) == "+", "Further maps append before the always-last + entry")
	f.application.show_project_manager()
	check(tabs.tab_count == 1 and tabs.is_tab_disabled(0) and f.context.documents.is_empty(), "Closing clears documents and disables +")
	f.application.project_manager.open_project(f.folder)
	check(f.context.documents.is_empty() and not FileAccess.file_exists(f.folder.path_join(ProjectStorage.MANIFEST)), "Discarded unsaved maps are not silently reloaded")
	await f.finish("Map tabs")
