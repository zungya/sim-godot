## Source transactions and project persistence through the real application.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var event := f.add_node(&"rule")
	var id := f.add_node(&"terrain", "wall_preset")
	f.edit_cells(id, [Vector2i(2, 2), Vector2i(3, 2)])
	f.context.edit("Reference", func(tx: SceneTransaction) -> void: tx.set_value(event, "when", [{"type": "destroyed", "target": id}]))
	check(f.workspace.project_controller.save() and f.context.active.files.size() == NodeTypes.FIXED_NODES.size() + 2 and f.workspace.fs_panel.tree.get_root().get_child_count() >= 3, "Saving creates individual node files, portable assets and a refreshed FileSystem")
	var panel := f.workspace.viewport_workspace.script_panel
	f.context.reveal(f.context.active.uid, id)
	await frames()
	var value := NodeCodec.encode(f.context.selected_node())
	value.properties.name = "Text wall"
	value.properties.opacity = 0.4
	await f.type_text(panel.editor, NodeCodec.write(value))
	await f.click(panel.apply_button)
	check(f.context.selected_node().props.name == "Text wall" and f.workspace.inspector.row_for("opacity").number.value == 40.0, "Applying valid source updates the generic Inspector")
	var expected := f.snapshot(f.context.active.document)
	check(f.workspace.project_controller.save(), "Applied source saves")
	f.workspace.viewport_workspace.show_2d()
	f.context.select("map")
	var files := f.workspace.fs_panel
	var path: String = f.folder.path_join(f.context.active.files[id])
	await f.type_text(files.filter_edit, path.get_file())
	var row := f.find_row(files.tree.get_root(), path)
	files.tree.scroll_to_item(row)
	await frames()
	var area := files.tree.get_item_area_rect(row)
	await f.pointer(files.tree.get_global_transform_with_canvas() * Vector2(60, area.get_center().y))
	check(f.context.selected_id() == id and f.workspace.viewport_workspace.is_script_active() and panel.path_label.text == path
		and f.workspace.left_dock.resource_hint.text.contains(path), "A real FileSystem node-file selection reveals the saved node and resource path")
	await f.type_text(files.filter_edit, "")
	var manifest := FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST))
	await f.type_text(panel.editor, "{\n invalid json")
	await create_timer(0.4).timeout
	check(f.has_issue("JSON_SYNTAX", id) and not f.workspace.project_controller.save()
		and FileAccess.get_file_as_bytes(f.folder.path_join(ProjectStorage.MANIFEST)) == manifest, "Invalid drafts block saving and preserve the manifest")
	check(f.workspace.viewport_workspace.output_panel.is_visible_in_tree() and f.workspace.viewport_workspace.is_script_active(), "A save failure displays Output alongside Script")
	await f.click(panel.discard_button)
	check(not f.context.is_project_dirty(), "Discarding a bad draft returns to the saved baseline")
	f.context.reveal(f.context.active.uid, event)
	await frames()
	value = NodeCodec.encode(f.context.selected_node())
	value.properties.when[0].target = "missing"
	await f.type_text(panel.editor, NodeCodec.write(value))
	await f.click(panel.apply_button)
	check(f.has_issue("NODE_REFERENCE", event) and f.context.selected_node().props.when[0].target == id, "Bad rule references are rejected without partial application")
	await f.click(panel.discard_button)
	# Two nodes' related drafts apply as one transaction.
	var session := f.context.active
	var image := NodeCodec.encode(session.document.node("image"))
	image.properties.real_length_m = session.document.node("image").props.real_length_m * 0.5
	var grid := NodeCodec.encode(session.document.node("grid"))
	grid.properties.cell_m = 5.0
	session.drafts.set_text("image", NodeCodec.write(image), NodeCodec.text(session.document.node("image")))
	session.drafts.set_text("grid", NodeCodec.write(grid), NodeCodec.text(session.document.node("grid")))
	var state := session.history.state_id()
	f.context.select("grid")
	f.workspace.script_controller.apply()
	check(session.drafts.is_empty() and session.history.state_id() > state and is_equal_approx(session.document.cell_px(), 10.0), "Related drafts apply together with one history entry")
	f.context.undo()
	check(f.snapshot(session.document) == expected, "One undo restores both related nodes")
	f.context.redo()
	check(f.workspace.project_controller.save(), "The related transaction persists")
	expected = f.snapshot(session.document)
	f.application.request_project_manager()
	f.application.project_manager.open_project(f.folder)
	await frames()
	check(f.snapshot(f.context.active.document) == expected and f.workspace.map_view.texture != null and not f.context.is_project_dirty(), "Save/close/reopen deeply preserves terrain, references and calibration")
	f.context.reveal(f.context.active.uid, id)
	await f.type_text(panel.editor, "{ bad")
	f.application.request_project_manager()
	check(f.application.unsaved_dialog.visible, "A source-only draft participates in the unsaved close decision")
	await f.dialog_click(f.application.unsaved_dialog, f.application.unsaved_dialog.get_cancel_button())
	check(f.context.active.drafts.has(id) and not f.application.project_manager.visible, "Cancel preserves the pending source")
	await f.click(panel.discard_button)
	await f.finish("Scene documents")
