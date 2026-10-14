## Native dispatch, menus, text undo, modal blocking and unavailable documents.
extends VerifySuite

var _counts := {}
const NORMAL_ACTIONS := [&"grid.resize", &"edit.undo", &"edit.redo", &"view.toggle_grid", &"view.toggle_coords", &"view.fit", &"view.zoom_in", &"view.zoom_out"]

func _init() -> void: call_deferred("_run")

func _unavailable(f: UIFixture, label: String) -> void:
	var unavailable := PackedStringArray()
	for id in NORMAL_ACTIONS:
		if f.context.actions.is_enabled(id): unavailable.append(id)
	check(unavailable.is_empty() and f.workspace.menu_bar.edit_menu.is_item_disabled(0)
		and f.workspace.menu_bar.edit_menu.is_item_disabled(1), label + " disables normal-document actions and history menus: " + str(unavailable))
	var before := _counts.duplicate()
	f.workspace.viewport_workspace.show_2d()
	for key in [KEY_G, KEY_C, KEY_HOME]: f.key(key)
	f.key(KEY_Z, 0, true)
	f.key(KEY_Z, 0, true, null, true)
	await frames()
	check(_counts == before, label + " ignores disabled shortcuts without dispatch or errors")

func _blocked(f: UIFixture, dialog: Window, label: String) -> void:
	await frames()
	check(dialog.visible and dialog.exclusive, label + " is an actual modal window")
	var before := _counts.duplicate()
	var session := f.context.active
	var source := f.snapshot(session.document)
	var mode := root.mode
	for key in [KEY_G, KEY_C, KEY_HOME, KEY_TAB, KEY_F10, KEY_F11]: f.key(key)
	for key in [KEY_S, KEY_Z, KEY_N, KEY_Q, KEY_ENTER]: f.key(key, 0, true)
	f.key(KEY_Z, 0, true, null, true)
	await frames()
	check(_counts == before and root.mode == mode and f.context.active == session and f.snapshot(session.document) == source,
		label + " suppresses every registered shortcut including save, apply, quit and display")

func _modals(f: UIFixture) -> void:
	f.context.edit("Modal fixture", SceneOps.rename.bind("map", "Unsaved for modal checks"))
	f.workspace.viewport_workspace.show_2d()
	f.workspace.actions.trigger(&"map.new")
	await _blocked(f, f.workspace.new_map_dialog, "New Map")
	f.workspace.new_map_dialog.dismiss()
	f.workspace.actions.trigger(&"grid.resize")
	await _blocked(f, f.workspace.grid_size_dialog, "Grid Size")
	await f.dialog_click(f.workspace.grid_size_dialog, f.workspace.grid_size_dialog.get_cancel_button())
	f.workspace.actions.trigger(&"map.delete")
	await _blocked(f, f.workspace.delete_map_dialog, "Delete Map")
	await f.dialog_click(f.workspace.delete_map_dialog, f.workspace.delete_map_dialog.get_cancel_button())
	f.workspace.actions.trigger(&"help.canvas")
	var info := f.workspace.get_node("InfoDialog") as AcceptDialog
	await _blocked(f, info, "Info")
	await f.dialog_click(info, info.get_ok_button())
	f.workspace.actions.trigger(&"project.close")
	await _blocked(f, f.application.unsaved_dialog, "Unsaved Changes")
	await f.dialog_click(f.application.unsaved_dialog, f.application.unsaved_dialog.get_cancel_button())
	f.workspace.actions.trigger(&"project.revert")
	await _blocked(f, f.application.revert_dialog, "Revert Project")
	await f.dialog_click(f.application.revert_dialog, f.application.revert_dialog.get_cancel_button())
	f.workspace.new_map_dialog.load_basemap(f.image_path)
	await _blocked(f, f.workspace.grid_init_window, "Calibration")
	f.workspace.grid_init_window.cancel()

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var actions := f.workspace.actions
	actions.triggered.connect(func(id: StringName) -> void: _counts[id] = _counts.get(id, 0) + 1)
	var missing := PackedStringArray()
	for id in [&"project.save", &"project.revert", &"project.close", &"app.quit", &"map.new", &"map.delete", &"grid.resize", &"edit.undo", &"edit.redo", &"view.toggle_grid", &"view.toggle_coords", &"view.fit", &"view.zoom_in", &"view.zoom_out", &"view.focus_mode", &"view.fullscreen", &"view.maximize", &"mode.canvas", &"mode.script", &"script.apply", &"script.discard", &"help.canvas"]:
		if not actions.has(id): missing.append(id)
	check(missing.is_empty(), "Application and Workspace register the complete phase-7 action table: " + str(missing))
	await _unavailable(f, "No document")
	var session := f.add_map()
	await frames()
	check(f.workspace.menu_bar.edit_menu.is_item_disabled(0) and f.workspace.menu_bar.edit_menu.is_item_disabled(1), "A new scene starts with disabled Undo and Redo menus")
	var original := session.document.node("map")
	f.context.edit("Keyboard rename", SceneOps.rename.bind("map", "Renamed by command"))
	var changed := session.document.node("map")
	f.application.get_node("%BackButton").grab_focus()
	f.key(KEY_Z, 0, true)
	check(session.document.node("map") == original and _counts.get(&"edit.undo", 0) == 1
		and f.workspace.menu_bar.edit_menu.is_item_disabled(0) and not f.workspace.menu_bar.edit_menu.is_item_disabled(1), "Mod+Z dispatches once and updates both history menu states")
	f.key(KEY_Z, 0, true, null, true)
	check(session.document.node("map") == changed and _counts.get(&"edit.redo", 0) == 1, "Mod+Shift+Z dispatches one redo")
	f.workspace.menu_bar.edit_menu.popup()
	await f.menu_pick(f.workspace.menu_bar.edit_menu, 0)
	check(session.document.node("map") == original and _counts[&"edit.undo"] == 2, "Real Undo menu selection uses the same action")
	f.workspace.menu_bar.edit_menu.popup()
	await f.menu_pick(f.workspace.menu_bar.edit_menu, 1)
	check(session.document.node("map") == changed and _counts[&"edit.redo"] == 2, "Real Redo menu selection uses the same action")
	f.key(KEY_G)
	check(not f.workspace.map_view.show_grid and _counts.get(&"view.toggle_grid", 0) == 1
		and not f.workspace.toolbar.grid_btn.button_pressed and not f.workspace.menu_bar.view_menu.is_item_checked(0), "G dispatches once and synchronizes the grid node, toolbar and menu")
	f.key(KEY_Z, 0, true)
	f.key(KEY_C)
	check(f.workspace.map_view.show_coords and _counts.get(&"view.toggle_coords", 0) == 1
		and f.workspace.toolbar.coords_btn.button_pressed and f.workspace.menu_bar.view_menu.is_item_checked(1), "C dispatches once and synchronizes the view controls")
	f.workspace.map_view.zoom_step(1.3)
	f.key(KEY_HOME)
	check(_counts.get(&"view.fit", 0) == 1, "Home performs one fit")
	await f.click(f.workspace.toolbar.coords_btn)
	await f.click(f.workspace.toolbar.grid_btn)
	await f.click(f.workspace.toolbar.zoom_btn)
	check(not f.workspace.map_view.show_coords and not f.workspace.map_view.show_grid
		and _counts[&"view.toggle_coords"] == 2 and _counts[&"view.toggle_grid"] == 2 and _counts[&"view.fit"] == 2,
		"Toolbar toggles and fit each dispatch their shared action once")
	f.application.get_node("%BackButton").grab_focus()
	f.key(KEY_TAB)
	check(not f.workspace.left_dock.visible and _counts.get(&"view.focus_mode", 0) == 1, "Tab runs before nontext focus traversal and enters focus mode once")
	f.key(KEY_TAB)
	await f.click(f.workspace.menu_bar.script_tab)
	var panel := f.workspace.viewport_workspace.script_panel
	var before := _counts.duplicate()
	var camera := f.workspace.map_view.capture_view()
	for key in [KEY_G, KEY_C, KEY_HOME]: f.key(key)
	panel.editor.release_focus()
	for key in [KEY_G, KEY_C, KEY_HOME]: f.key(key)
	check(_counts == before and f.workspace.map_view.capture_view() == camera, "Script ignores canvas shortcuts with and without CodeEdit focus")
	var value := NodeCodec.encode(session.document.node("map"))
	value.properties.name = "Text drafted"
	await f.type_text(panel.editor, NodeCodec.write(value))
	var text := panel.editor.text
	var state := session.history.state_id()
	before = _counts.duplicate()
	f.key(KEY_Z, 0, true)
	check(panel.editor.text != text and session.history.state_id() == state and session.document.node("map") == changed
		and _counts == before, "Script Mod+Z edits only the CodeEdit undo buffer")
	f.key(KEY_Z, 0, true, null, true)
	check(panel.editor.text == text and _counts == before, "Script Mod+Shift+Z restores only text")
	f.key(KEY_ENTER, 0, true)
	check(session.document.node("map").props.name == "Text drafted" and session.drafts.is_empty()
		and _counts.get(&"script.apply", 0) == 1, "Script Mod+Enter applies once without inserting a newline")
	f.key(KEY_S, 0, true)
	check(not f.context.is_project_dirty() and _counts.get(&"project.save", 0) == 1
		and ProjectStorage.load_project(f.folder).scenes[0].document.node("map").props.name == "Text drafted", "Script Mod+S saves once through the project action")
	await _modals(f)
	f.write(f.folder.path_join(f.context.active.files.grid), "{ broken for actions")
	f.workspace.project_controller.revert()
	await _unavailable(f, "Broken document")
	check(actions.is_enabled(&"mode.script") and actions.is_enabled(&"map.delete")
		and not actions.is_enabled(&"tool.select"), "Broken scenes retain source/delete actions and disable canvas tools")
	f.application.show_project_manager()
	check(actions.is_enabled(&"app.quit") and actions.is_enabled(&"view.fullscreen") and actions.is_enabled(&"view.maximize")
		and not actions.is_enabled(&"project.save"), "Global app/display actions remain available in Project Manager")
	f.application.project_manager.show_create_dialog()
	await frames()
	before = _counts.duplicate()
	f.key(KEY_F10)
	f.key(KEY_F11)
	f.key(KEY_Q, 0, true)
	check(_counts == before, "Project Manager creation blocks global quit and display shortcuts")
	await f.dialog_click(f.application.project_manager.create_dialog, f.application.project_manager.create_dialog.get_cancel_button())
	await f.finish("Editor actions UI")
