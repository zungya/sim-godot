## The authored application, real input, and v9 persistence in one vertical slice.
extends VerifySuite

var native := false
const WorkspaceFixture = preload("res://tests/helpers/workspace_fixture.gd")

var _application: EditorApplication
var _folder: String
var _source: String

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	native = "--native" in OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1440, 900)
	_application = load("res://editor/application.tscn").instantiate()
	_application.settings_path = temp_dir("workspace_slice_settings").path_join("settings.cfg")
	root.add_child(_application)
	await frames()
	_folder = temp_dir("workspace_slice")
	_source = temp_dir("workspace_slice_source").path_join("base.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color("749269"))
	image.save_png(_source)
	var source_bytes := FileAccess.get_file_as_bytes(_source)
	check(_application.project_manager.open_project(_folder), "Manager opens an empty project in the actual application")
	var workspace := _application.workspace
	var context := workspace.context
	var controller := workspace.project_controller
	var draft := _document("Slice")
	check(controller.create_map(draft, _source) and controller.create_map(_document("Slice"), _source), "Controller creates and activates calibrated documents")
	check(context.documents[1].display_name() == "Slice (2)" and context.active == context.documents[1] and FileAccess.get_file_as_bytes(_source) == source_bytes, "Creation deduplicates names and preserves the imported source")
	var first := context.documents[0]
	context.activate(first)
	check(context.edit("Seed nodes", func(tx: SceneTransaction) -> void:
		var event := tx.add_node("rule", &"rule")
		var terrain := tx.add_node("staticEntity", &"terrain")
		SceneOps.set_terrain_kind(tx, terrain.id, "wall_preset")
		SceneOps.set_visible(tx, terrain.id, false)
		tx.set_value(terrain.id, "collision_layer", 4294967295)
		tx.set_value(event.id, "when", [{"type": "destroyed", "target": terrain.id}])
		tx.set_value(terrain.id, "cells", {Vector2i(1, 1): true, Vector2i(2, 1): true})
		tx.set_value("image", "offset", Vector2(3, 4))).is_empty(), "Fixture enters the same transaction boundary as UI edits")
	check(controller.save(), "Controller saves the initial v9 project")
	_application.request_project_manager()
	check(_application.project_manager.visible and not context.is_project_dirty(), "Closing a saved project returns to the manager")
	check(_application.project_manager.open_project(_folder), "The manager loads the saved v9 project")
	await frames()
	first = context.active
	var tree := workspace.tree_panel.tree
	var row := _row(tree.get_root(), "terrain")
	check(row != null and row.get_parent().get_metadata(0) == "staticEntity" and tree.get_root().get_text(0) == "Slice", "The scene tree displays stable node identities and hierarchy")
	await _click_tree(tree, row)
	check(context.selected_id() == "terrain" and workspace.inspector.name_edit.text == "terrain", "Native tree selection binds Inspector to the canonical node")
	var events := {"edit": 0}
	context.document_edited.connect(func(_session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void: events.edit += 1)
	var original := first.document.node("terrain")
	await _name("Renamed terrain")
	check(events.edit == 1 and first.document.node("terrain").props.name == "Renamed terrain" and row.get_text(0) == "Renamed terrain", "An Inspector name submission creates one edit and updates the tree")
	check(context.is_project_dirty() and workspace.viewport_workspace.map_tabs.is_tab_dirty(0) and _application.get_node("%SaveButton").text.ends_with(" *"), "History drives the tab and Save modification marks")
	check(workspace.actions.is_enabled(&"edit.undo") and not workspace.actions.is_enabled(&"edit.redo"), "Edit actions follow the active document history")
	context.undo()
	check(first.document.node("terrain") == original and workspace.inspector.name_edit.text == "terrain" and row.get_text(0) == "terrain" and not context.is_project_dirty(), "Undo restores the frozen node, both panels, and the saved state")
	context.redo()
	check(first.document.node("terrain").props.name == "Renamed terrain" and workspace.inspector.name_edit.text == "Renamed terrain" and context.is_project_dirty(), "Redo restores the edited model and Inspector")
	await _name("", true)
	check(first.document.node("terrain").props.name == "Renamed terrain" and workspace.inspector.name_edit.text == "Renamed terrain" and events.edit == 3, "A rejected property edit restores controls without changing history")
	await _name("Saved pending", false)
	var expected: Dictionary
	_key(KEY_S, 0, true)
	await frames()
	expected = _snapshot(first.document)
	check(first.document.node("terrain").props.name == "Saved pending" and not context.is_project_dirty(), "Save commits pending Inspector input before writing the project")
	check(_application.get_node("%SaveButton").text == "Save project" and not workspace.viewport_workspace.map_tabs.is_tab_dirty(0), "Saving clears the derived UI modification marks")
	await _click(_application.get_node("%BackButton"))
	check(_application.project_manager.visible and not _application.unsaved_dialog.visible, "The native Back button closes the saved project")
	_application.project_manager.open_project(_folder)
	await frames()
	check(_snapshot(context.active.document) == expected and context.documents.size() == 2 and context.basemaps.texture(context.active.document) != null, "Reopening is deeply equal, including cells, masks, references, calibration and visibility")
	await _project_commands()
	await _unreadable_projects()
	await _source_and_layout()
	_application.queue_free()
	await frames()
	var preview := WorkspaceFixture.create_preview(self)
	var original_image := FileAccess.get_file_as_bytes(preview.image_path)
	root.add_child(preview)
	await frames()
	check(preview.startup_error.is_empty() and preview.application.workspace.context.active.document.grid_size() == Vector2i(45, 45)
		and FileAccess.get_file_as_bytes(preview.image_path) == original_image, "The development entry creates a v9 preview without writing the fixture image")
	preview.queue_free()
	await frames()
	finish("Workspace slice", " · " + ("native" if native else "headless"))

func _project_commands() -> void:
	var context := _application.workspace.context
	var controller := _application.workspace.project_controller
	var first := context.active
	var path := _folder.path_join(first.files.map)
	var disk := NodeCodec.encode(first.document.node("map"))
	disk.properties.name = "External clean"
	_write(path, NodeCodec.write(disk))
	controller.check_external_changes()
	check(context.active != first and context.active.display_name() == "External clean" and not context.is_project_dirty(), "A clean project reloads external changes")
	await _name("Local name", false)
	first = context.active
	disk.properties.name = "External dirty"
	_write(_folder.path_join(first.files.map), NodeCodec.write(disk))
	controller.check_external_changes()
	check(context.active == first and first.display_name() == "Local name" and _has(context.diagnostics.all(), "EXTERNAL_CHANGE", "map"), "External detection commits pending Inspector input and preserves the local model with a located error")
	_application.request_project_manager()
	check(_application.unsaved_dialog.visible, "Closing an edited project asks for an unsaved decision")
	await _click_dialog(_application.unsaved_dialog, _application.unsaved_dialog.get_ok_button())
	check(not _application.project_manager.visible and context.active == first and context.is_project_dirty(), "A failed save does not continue closing or discard local edits")
	_application.request_project_manager()
	await _click_dialog(_application.unsaved_dialog, _application.unsaved_dialog.get_cancel_button())
	check(not _application.unsaved_dialog.visible and context.active == first, "Cancel keeps the project open")
	_application.request_revert()
	check(_application.revert_dialog.visible, "Revert asks before dropping unsaved changes")
	await _click_dialog(_application.revert_dialog, _application.revert_dialog.get_ok_button())
	check(context.active.display_name() == "External dirty" and not context.is_project_dirty() and not _has(context.diagnostics.all(), "EXTERNAL_CHANGE"), "Confirmed Revert replaces the model with the disk baseline")
	first = context.active
	disk = NodeCodec.encode(first.document.node("map"))
	disk.properties.erase("visible")
	_write(_folder.path_join(first.files.map), NodeCodec.write(disk))
	controller.revert()
	check(context.is_project_dirty() and _has(context.diagnostics.all(), "PROPERTY_DEFAULTED", "map") and _application.workspace.tree_panel.tree.get_root().get_custom_color(0) != SceneTreePanel.ERROR_COLOR, "Defaulted properties load dirty with a warning and no red tree node")
	check(controller.save() and not context.is_project_dirty() and not _has(context.diagnostics.all(), "PROPERTY_DEFAULTED"), "Saving normalization clears the warning and dirty state")
	var second := context.documents[1]
	context.activate(second)
	context.select("image")
	context.edit("Second", SceneOps.rename.bind("map", "Second edit"))
	context.activate(context.documents[0])
	check(context.selected_id() == "map" and not context.active.is_dirty() and second.selection == "image" and second.history.can_undo(), "Selection and undo history belong to individual documents")
	controller.delete_map(second)
	check(context.documents.size() == 1 and context.is_project_dirty(), "Deleting a map changes project membership")
	check(controller.save(), "Deletion is persisted through the project controller")
	context.edit("Discard", SceneOps.rename.bind("map", "Discarded"))
	_application.request_project_manager()
	var discard := _find_button(_application.unsaved_dialog, "Discard changes and continue")
	await _click_dialog(_application.unsaved_dialog, discard)
	check(_application.project_manager.visible and context.documents.is_empty(), "Discard closes and clears all editor sessions")
	_application.project_manager.open_project(_folder)
	await frames()
	check(context.active.display_name() == "External dirty" and context.documents.size() == 1, "Discard preserves the last saved disk version")

func _unreadable_projects() -> void:
	var workspace := _application.workspace
	var context := workspace.context
	var controller := workspace.project_controller
	var files := context.active.files.duplicate()
	var map_path := _folder.path_join(files.map)
	var grid_path := _folder.path_join(files.grid)
	var original_map := FileAccess.get_file_as_string(map_path)
	var original_grid := FileAccess.get_file_as_string(grid_path)
	var value := NodeCodec.encode(context.active.document.node("map"))
	value.properties.erase("visible")
	_write(map_path, NodeCodec.write(value))
	_write(grid_path, "{ broken grid")
	controller.revert()
	check(context.active.is_broken() and not _has(context.diagnostics.all(), "PROPERTY_DEFAULTED"), "A damaged scene opens as a text session without false default warnings")
	context.reveal(context.active.uid, "grid")
	await frames()
	check(workspace.viewport_workspace.script_panel.editor.text == "{ broken grid" and not workspace.inspector.name_edit.editable,
		"Broken source remains intact in Script and has no editable Inspector")
	check(not controller.save() and FileAccess.get_file_as_string(grid_path) == "{ broken grid", "Saving a damaged scene fails without touching its disk text")
	workspace.viewport_workspace.output_panel.clear_log()
	check(workspace.viewport_workspace.output_panel.output_label.get_parsed_text().contains("JSON_SYNTAX"), "Clearing activity logs preserves the current diagnostics")
	_write(map_path, original_map)
	_write(grid_path, original_grid)
	controller.revert()
	var manifest_path := _folder.path_join(ProjectStorage.MANIFEST)
	var manifest := FileAccess.get_file_as_string(manifest_path)
	_write(manifest_path, "{ broken manifest")
	controller.revert()
	check(context.documents.is_empty() and not controller.save() and FileAccess.get_file_as_string(manifest_path) == "{ broken manifest",
		"An invalid manifest cannot be replaced by an empty project save")
	_write(manifest_path, manifest)
	controller.revert()

func _source_and_layout() -> void:
	var workspace := _application.workspace
	var context := workspace.context
	var view := workspace.map_view
	var panel := workspace.viewport_workspace.script_panel
	context.reveal(context.active.uid, "terrain", 2)
	await frames()
	check(workspace.viewport_workspace.is_script_active() and panel.editor.text == NodeCodec.text(context.selected_node()) and panel.editor.get_caret_line() == 1 and panel.editor.editable, "Reveal binds the selected node and line to the retained Script panel")
	var dock := workspace.bottom_dock
	var state := [dock.current_index, dock.collapsed, dock.size.y]
	var source := panel.editor.text
	context.edit("Visible source", SceneOps.rename.bind("terrain", "Source synced"))
	check(panel.editor.text != source and panel.editor.text == NodeCodec.text(context.selected_node()), "Visible Script follows model edits")
	workspace.viewport_workspace.show_2d()
	source = panel.editor.text
	context.edit("Hidden source", SceneOps.rename.bind("terrain", "Hidden edit"))
	check(panel.editor.text == source and view.is_processing(), "Hidden Script retains its text while the canvas remains processing")
	workspace.viewport_workspace.show_script()
	await frames()
	check(panel.editor.text == NodeCodec.text(context.selected_node()) and state == [dock.current_index, dock.collapsed, dock.size.y], "Showing Script refreshes it without altering BottomDock state")
	root.size = Vector2i(960, 600)
	await frames()
	check(panel.size.x > 200 and panel.size.y > 80 and workspace.inspector.size.x > 100 and view == workspace.map_view, "A small-window Script resize retains usable panels and the same canvas instance")
	workspace.project_controller.delete_map(context.active)
	check(not workspace.viewport_workspace.is_script_active() and panel.editor.text.is_empty() and context.active == null, "Deleting the last document returns to 2D and clears source context")

func _document(name: String) -> SceneDocument:
	return SceneDocument.create(name, NodeTypes.spec(&"Basemap", "path").default, Vector2i(32, 24), Vector2.ZERO, Vector2(16, 0), 8.0, 2.0, 8, 6)

func _snapshot(document: SceneDocument) -> Dictionary:
	var result := {"uid": document.uid, "nodes": []}
	for id in document.ids(): result.nodes.append(NodeCodec.encode(document.node(id)))
	return result

func _row(item: TreeItem, id: String) -> TreeItem:
	if item == null: return null
	if item.get_metadata(0) == id: return item
	for child in item.get_children():
		var found := _row(child, id)
		if found != null: return found
	return null

func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text: return node
	for child in node.get_children(true):
		var found := _find_button(child, text)
		if found != null: return found
	return null

func _has(issues: Array[Diagnostic], code: String, id := "") -> bool:
	for issue in issues:
		if issue.code == code and (id.is_empty() or issue.node_id == id): return true
	return false

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _click_tree(tree: Tree, item: TreeItem) -> void:
	tree.scroll_to_item(item)
	await frames(2)
	var area := tree.get_item_area_rect(item)
	await _pointer(tree.get_global_transform_with_canvas() * Vector2(50, area.get_center().y), root)

func _click(control: Control) -> void:
	await _pointer(control.get_global_rect().get_center(), root)

func _click_dialog(dialog: Window, button: Button) -> void:
	await frames()
	if dialog.is_embedded():
		await _pointer(Vector2(dialog.position) + button.get_global_rect().get_center(), root)
	else:
		await _pointer(button.get_global_rect().get_center(), dialog)
	await frames()

func _pointer(point: Vector2, window: Window) -> void:
	if native:
		Input.warp_mouse(window.get_final_transform() * point)
		await frames(2)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	window.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		window.push_input(event, true)
	await frames(3)

func _key(code: Key, unicode := 0, primary := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = unicode
		event.pressed = pressed
		event.meta_pressed = primary and OS.get_name() == "macOS"
		event.ctrl_pressed = primary and OS.get_name() != "macOS"
		root.push_input(event, true)

func _name(text: String, submit := true) -> void:
	await _click(_application.workspace.inspector.name_edit)
	_key(KEY_A, 0, true)
	_key(KEY_BACKSPACE)
	for index in text.length(): _key(KEY_NONE, text.unicode_at(index))
	if submit: _key(KEY_ENTER)
	await frames()
