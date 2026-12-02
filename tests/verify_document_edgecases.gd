## Readonly geometry, inactive drafts, broken disk preservation and external conflicts.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _validation_entries(panel: ValidationPanel) -> Array[Diagnostic]:
	var entries: Array[Diagnostic] = []
	for group in panel.tree.get_root().get_children():
		for item in group.get_children(): entries.append(item.get_metadata(0))
	return entries

func _validation_click(f: UIFixture, issue: Diagnostic) -> void:
	var panel := f.workspace.viewport_workspace.validation_panel
	f.workspace.bottom_dock.set_current_index(f.workspace.bottom_dock.get_page_index(panel))
	await frames()
	for group in panel.tree.get_root().get_children():
		for item in group.get_children():
			if item.get_metadata(0) != issue: continue
			panel.tree.scroll_to_item(item)
			await frames()
			var rect := panel.tree.get_item_area_rect(item)
			await f.pointer(panel.tree.get_global_transform_with_canvas() * Vector2(30, rect.get_center().y))
			return
	check(false, "Validation contains located issue: " + issue.code)

func _stale_source(f: UIFixture) -> void:
	var id := f.add_node(&"rule")
	check(f.workspace.project_controller.save(), "Stale-node fixture saves its new node")
	var session := f.context.active
	var path: String = f.folder.path_join(session.files[id])
	f.context.undo()
	var selected := f.context.selected_id()
	var browser := f.workspace.fs_panel
	var item := f.find_row(browser.tree.get_root(), path)
	var parent := item.get_parent()
	while parent != null:
		parent.collapsed = false
		parent = parent.get_parent()
	await frames()
	browser.tree.scroll_to_item(item)
	await frames()
	var rect := browser.tree.get_item_area_rect(item)
	await f.pointer(browser.tree.get_global_transform_with_canvas() * Vector2(60, rect.get_center().y))
	check(not session.document.has(id) and browser.path_edit.text == path and f.context.selected_id() == selected,
		"A real FileSystem click on an undone saved node preserves selection without errors")
	var other := f.add_map("Reveal target")
	f.context.reveal(session.uid, "external_only")
	check(f.context.active == other and f.context.selected_id() == "map", "Absent diagnostic targets neither activate nor select")
	f.workspace.project_controller.delete_map(other)
	f.context.activate(session)

func _repair_and_validation(f: UIFixture) -> void:
	f.application.show_project_manager()
	f.folder = temp_dir("phase5_repair")
	f.application.project_manager.open_project(f.folder)
	var session := f.add_map("Repair source")
	var character := f.add_node(&"character")
	var object := f.add_node(&"object")
	var terrain := f.add_node(&"terrain", "ground_preset")
	f.edit_cells(terrain, [Vector2i(2, 2), Vector2i(3, 2)])
	check(f.workspace.project_controller.save(), "The complete repair fixture saves")
	var original_document := session.document
	var expected := f.snapshot(original_document)
	var original: Dictionary = session.disk_texts.duplicate()
	var old_files: Dictionary = session.files.duplicate()
	var image_source: String = original.image + " \n\t"
	f.write(f.folder.path_join(old_files.image), image_source)
	f.write(f.folder.path_join(old_files.grid), "{\n broken grid")
	var value := NodeCodec.encode(original_document.node(character))
	value.type = "unregistered"
	value.parent = "semantic"
	f.write(f.folder.path_join(old_files[character]), NodeCodec.write(value))
	value = NodeCodec.encode(original_document.node(object))
	value.parent = object
	f.write(f.folder.path_join(old_files[object]), NodeCodec.write(value))
	value = NodeCodec.encode(original_document.node(terrain))
	value.id = "mismatched_identity"
	f.write(f.folder.path_join(old_files[terrain]), NodeCodec.write(value))
	f.workspace.project_controller.revert()
	var broken := f.context.active
	var disk: Dictionary = broken.disk_texts.duplicate()
	var viewport := f.workspace.viewport_workspace
	var panel := viewport.script_panel
	var validation := viewport.validation_panel
	var output := viewport.output_panel
	check(broken.document == null and f.workspace.map_view.get_node("EmptyState/Content/Title").text == "Damaged scene", "Corrupt files produce a source-only session and a broken-canvas message")
	var misplaced := PackedStringArray()
	for fixed in NodeTypes.FIXED_NODES:
		var row := f.row(fixed.id)
		if fixed.id != "map" and row.get_parent().get_metadata(0) != fixed.parent: misplaced.append(fixed.id)
	for id in [character, object, terrain]:
		var parent: String = f.row(id).get_parent().get_metadata(0)
		if parent != ("semantic" if id == character else "map"): misplaced.append("%s parent=%s" % [id, parent])
	if f.row(terrain).get_custom_color(0) != SceneTreePanel.ERROR_COLOR: misplaced.append(terrain + " not red")
	check(misplaced.is_empty(), "Fixed rows retain positions and source hierarchy stays accessible; failing nodes: " + str(misplaced))
	var altered := PackedStringArray()
	for id in disk:
		await f.tree_click(id, MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
		if panel.editor.text != disk[id] or not panel.editor.editable or broken.document != null: altered.append(id)
	check(altered.is_empty(), "Every damaged-scene source is editable and byte-identical to disk; altered nodes: " + str(altered))
	var project_warning := Diagnostic.create("PROJECT_NOTE", "项目级警告")
	project_warning.severity = &"warning"
	f.context.diagnostics.set_channel("project", [project_warning])
	check(validation.visible_diagnostics().size() == output.visible_diagnostics().size() and _validation_entries(validation).size() == validation.visible_diagnostics().size(), "Grouped Validation and Output contain the same active-scene/project diagnostics")
	var issue: Diagnostic = f.context.diagnostics.for_node(broken.uid, "grid")[0]
	await _validation_click(f, issue)
	check(f.context.selected_id() == "grid" and viewport.is_script_active() and panel.editor.get_caret_line() == issue.line - 1, "Real Validation row input reveals the source node and one-based error line")
	await f.tree_click("map")
	await _validation_click(f, issue)
	check(f.context.selected_id() == "grid" and panel.editor.get_caret_line() == issue.line - 1, "Reselecting the same Validation row locates again after a tree selection")
	viewport.show_output()
	await f.click(output.get_node("Tools/Clear"))
	output.output_label.scroll_to_line(0)
	await frames()
	await f.pointer(output.output_label.global_position + Vector2(25, output.output_label.get_line_offset(1) + 6))
	check(f.context.selected_id() == "grid" and panel.editor.get_caret_line() == issue.line - 1 and validation.visible_diagnostics().size() == output.visible_diagnostics().size(), "Output navigation and clearing logs preserve the same located diagnostics")
	await f.click(output.get_node("Tools/Warning"))
	f.workspace.bottom_dock.set_current_index(f.workspace.bottom_dock.get_page_index(validation))
	await f.click(validation.get_node("Tools/Warning"))
	check(validation.visible_diagnostics().size() == output.visible_diagnostics().size() and not project_warning in validation.visible_diagnostics(), "Matching severity filters show matching diagnostic counts without clearing warnings")
	await f.click(validation.get_node("Tools/Warning"))
	viewport.show_output()
	await f.click(output.get_node("Tools/Warning"))
	await f.tree_click("grid", MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
	await f.type_text(panel.editor, original.grid)
	await f.click(panel.apply_button)
	check(broken.document == null and broken.disk_texts == disk and broken.drafts.has("grid") and output.is_visible_in_tree(), "A partial repair fails atomically and keeps every original source and draft")
	await f.tree_click("image", MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
	value = NodeCodec.encode(original_document.node("image"))
	value.properties.offset = [3.0, 4.0]
	await f.type_text(panel.editor, NodeCodec.write(value))
	await f.click(panel.discard_button)
	check(panel.editor.text == image_source and broken.disk_texts == disk and broken.drafts.has("grid"), "Discard restores a valid dependency's exact disk text and preserves another node's draft")
	await f.tree_click("grid", MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
	await f.click(panel.discard_button)
	check(panel.editor.text == disk.grid and broken.drafts.is_empty() and broken.document == null, "Discard of corrupt Grid restores its original broken text, without creating a replacement model")
	var manifest := FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST))
	check(not f.workspace.project_controller.save() and FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST)) == manifest, "Saving before complete repair preserves the manifest")
	for id in ["grid", character, object, terrain]:
		await f.tree_click(id, MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
		await f.type_text(panel.editor, original[id])
	await f.click(panel.apply_button)
	check(not broken.is_broken() and f.snapshot(broken.document) == expected and broken.is_dirty() and not broken.history.can_undo()
		and broken.drafts.is_empty() and f.workspace.map_view.texture != null, "Apply decodes all repair drafts together, restores exact data and starts an unsaved document with empty history")
	var missing_buttons := PackedStringArray()
	for id in broken.document.ids():
		if not broken.document.supports_visibility(id): continue
		var row := f.row(id)
		if row.get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON) < 0 or row.get_button_by_id(0, SceneTreePanel.SCRIPT_BUTTON) < 0: missing_buttons.append(id)
	check(missing_buttons.is_empty(), "Repair replaces source-only tree rows with visibility and Script buttons before diagnostic refresh: " + str(missing_buttons))
	check(not f.workspace.toolbar.tool_buttons.terrain_brush.disabled and viewport.terrain_panel.cards.ground_preset.button_pressed
		and f.row(terrain).get_parent().get_metadata(0) == "staticEntity", "Replacement refreshes tools/kind/parent: disabled=%s pressed=%s parent=%s" % [f.workspace.toolbar.tool_buttons.terrain_brush.disabled, viewport.terrain_panel.cards.ground_preset.button_pressed, f.row(terrain).get_parent().get_metadata(0)])
	await f.click(f.application.get_node("%SaveButton"))
	check(not f.context.is_project_dirty() and broken.files.grid != old_files.grid
		and FileAccess.get_file_as_string(f.folder.path_join(old_files.grid)) == disk.grid, "A repaired save references a new Grid file and retains the old corrupt revision")
	f.application.request_project_manager()
	f.application.project_manager.open_project(f.folder)
	check(f.snapshot(f.context.active.document) == expected, "Repair/save/close/reopen preserves complete calibration, visibility and cells")
	var direct := f.context.active
	var direct_old: String = direct.files.grid
	f.write(f.folder.path_join(direct_old), "{ repair by save")
	f.workspace.project_controller.revert()
	direct = f.context.active
	await f.tree_click("grid", MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
	await f.type_text(panel.editor, original.grid)
	await create_timer(0.4).timeout
	check(direct.is_broken() and f.context.diagnostics.for_scene(direct.uid).is_empty(), "Valid repair drafts clear debounce diagnostics before Apply")
	await f.click(panel.save_button)
	check(not direct.is_broken() and not direct.is_dirty() and direct.files.grid != direct_old
		and f.snapshot(direct.document) == expected, "Save applies a complete broken-scene repair and references a new file")
	# An inactive scene's diagnostics must not leak into Validation's current-scene view.
	var first := f.context.active
	var other := f.add_map("Inactive")
	var inactive := Diagnostic.create("INACTIVE", "另一场景诊断", "grid")
	inactive.scene_uid = other.uid
	f.context.diagnostics.set_channel("scene:" + other.uid, [inactive])
	f.context.activate(first)
	check(not inactive in validation.visible_diagnostics() and inactive in output.visible_diagnostics(), "Validation scopes diagnostics to the active scene while Output retains all scenes")
	f.workspace.project_controller.delete_map(other)
	check(f.workspace.project_controller.save(), "Removing the scope fixture clears its diagnostics and saves")
	var asset_path: String = f.folder.path_join(first.document.node("image").props.path)
	var asset := FileAccess.get_file_as_bytes(asset_path)
	DirAccess.remove_absolute(asset_path)
	f.workspace.project_controller.revert()
	viewport.show_2d()
	check(not f.context.active.is_broken() and f.has_issue("ASSET_MISSING", "image") and f.workspace.map_view.texture == null
		and f.workspace.map_view.has_grid() and f.workspace.map_view.get_node("EmptyState/Content/Title").text == "No basemap", "Missing assets retain a valid model and Grid with a located diagnostic and no-basemap state")
	var file := FileAccess.open(asset_path, FileAccess.WRITE)
	file.store_buffer(asset)
	file.close()
	f.workspace.project_controller.revert()
	check(f.workspace.map_view.texture != null and not f.has_issue("ASSET_MISSING"), "Restoring an asset and Revert clears the no-basemap state")
	manifest = FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST))
	f.write(f.folder.path_join(ProjectStorage.MANIFEST), "{ corrupt manifest")
	f.workspace.project_controller.revert()
	check(f.context.documents.is_empty() and validation.visible_diagnostics().size() == output.visible_diagnostics().size()
		and validation.tree.get_root().get_first_child().get_text(0) == "Project", "A corrupt manifest leaves no documents and visible project diagnostics")
	check(not f.workspace.project_controller.save() and f.workspace.status_bar.msg_lbl.text.contains("manifest"), "A corrupt manifest blocks saving with a specific notice")
	file = FileAccess.open(f.folder.path_join(ProjectStorage.MANIFEST), FileAccess.WRITE)
	file.store_buffer(manifest)
	file.close()
	f.workspace.project_controller.revert()
	check(f.snapshot(f.context.active.document) == expected and validation.visible_diagnostics().is_empty(), "Repairing the disk manifest and Revert restores the project and clears errors")
	var failed_sizes := PackedStringArray()
	for size in [Vector2i(1440, 900), Vector2i(960, 640)]:
		root.size = size
		await frames()
		if not viewport.get_global_rect().grow(1).encloses(validation.get_global_rect()): failed_sizes.append(str(size))
	check(failed_sizes.is_empty(), "Validation stays in the independent bottom dock; failing sizes: " + str(failed_sizes))
	f.write(f.folder.path_join(f.context.active.files.grid), "{ broken again")
	f.workspace.project_controller.revert()
	broken = f.context.active
	await f.tree_click("grid", MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
	await f.type_text(panel.editor, "{ pending broken draft")
	issue = f.context.diagnostics.for_node(broken.uid, "grid")[0]
	f.context.diagnostics.set_channel("draft:" + broken.uid, [issue])
	await f.tree_click("map", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(f.workspace.tree_panel.context_menu, 0)
	check(f.workspace.delete_map_dialog.visible, "Broken-map context input opens deletion confirmation: menu visible=%s documents=%d" % [f.workspace.tree_panel.context_menu.visible, f.context.documents.size()])
	await f.dialog_click(f.workspace.delete_map_dialog, f.workspace.delete_map_dialog.get_ok_button())
	await create_timer(0.4).timeout
	check(f.context.documents.is_empty() and f.context.diagnostics.for_scene(broken.uid).is_empty() and not viewport.is_script_active(), "Deleting a broken scene clears lifecycle state: documents=%d diagnostics=%d script=%s" % [f.context.documents.size(), f.context.diagnostics.for_scene(broken.uid).size(), viewport.is_script_active()])
	check(f.workspace.project_controller.save() and ProjectStorage.load_project(f.folder).scenes.is_empty(), "Explicit deletion allows saving the remaining empty project")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var character := f.add_node(&"character")
	var first := f.context.active
	check(f.workspace.project_controller.save(), "The edgecase baseline saves")
	var image := NodeCodec.encode(first.document.node("image"))
	image.properties.size = [999, 999]
	first.drafts.set_text("image", NodeCodec.write(image), NodeCodec.text(first.document.node("image")))
	check(not f.context.apply_drafts(first).is_empty() and first.document.node("image").props.size == Vector2i(320, 240) and f.has_issue("READONLY_PROPERTY"), "Readonly image geometry is rejected without replacing the valid model")
	first.drafts.clear()
	f.context.validate_drafts(first)
	var second := f.add_map("Second")
	check(f.workspace.project_controller.save(), "The two-document baseline saves")
	var grid := NodeCodec.encode(first.document.node("grid"))
	grid.properties.visible = false
	first.drafts.set_text("grid", NodeCodec.write(grid), NodeCodec.text(first.document.node("grid")))
	check(f.workspace.project_controller.save() and not f.context.is_project_dirty(), "Saving applies an inactive document's draft")
	f.context.activate(first)
	check(not f.workspace.map_view.show_grid and not f.context.is_project_dirty(), "Camera restoration cannot overwrite a saved node's visibility")
	f.workspace.project_controller.save()
	var character_path := f.folder.path_join(first.files[character])
	var original_character := FileAccess.get_file_as_string(character_path)
	var original_image := FileAccess.get_file_as_string(f.folder.path_join(first.files.image))
	var value := NodeCodec.encode(first.document.node(character))
	value.type = "unknown"
	f.write(character_path, NodeCodec.write(value))
	f.workspace.project_controller.revert()
	var broken := f.context.active
	check(broken.is_broken() and broken.disk_texts.has(character) and broken.disk_texts.image == original_image and f.has_issue("NODE_TYPE", character), "Unknown types retain the whole scene's original text and located diagnostics")
	var manifest := FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST))
	check(not f.workspace.project_controller.save() and FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST)) == manifest, "Broken nodes cannot silently disappear from a project save")
	f.context.reveal(broken.uid, character)
	await frames()
	check(f.workspace.viewport_workspace.script_panel.editor.text == broken.disk_texts[character] and f.workspace.viewport_workspace.script_panel.editor.editable, "Broken disk source is visible and editable without inventing a model")
	f.write(character_path, original_character)
	f.workspace.project_controller.revert()
	first = f.context.active
	var grid_path := f.folder.path_join(first.files.grid)
	var original_grid := FileAccess.get_file_as_string(grid_path)
	f.write(grid_path, "{ external broken grid")
	f.workspace.project_controller.check_external_changes()
	check(f.context.active.is_broken() and f.context.active.disk_texts.grid == "{ external broken grid" and f.context.active.disk_texts.image == original_image, "A clean external reload preserves corrupt Grid text and valid image calibration")
	f.write(grid_path, original_grid)
	f.workspace.project_controller.revert()
	first = f.context.active
	f.context.edit("Local", SceneOps.rename.bind("map", "Local name"))
	var counters := {"log": 0, "output": 0}
	f.context.log_message.connect(func(_message: String, _severity: StringName) -> void: counters.log += 1)
	f.context.output_requested.connect(func() -> void: counters.output += 1)
	value = NodeCodec.encode(first.document.node("grid"))
	value.properties.visible = true
	f.write(grid_path, NodeCodec.write(value))
	f.workspace.project_controller.check_external_changes()
	f.workspace.project_controller.check_external_changes()
	check(first.display_name() == "Local name" and f.has_issue("EXTERNAL_CHANGE", "grid") and counters.log == 1 and counters.output == 1, "The same external fingerprint reports once while preserving local edits")
	value.properties.cell_m = 11.0
	f.write(grid_path, NodeCodec.write(value))
	f.workspace.project_controller.check_external_changes()
	check(counters.log == 2 and counters.output == 2, "A new disk fingerprint produces one new report")
	f.context.undo()
	f.workspace.project_controller.check_external_changes()
	check(f.context.active != first and f.context.active.document.node("grid").props.cell_m == 11.0, "Undoing local edits permits automatic reload even after a prior conflict report")
	first = f.context.active
	f.workspace.viewport_workspace.show_2d()
	await frames()
	await f.move(f.cell_point(f.workspace.map_view, Vector2i(4, 5)))
	f.context.notice.emit("保留消息")
	f.context.edit("Edit", SceneOps.rename.bind("map", "Another local"))
	check(f.workspace.status_bar.pos_lbl.text == "(4,5)" and f.workspace.status_bar.msg_lbl.text == "保留消息", "Document edits preserve status hover and the current notice")
	var channels := f.context.diagnostics.all()
	check(not f.workspace.project_controller.create_map(SceneDocument.create("Failed", NodeTypes.spec(&"Basemap", "path").default,
		Vector2i(320, 240), Vector2.ZERO, Vector2(100, 0), 100.0, 10.0, 32, 24), f.image_path + ".missing") and f.context.diagnostics.all() == channels, "Import failures log a notice without becoming persistent project diagnostics")
	f.workspace.project_controller.revert()
	grid_path = f.folder.path_join(f.context.active.files.grid)
	f.write(grid_path, "{ broken")
	f.workspace.project_controller.revert()
	broken = f.context.active
	f.workspace.project_controller.delete_map(broken)
	check(f.context.diagnostics.for_scene(broken.uid).is_empty() and f.context.documents.size() == 1, "Deleting a broken document removes its scene diagnostics")
	await _stale_source(f)
	await _repair_and_validation(f)
	await f.finish("Document edgecases")
