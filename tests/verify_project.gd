## Verify every resource, authored page paths, scene packing and cleanup regressions.
## godot --headless --path . -s res://tests/verify_project.gd
extends VerifySuite

func _verify_resources(path: String) -> void:
	for folder in DirAccess.get_directories_at(path):
		if not folder.begins_with("."):
			_verify_resources(path.path_join(folder))
	for file in DirAccess.get_files_at(path):
		if file.get_extension() not in ["gd", "tscn", "tres", "ttf", "svg"]:
			continue
		var resource := load(path.path_join(file))
		check(resource != null, "Resource loads: " + path.path_join(file))
		if resource is Script:
			check(resource.can_instantiate(), "Script compiles: " + path.path_join(file))
		elif resource is PackedScene:
			var node: Node = resource.instantiate()
			check(node != null, "Scene instantiates: " + path.path_join(file))
			if node != null:
				_verify_node_configuration(node, path.path_join(file))
				node.free()

func _verify_node_configuration(node: Node, scene_path: String) -> void:
	if node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF:
		check(node.custom_minimum_size.x > 0, "Wrapped Label has a positive width: " + scene_path + "/" + str(node.name))
	if node is Control:
		check(node.mouse_filter != Control.MOUSE_FILTER_IGNORE or node.tooltip_text.is_empty(),
			"Tooltip can receive mouse input: " + scene_path + "/" + str(node.name))
	if node is ScrollContainer:
		var controls := 0
		for child in node.get_children():
			controls += int(child is Control)
		check(controls == 1, "ScrollContainer has one authored child: " + scene_path + "/" + str(node.name))
	if node is BaseButton and node.button_group != null:
		check(node.button_group.resource_local_to_scene, "Button groups are isolated per scene: " + scene_path + "/" + str(node.name))
	for child in node.get_children():
		_verify_node_configuration(child, scene_path)

func _authored_paths(node: Node, path: String, out: Dictionary) -> void:
	out[path] = node
	for child in node.get_children():
		if child.owner != null:
			_authored_paths(child, str(child.name) if path == "." else path.path_join(child.name), out)

func _find_file(it: TreeItem, path: String) -> TreeItem:
	if it.get_metadata(0) == path:
		return it
	for child in it.get_children():
		var found := _find_file(child, path)
		if found != null:
			return found
	return null

func _dock_snapshot(dock: DockTabs) -> Dictionary:
	var tabs: TabBar = dock.get_node("Strip/HBox/Tabs")
	var titles := PackedStringArray()
	for index in tabs.tab_count: titles.append(tabs.get_tab_title(index))
	return {"count": dock.get_page_count(), "titles": titles, "index": dock.current_index,
		"selected": dock.get_page(dock.current_index), "tab": tabs.current_tab, "collapsed": dock.collapsed}

func _dock_reentry() -> void:
	var failed := PackedStringArray()
	for scene in ["bottom_dock", "inspector_dock"]:
		var dock: DockTabs = load("res://editor/ui/docks/" + scene + ".tscn").instantiate()
		root.add_child(dock)
		dock.set_current_index(1)
		await frames(2)
		var before := _dock_snapshot(dock)
		root.remove_child(dock)
		await frames(2)
		root.add_child(dock)
		await frames(2)
		if _dock_snapshot(dock) != before: failed.append(scene)
		dock.free()
	check(failed.is_empty(), "Dock reentry preserves page count, titles and selection: " + str(failed))

func _init() -> void:
	_verify_resources("res://")
	await _dock_reentry()
	var workspace: EditorWorkspace = load("res://editor/workspace.tscn").instantiate()
	var paths := {}
	_authored_paths(workspace, ".", paths)
	root.add_child(workspace)
	root.size = Vector2i(1440, 900)
	await frames(12)
	check(workspace.menu_bar.project_menu.get_item_shortcut(workspace.menu_bar.project_menu.get_item_index(1)) == workspace.actions.shortcut_for(&"project.save")
		and not workspace.menu_bar.get_node("HBox/Menus").is_processing_shortcut_input(), "Menus display the shared shortcut and leave dispatch to EditorActions")
	check(workspace.grid_init_window.get_node("%NavigationHint").text.contains("Command" if OS.get_name() == "macOS" else "Ctrl"), "Calibration instructions show the platform navigation modifier")
	check(workspace.bottom_dock.get_node("Body").get_index() < workspace.bottom_dock.get_node("Strip").get_index(), "Bottom tabs are authored below their pages")
	check(workspace.menu_bar.view_menu.get_item_submenu_node(workspace.menu_bar.view_menu.get_item_index(4)) == workspace.menu_bar.get_node("HBox/Menus/View/WindowMode"), "Native window mode submenu is connected")
	check(workspace.menu_bar.view_menu.get_item_submenu_node(workspace.menu_bar.view_menu.get_item_index(5)) == workspace.menu_bar.get_node("HBox/Menus/View/WindowSize"), "Native window size submenu is connected")
	var toolbar_copy: ToolbarPanel = load("res://editor/ui/panels/toolbar_panel.tscn").instantiate()
	root.add_child(toolbar_copy)
	await frames()
	check(toolbar_copy.tool_buttons.select.button_group != workspace.toolbar.tool_buttons.select.button_group,
		"Instanced toolbars do not share selection groups")
	toolbar_copy.free()
	for path in paths:
		check(workspace.get_node_or_null(NodePath(path)) == paths[path], "Authored node stays at its path: " + path)
	var packed := PackedScene.new()
	check(packed.pack(workspace) == OK, "Runtime workspace can be packed")
	var restored: Node = packed.instantiate()
	for path in paths:
		check(restored.get_node_or_null(NodePath(path)) != null, "Packing preserves authored nodes: " + path)
	restored.free()
	check(workspace.map_view.document == null, "Resource checks do not inject a preset map")
	check(workspace.map_view.get_parent().name == "CanvasWorkspace" and workspace.viewport_workspace.script_panel.get_parent() == workspace.map_view.get_parent().get_parent(), "Canvas and Script are authored siblings in the central workspace")
	check(workspace.bottom_dock.get_page_count() == 3 and workspace.bottom_dock.get_page_index(workspace.viewport_workspace.script_panel) == -1, "Script is independent of the three regular bottom pages")
	# Resource browsing is explicit; startup must not treat editor sources as an open project.
	workspace.fs_panel.set_project_root("res://")
	var folder := _find_file(workspace.fs_panel.tree.get_root(), "res://editor")
	folder.collapsed = true
	var input := UIFixture.new(self)
	await input.type_text(workspace.fs_panel.filter_edit, "workspace.gd")
	check(not folder.collapsed, "File search expands matching folders")
	await input.type_text(workspace.fs_panel.filter_edit, "")
	check(folder.collapsed, "Clearing file search restores original folder collapse")
	await input.type_text(workspace.fs_panel.filter_edit, "ui")
	check(_find_file(workspace.fs_panel.tree.get_root(), "res://editor/ui/docks/left_dock.tscn").visible, "Matching a folder keeps its contents visible")
	await input.type_text(workspace.fs_panel.filter_edit, "")
	await frames()
	var height := workspace.bottom_dock.size.y
	workspace.bottom_dock.set_collapsed(true)
	await frames()
	workspace.bottom_dock.set_collapsed(true)
	workspace.bottom_dock.set_collapsed(false)
	await frames()
	check(absf(workspace.bottom_dock.size.y - height) < 1, "Repeated collapse requests do not overwrite restore height")
	var page := VBoxContainer.new()
	page.name = "ExtraPage"
	workspace.bottom_dock.get_node("Body").add_child(page)
	await frames()
	check(workspace.bottom_dock.get_page_count() == 4, "Dock discovers added pages without reparenting")
	workspace.bottom_dock.set_current_index(3)
	page.queue_free()
	await frames()
	check(workspace.bottom_dock.get_page_count() == 3 and workspace.bottom_dock.current_index == 2, "Removing a dock page clamps selection safely")
	page = VBoxContainer.new()
	workspace.bottom_dock.get_node("Body").add_child(page)
	await frames()
	workspace.bottom_dock.get_node("Body").remove_child(page)
	page.free()
	workspace.bottom_dock.set_current_index(0)
	check(workspace.bottom_dock.get_page_count() == 3, "Removing and immediately freeing a page refreshes the dock synchronously")
	page = VBoxContainer.new()
	workspace.bottom_dock.get_node("Body").add_child(page)
	page.free()
	check(workspace.bottom_dock.get_page_count() == 3, "Freeing an attached page immediately removes its cached reference")
	await frames()
	finish("Project")
