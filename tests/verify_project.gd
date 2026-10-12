## Verify every resource, authored page paths, scene packing and cleanup regressions.
## godot --headless --path . -s res://tests/verify_project.gd
extends SceneTree
var checks := 0
var failures := 0

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _frames(count := 8) -> void:
	for i in count:
		await process_frame

func _verify_resources(path: String) -> void:
	for folder in DirAccess.get_directories_at(path):
		if not folder.begins_with("."):
			_verify_resources(path.path_join(folder))
	for file in DirAccess.get_files_at(path):
		if file.get_extension() not in ["gd", "tscn", "tres", "ttf", "svg"]:
			continue
		var resource := load(path.path_join(file))
		_check(resource != null, "Resource loads: " + path.path_join(file))
		if resource is Script:
			_check(resource.can_instantiate(), "Script compiles: " + path.path_join(file))
		elif resource is PackedScene:
			var node: Node = resource.instantiate()
			_check(node != null, "Scene instantiates: " + path.path_join(file))
			if node != null:
				_verify_node_configuration(node, path.path_join(file))
				node.free()

func _verify_node_configuration(node: Node, scene_path: String) -> void:
	if node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF:
		_check(node.custom_minimum_size.x > 0, "Wrapped Label has a positive width: " + scene_path + "/" + str(node.name))
	if node is Control:
		_check(node.mouse_filter != Control.MOUSE_FILTER_IGNORE or node.tooltip_text.is_empty(),
			"Tooltip can receive mouse input: " + scene_path + "/" + str(node.name))
	if node is ScrollContainer:
		var controls := 0
		for child in node.get_children():
			controls += int(child is Control)
		_check(controls == 1, "ScrollContainer has one authored child: " + scene_path + "/" + str(node.name))
	if node is BaseButton and node.button_group != null:
		_check(node.button_group.resource_local_to_scene, "Button groups are isolated per scene: " + scene_path + "/" + str(node.name))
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

func _init() -> void:
	_verify_resources("res://")
	var workspace: EditorWorkspace = load("res://editor/workspace.tscn").instantiate()
	var paths := {}
	_authored_paths(workspace, ".", paths)
	root.add_child(workspace)
	root.size = Vector2i(1440, 900)
	await _frames(12)
	var primary_modifier := KEY_MASK_META if OS.get_name() == "macOS" else KEY_MASK_CTRL
	_check(workspace.menu_bar.project_menu.get_item_accelerator(workspace.menu_bar.project_menu.get_item_index(1)) == (primary_modifier | KEY_S), "Save uses Command on macOS and Ctrl elsewhere")
	_check(workspace.grid_init_window.get_node("%NavigationHint").text.contains("Command" if OS.get_name() == "macOS" else "Ctrl"), "Calibration instructions show the platform navigation modifier")
	_check(workspace.bottom_dock.get_node("Body").get_index() < workspace.bottom_dock.get_node("Strip").get_index(), "Bottom tabs are authored below their pages")
	_check(workspace.menu_bar.view_menu.get_item_submenu_node(workspace.menu_bar.view_menu.get_item_index(4)) == workspace.menu_bar._window_menu, "Native window mode submenu is connected")
	_check(workspace.menu_bar.view_menu.get_item_submenu_node(workspace.menu_bar.view_menu.get_item_index(5)) == workspace.menu_bar._size_menu, "Native window size submenu is connected")
	var toolbar_copy: Control = load("res://editor/ui/panels/toolbar_panel.tscn").instantiate()
	_check(toolbar_copy.get_node("HBox/SelectBtn").button_group != workspace.toolbar.get_node("HBox/SelectBtn").button_group,
		"Instanced toolbars do not share selection groups")
	toolbar_copy.free()
	for path in paths:
		_check(workspace.get_node_or_null(NodePath(path)) == paths[path], "Authored node stays at its path: " + path)
	var packed := PackedScene.new()
	_check(packed.pack(workspace) == OK, "Runtime workspace can be packed")
	var restored: Node = packed.instantiate()
	for path in paths:
		_check(restored.get_node_or_null(NodePath(path)) != null, "Packing preserves authored nodes: " + path)
	restored.free()
	_check(workspace.map_view.map.is_empty(), "Resource checks do not inject a preset map")
	_check(workspace.map_view.get_parent().name == "CanvasWorkspace" and workspace.viewport_workspace.script_panel.get_parent() == workspace.map_view.get_parent().get_parent(), "Canvas and Script are authored siblings in the central workspace")
	_check(workspace.bottom_dock.get_page_count() == 3 and workspace.bottom_dock.get_page_index(workspace.viewport_workspace.script_panel) == -1, "Script is independent of the three regular bottom pages")
	# Resource browsing is explicit; startup must not treat editor sources as an open project.
	workspace.fs_panel.set_project_root("res://")
	var folder := _find_file(workspace.fs_panel.tree.get_root(), "res://editor")
	folder.collapsed = true
	workspace.fs_panel.filter_edit.text = "workspace.gd"
	workspace.fs_panel.filter_edit.text_changed.emit("workspace.gd")
	_check(not folder.collapsed, "File search expands matching folders")
	workspace.fs_panel.filter_edit.text = ""
	workspace.fs_panel.filter_edit.text_changed.emit("")
	_check(folder.collapsed, "Clearing file search restores original folder collapse")
	workspace.fs_panel.filter_edit.text = "ui"
	workspace.fs_panel.filter_edit.text_changed.emit("ui")
	_check(_find_file(workspace.fs_panel.tree.get_root(), "res://editor/ui/docks/left_dock.tscn").visible, "Matching a folder keeps its contents visible")
	workspace.fs_panel.filter_edit.text = ""
	workspace.fs_panel.filter_edit.text_changed.emit("")
	await _frames()
	var height := workspace.bottom_dock.size.y
	workspace.bottom_dock.set_collapsed(true)
	await _frames()
	workspace.bottom_dock.set_collapsed(true)
	workspace.bottom_dock.set_collapsed(false)
	await _frames()
	_check(absf(workspace.bottom_dock.size.y - height) < 1, "Repeated collapse requests do not overwrite restore height")
	var page := VBoxContainer.new()
	page.name = "ExtraPage"
	workspace.bottom_dock.get_node("Body").add_child(page)
	await _frames()
	_check(workspace.bottom_dock.get_page_count() == 4, "Dock discovers added pages without reparenting")
	workspace.bottom_dock.set_current_index(3)
	page.queue_free()
	await _frames()
	_check(workspace.bottom_dock.get_page_count() == 3 and workspace.bottom_dock.current_index == 2, "Removing a dock page clamps selection safely")
	page = VBoxContainer.new()
	workspace.bottom_dock.get_node("Body").add_child(page)
	await _frames()
	workspace.bottom_dock.get_node("Body").remove_child(page)
	page.free()
	workspace.bottom_dock.set_current_index(0)
	await _frames()
	_check(workspace.bottom_dock.get_page_count() == 3, "Immediate page deletion is safe before the deferred dock refresh")
	print("Project verification: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
