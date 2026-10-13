## Source binding, native text operations, retained canvas and independent bottom dock.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var id := f.add_node(&"terrain", "wall_preset")
	f.edit_cells(id, [Vector2i(3, 3)])
	await frames()
	var viewport := f.workspace.viewport_workspace
	var panel := viewport.script_panel
	var view := f.workspace.map_view
	var texture := view.texture
	view.zoom_step(1.3)
	var camera := view.capture_view()
	var dock := f.workspace.bottom_dock
	dock.set_current_index(1)
	var bottom := [dock.current_index, dock.collapsed, dock.size.y]
	f.context.set_tool(&"terrain_brush")
	var point := f.cell_point(view, Vector2i(6, 6))
	await f.move(point)
	f.mouse_button(point, true)
	await f.move(f.cell_point(view, Vector2i(8, 6)), root, Vector2.ZERO, true)
	var original_node := f.context.selected_node()
	viewport.show_script()
	f.mouse_button(point, false)
	check(not view.terrain_tool.active and f.context.selected_node() == original_node, "Entering Script cancels an unfinished canvas preview without committing it")
	await f.tree_click(id, MOUSE_BUTTON_LEFT, SceneTreePanel.SCRIPT_BUTTON)
	check(viewport.is_script_active() and panel.editor.text == NodeCodec.text(f.context.selected_node()), "A real tree text-button click reveals the selected node")
	f.context.reveal(f.context.active.uid, id, 3)
	await frames()
	check(viewport.is_script_active() and panel.editor.editable and panel.editor.text == NodeCodec.text(f.context.selected_node()) and panel.editor.get_caret_line() == 2, "Reveal binds canonical text and source line to the retained editable panel")
	check(view.is_processing() and view.texture == texture and view.cam == camera.cam and bottom == [dock.current_index, dock.collapsed, dock.size.y], "Script retains canvas processing, camera and texture without changing BottomDock")
	var edited := {"count": 0}
	panel.text_edited.connect(func(_text: String) -> void: edited.count += 1)
	panel.set_document("example", panel.editor.text)
	check(edited.count == 0 and panel.editor.get_caret_line() == 2, "Unchanged programmatic source binding preserves the caret and emits no edits")
	var text := NodeCodec.encode(f.context.selected_node())
	text.properties.name = "Draft terrain"
	await f.type_text(panel.editor, NodeCodec.write(text))
	check(f.context.active.drafts.has(id) and panel.editor.text.contains("Draft terrain") and not panel.apply_button.disabled, "Real CodeEdit input creates a draft and enables Apply")
	await create_timer(0.4).timeout
	check(f.context.diagnostics.for_node(f.context.active.uid, id).is_empty() and dock.current_index == bottom[0], "Debounced valid input does not switch the bottom page")
	await f.click(panel.apply_button)
	check(f.context.selected_node().props.name == "Draft terrain" and f.workspace.inspector.name_edit.text == "Draft terrain", "Apply refreshes model, tree and Inspector")
	f.context.undo()
	check(f.context.selected_node().props.name == "terrain" and panel.editor.text == NodeCodec.text(f.context.selected_node()), "Undo keeps visible Script and model synchronized")
	f.context.redo()
	viewport.show_2d()
	await f.click(f.workspace.inspector.get_node("ObjectRow/Script"))
	check(viewport.is_script_active() and panel.editor.text == NodeCodec.text(f.context.selected_node()), "The Inspector text button uses the same source reveal path")
	text.properties.name = "Conflict draft"
	await f.type_text(panel.editor, NodeCodec.write(text))
	var pending := panel.editor.text
	await f.type_text(f.workspace.inspector.name_edit, "Inspector change", true)
	check(f.has_issue("SOURCE_CONFLICT", id) and panel.editor.text == pending and f.context.selected_node().props.name == "Inspector change", "Concurrent Inspector edits preserve the draft and expose a source conflict")
	await f.click(panel.apply_button)
	check(f.context.active.drafts.has(id) and f.context.selected_node().props.name == "Inspector change" and viewport.output_panel.is_visible_in_tree(), "Applying a conflicting draft keeps both versions and displays Output")
	await f.click(panel.discard_button)
	f.context.undo()
	var grid_visible := view.show_grid
	var coords := view.show_coords
	var zoom := view.zoom
	panel.editor.release_focus()
	for code in [KEY_G, KEY_C, KEY_HOME]: f.key(code)
	check(view.show_grid == grid_visible and view.show_coords == coords and view.zoom == zoom, "Hidden canvas ignores G, C and Home even without text focus")
	await f.type_text(panel.editor, "{\n bad source")
	await create_timer(0.4).timeout
	check(f.has_issue("JSON_SYNTAX", id) and f.row(id).get_custom_color(0) == SceneTreePanel.ERROR_COLOR and f.context.selected_node().props.name == "Draft terrain", "Bad text retains a valid model and marks its row with a located error")
	var diagnostic := f.context.diagnostics.for_node(f.context.active.uid, id)[0]
	f.context.reveal(diagnostic.scene_uid, diagnostic.node_id, diagnostic.line)
	check(panel.editor.get_caret_line() == diagnostic.line - 1, "Diagnostic reveal positions the source caret")
	var output := viewport.output_panel
	output.clear_log()
	check(output.output_label.get_parsed_text().contains("JSON_SYNTAX"), "Clearing activity retains current errors")
	await f.click(output.get_node("Tools/Error"))
	check(not output.output_label.get_parsed_text().contains("JSON_SYNTAX") and f.has_issue("JSON_SYNTAX", id), "The error filter hides presentation while retaining the diagnostic")
	await f.click(output.get_node("Tools/Error"))
	check(output.output_label.get_parsed_text().contains("JSON_SYNTAX"), "Restoring the error filter shows the retained issue")
	f.context.select("map")
	viewport.show_2d()
	viewport.show_output()
	await frames()
	var label := output.output_label
	await f.pointer(label.global_position + Vector2(25, label.get_line_offset(1) + 6))
	check(f.context.selected_id() == id and viewport.is_script_active() and panel.editor.get_caret_line() == diagnostic.line - 1, "Clicking an Output diagnostic reveals its node and source line")
	await f.click(panel.discard_button)
	check(not f.context.active.drafts.has(id) and not f.has_issue("JSON_SYNTAX") and panel.editor.text == NodeCodec.text(f.context.selected_node()), "Discard restores current canonical text and clears draft diagnostics")
	viewport.show_2d()
	var retained_source := panel.editor.text
	f.context.edit("Hidden text", SceneOps.rename.bind(id, "Canvas edit"))
	check(panel.editor.text == retained_source, "Editing with Script hidden does not generate or replace source")
	viewport.show_script()
	var center := view.canvas_to_world(view.capture_view().canvas_size * 0.5)
	var old_size := view.size
	root.size = Vector2i(960, 640)
	await frames()
	check(panel.editor.text == NodeCodec.text(f.context.selected_node()) and panel.editor.size.y > 80 and view.texture == texture, "Showing and resizing Script refreshes text while retaining the canvas resource")
	check(view.size != old_size and view.canvas_to_world(view.capture_view().canvas_size * 0.5).is_equal_approx(center), "The hidden canvas resizes in Script while retaining the world point at its manual view center")
	viewport.show_2d()
	check(view == f.workspace.map_view and view.texture == texture and root.gui_get_focus_owner() != panel.editor, "Returning to 2D keeps the same canvas and releases source focus")
	f.application.show_project_manager()
	check(not viewport.is_script_active() and panel.editor.text.is_empty() and view.document == null, "Project close returns to 2D and clears source context")
	await f.finish("Node document UI")
