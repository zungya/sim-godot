## Readonly geometry, inactive drafts, broken disk preservation and external conflicts.
extends VerifySuite

func _init() -> void: call_deferred("_run")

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
	check(f.workspace.viewport_workspace.script_panel.editor.text == broken.disk_texts[character] and not f.workspace.viewport_workspace.script_panel.editor.editable, "Broken disk source is visible read-only during phase 4")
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
	await f.finish("Document edgecases")
