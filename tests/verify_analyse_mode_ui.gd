extends VerifySuite

func _init() -> void: call_deferred("_run")

func _check_mode(f: UIFixture, active: String) -> void:
	var bar := f.workspace.menu_bar
	var buttons := [bar.edit_tab, bar.script_tab, bar.analyse_tab]
	check(buttons.filter(func(button: Button) -> bool: return button.button_pressed).map(func(button: Button) -> String: return button.text) == [active],
		"Only " + active + " is highlighted")
	var viewport := f.workspace.viewport_workspace
	check(viewport.map_view.is_visible_in_tree() == (active != "Script")
		and viewport.script_panel.is_visible_in_tree() == (active == "Script"), "The expected retained panel is visible")

func _model(f: UIFixture) -> Array:
	var session := f.context.active
	return [session.document, f.snapshot(session.document), session.history.state_id(), session.saved_state,
		session.is_dirty(), f.context.is_project_dirty(), SceneExport.text(session.document)]

func _switching(f: UIFixture) -> void:
	var workspace := f.workspace
	var bar := workspace.menu_bar
	var view := workspace.map_view
	var viewport := workspace.viewport_workspace
	var dock := viewport.bottom_dock
	var texture := view.texture
	var canvas := view.get_parent()
	var scene := view.scene
	check(texture != null, "The fixture displays its imported basemap")
	view.zoom_step(1.2)
	var position := view.capture_view()
	position.cam += Vector2(19, -11)
	view.restore_view(position)
	dock.set_current_index(dock.get_page_index(viewport.output_panel))
	dock.set_collapsed(true)
	await frames()
	var camera := view.capture_view()
	var bottom := [dock.current_index, dock.collapsed, dock.size.y]
	var selection := f.context.selected_id()
	var before := _model(f)
	for tab: Button in [bar.analyse_tab, bar.analyse_tab, bar.script_tab, bar.edit_tab, bar.script_tab, bar.analyse_tab]:
		await f.click(tab)
		_check_mode(f, tab.text)
		check(workspace.map_view == view and view.get_parent() == canvas and view.scene == scene and view.texture == texture
			and view.capture_view() == camera and f.context.selected_id() == selection, "Mode switches retain the canvas, texture, camera and selection")
		check([dock.current_index, dock.collapsed, dock.size.y] == bottom and _model(f) == before,
			"Mode switches preserve the dock, model, history, dirty state and export bytes")

func _actions(f: UIFixture) -> void:
	var workspace := f.workspace
	var view := workspace.map_view
	var viewport := workspace.viewport_workspace
	var menu := workspace.menu_bar
	var actions := workspace.actions
	var grid := view.show_grid
	var coords := view.show_coords
	f.key(KEY_G)
	f.key(KEY_C)
	f.key(KEY_HOME)
	check(view.show_grid != grid and view.show_coords != coords and view.capture_view().fit, "Analyse dispatches G, C and Home as canvas actions")
	var readonly := _model(f)
	f.key(KEY_Z, 0, true)
	await f.click(workspace.toolbar.tool_buttons[&"move"])
	check(view.tool.id == &"select" and not actions.is_enabled(&"tool.move") and _model(f) == readonly, "D15 disables editing tools and Undo in Analyse")
	f.context.begin_placement("dynamicEntity", &"character")
	check(f.context.placement == null and _model(f) == readonly, "D15 rejects model placement in Analyse")
	await f.click(menu.edit_tab)
	await f.click(workspace.toolbar.tool_buttons[&"move"])
	check(view.tool.id == &"move", "Editing tools resume in 2D")
	await f.click(menu.analyse_tab)

	await f.click(menu.script_tab)
	var panel := viewport.script_panel
	var text := NodeCodec.encode(f.context.selected_node())
	text.properties.name = "Unsaved Analyse fixture"
	await f.type_text(panel.editor, NodeCodec.write(text))
	check(panel.editor.has_focus() and actions.is_enabled(&"script.apply") and actions.is_enabled(&"script.discard"), "Script owns text focus and enables its draft actions")
	var before := _model(f)
	var selection := f.context.selected_id()
	var draft := f.context.active.drafts.text(selection)
	actions.trigger(&"mode.analyse")
	await frames()
	check(not panel.editor.has_focus() and viewport.is_analyse_active(), "Leaving Script through the action releases CodeEdit focus")
	var dispatched := {"apply": false}
	actions.triggered.connect(func(id: StringName) -> void:
		if id == &"script.apply": dispatched.apply = true)
	f.key(KEY_ENTER, 0, true)
	check(not dispatched.apply and not actions.trigger(&"script.apply") and not actions.trigger(&"script.discard")
		and _model(f) == before and f.context.active.drafts.text(selection) == draft, "Analyse cannot apply or discard a Script draft")
	await f.click(menu.script_tab)
	await f.click(panel.discard_button)
	await f.click(menu.analyse_tab)
	check(f.context.active.drafts.is_empty(), "Script still handles the preserved draft")

func _disabled(f: UIFixture) -> void:
	check(f.workspace.menu_bar.analyse_tab.disabled and not f.workspace.actions.trigger(&"mode.analyse"), "Unavailable Analyse is disabled in the toolbar and dispatcher")
	await f.click(f.workspace.menu_bar.analyse_tab)
	_check_mode(f, "2D")

func _lifecycle(f: UIFixture) -> void:
	var workspace := f.workspace
	var menu := workspace.menu_bar
	var controller := workspace.project_controller
	var path := f.folder.path_join(f.context.active.files.grid)
	var source := FileAccess.get_file_as_string(path)
	f.write(path, "{invalid grid")
	controller.revert()
	await frames()
	check(f.context.active.is_broken(), "Reload opens the broken fixture in source-only mode")
	await _disabled(f)
	await f.click(menu.script_tab)
	check(workspace.viewport_workspace.is_script_active(), "Broken maps can still be repaired in Script")
	f.write(path, source)
	controller.revert()
	await frames()
	check(not f.context.active.is_broken() and not menu.analyse_tab.disabled, "Restoring the map re-enables Analyse")
	await f.click(menu.analyse_tab)
	await f.click(menu.run_button)
	check(f.context.simulation != null, "Run starts the local simulator from Analyse")
	await _disabled(f)
	await f.click(menu.pause_button)
	check(f.context.simulation.paused and menu.analyse_tab.disabled, "Pausing still leaves Analyse disabled")
	await f.click(menu.stop_button)
	check(f.context.simulation == null and not menu.analyse_tab.disabled, "Stopping re-enables Analyse")
	_check_mode(f, "2D")
	await f.click(menu.analyse_tab)
	check(not workspace.actions.trigger(&"map.delete"), "D15 disables map deletion in Analyse")
	await f.click(menu.edit_tab)
	workspace.actions.trigger(&"map.delete")
	await f.dialog_click(workspace.delete_map_dialog, workspace.delete_map_dialog.get_ok_button())
	check(f.context.active == null and f.context.documents.is_empty(), "Deleting the final map clears the active document")
	await _disabled(f)
	f.add_map("Close fixture")
	check(controller.save(), "Save the fixture before closing its project")
	await f.click(menu.analyse_tab)
	await f.click(f.application.get_node("%BackButton"))
	check(f.context.project_root.is_empty() and workspace.viewport_workspace.is_2d_active()
		and menu.edit_tab.button_pressed and menu.analyse_tab.disabled and f.application.project_manager.visible, "Closing the project restores 2D in the retained workspace")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var tabs := f.workspace.menu_bar.edit_tab.get_parent().get_children()
	check(tabs.map(func(button: Button) -> String: return button.text) == ["2D", "Script", "Analyse"], "The mode strip contains exactly 2D, Script and Analyse")
	await _disabled(f)
	f.add_map()
	f.add_node(&"character")
	check(f.workspace.project_controller.save(), "Save the fixture before switching modes")
	await _switching(f)
	await _actions(f)
	await _lifecycle(f)
	await f.finish("Analyse mode UI")
