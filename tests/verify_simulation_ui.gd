extends VerifySuite

var _logs: Array[String] = []
func _init() -> void: call_deferred("_run")

func _tab(f: UIFixture, index: int) -> void:
	var tabs: TabBar = f.workspace.inspector_dock.get_node("Strip/HBox/Tabs")
	await f.pointer(tabs.get_global_rect().position + tabs.get_tab_rect(index).get_center())

func _wait_input(f: UIFixture) -> void:
	var started := Time.get_ticks_msec()
	while f.context.simulation.current_actor().is_empty() and Time.get_ticks_msec() - started < 3000: await frames(1)
	check(not f.context.simulation.current_actor().is_empty(), "Realtime execution stops at the next directInput request")
	await frames(3)

func _baseline(f: UIFixture) -> Array:
	var session := f.context.active
	return [f.snapshot(session.document), session.history.state_id(), session.saved_state, session.files.duplicate(), session.disk_texts.duplicate(), ProjectStorage.fingerprint(f.folder)]

func _other_map_state(f: UIFixture, session: DocumentSession) -> Array:
	var drafts: Array = []
	for id in session.drafts.ids(): drafts.append([id, session.drafts.text(id), session.drafts.base(id)])
	return [f.snapshot(session.document), session.history.state_id(), session.saved_state, session.is_dirty(), drafts, f.context.diagnostics.for_scene(session.uid), session.files.duplicate(), session.disk_texts.duplicate(), ProjectStorage.fingerprint(f.folder)]

func _draft_scope(f: UIFixture, first: DocumentSession, second: DocumentSession, actor: String) -> void:
	var c := f.context
	var base := NodeCodec.text(second.document.node("map"))
	var source := NodeCodec.encode(second.document.node("map"))
	source.properties.name = "另一张地图的冲突草稿"
	second.drafts.set_text("map", NodeCodec.write(source), base)
	c.edit_in(second, "Concurrent map edit", SceneOps.rename.bind("map", "另一张地图的模型"))
	second.drafts.set_text("grid", "{bad", NodeCodec.text(second.document.node("grid")))
	source = NodeCodec.encode(second.document.node("dynamicEntity"))
	source.properties.name = "另一张地图的合法草稿"
	second.drafts.set_text("dynamicEntity", NodeCodec.write(source), NodeCodec.text(second.document.node("dynamicEntity")))
	c.validate_drafts(second)
	check(c.diagnostics.for_scene(second.uid).any(func(issue: Diagnostic) -> bool: return issue.code == "SOURCE_CONFLICT"), "Other map fixture includes a real source conflict as well as malformed and valid drafts")
	var before := _other_map_state(f, second)
	source = NodeCodec.encode(first.document.node(actor))
	source.properties.name = "当前地图的合法草稿"
	first.drafts.set_text(actor, NodeCodec.write(source), NodeCodec.text(first.document.node(actor)))
	await f.click(f.workspace.menu_bar.run_button)
	check(c.simulation != null and first.drafts.is_empty() and c.simulation.kernel.properties(actor).name == source.properties.name and _other_map_state(f, second) == before, "Run applies only the current map draft; another map's malformed, conflicting and valid drafts remain untouched")
	await f.click(f.workspace.menu_bar.stop_button)
	check(c.simulation == null and _other_map_state(f, second) == before, "End preserves the other map's draft text, conflict diagnostics, dirty marker, model, history and disk")
	second.drafts.clear()
	c.validate_drafts(second)

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var w := f.workspace
	var c := f.context
	c.log_message.connect(func(message: String, _severity: StringName) -> void: _logs.append(message))
	await f.click(w.menu_bar.run_button)
	check(c.simulation == null and w.status_bar.msg_lbl.text.contains("无法运行") and _logs.back().contains("未损坏") and w.bottom_dock.get_page(w.bottom_dock.current_index) == w.viewport_workspace.output_panel, "No-map Run reports validation failure in status and Output")
	var first := f.add_map()
	var second := f.add_map("second")
	c.activate(first)
	var a := f.add_node(&"character")
	c.edit("Actor A", func(tx: SceneTransaction) -> void:
		tx.set_value(a, "position", Vector2i(10, 10))
		tx.set_value(a, "quota", 2)
		tx.set_value(a, "actions", [{"name": "up", "quota": 2}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 4}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}, {"name": "destroy"}, {"name": "jump"}]))
	var b := f.add_node(&"character")
	c.edit("Actor B", func(tx: SceneTransaction) -> void:
		tx.set_value(b, "position", Vector2i(14, 10))
		tx.set_value(b, "actions", [{"name": "wait", "quota": 4}]))
	check(w.project_controller.save(), "Save a real baseline before simulation")
	await _draft_scope(f, first, second, a)
	var issue := Diagnostic.create("SIMULATION_FIXTURE", "场景错误示例")
	issue.scene_uid = first.uid
	c.diagnostics.set_channel("simulation_fixture", [issue])
	await f.click(w.menu_bar.run_button)
	check(c.simulation == null and w.status_bar.msg_lbl.text.contains("场景错误示例"), "Scene error diagnostics reject Run")
	c.diagnostics.set_channel("simulation_fixture", [])
	# A failed draft never starts a runtime or discards the source.
	var canonical := NodeCodec.text(first.document.node(a))
	first.drafts.set_text(a, "{bad", canonical)
	await f.click(w.menu_bar.run_button)
	check(c.simulation == null and first.drafts.has(a) and w.status_bar.msg_lbl.text.contains("无法运行") and _logs.back().contains("无法运行"), "Malformed draft rejects Run, retaining source and reporting failure")
	first.drafts.clear()
	c.validate_drafts(first)
	# Start from an unsaved, valid draft and commit pending Inspector input before export.
	var source := NodeCodec.encode(first.document.node(a))
	source.properties.name = "未保存角色" + "长".repeat(250)
	first.drafts.set_text(a, NodeCodec.write(source), canonical)
	c.select(a)
	w.inspector_dock.set_current_index(1)
	w.actions.trigger(&"view.focus_mode")
	var view := w.map_view
	var state := view.capture_view()
	state.zoom = 4.0
	state.fit = false
	state.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(10.5, 10.5) * first.document.cell_px() * state.zoom
	view.restore_view(state)
	var canvas := view
	var texture := view.texture
	var run_menu := w.menu_bar.run_menu
	run_menu.position = Vector2i(350, 150)
	run_menu.reset_size()
	run_menu.popup()
	await f.menu_pick(run_menu, 0)
	check(c.simulation != null and first.drafts.is_empty() and c.simulation.kernel.properties(a).name == source.properties.name and first.is_dirty(), "Run menu applies a valid unsaved draft and exports the current in-memory scene")
	var baseline := _baseline(f)
	var initial_actor := first.document.node(a)
	check(w.inspector_dock.visible and w.inspector_dock.get_page_count() == 3 and w.inspector_dock.current_index == 2 and c.selected_id() == a and c.simulation.current_actor() == a, "Runtime tab appears in front and first priority actor is selected")
	var panel := w.simulation_panel
	check(panel.actor_label.text.contains("未保存角色") and panel.actor_label.text.contains("红方") and panel.actor_label.text.contains("Quota 2") and panel.carried_label.text.contains("无") and panel.result_label.text.contains("—") and panel.action_button("right").text.contains("2 tick"), "Runtime tab shows actor, faction, quota, carried items, result and exact action duration")
	for action in ["pick", "destroy", "jump"]:
		check(panel.action_button(action).visible and panel.action_button(action).disabled and not panel.action_button(action).tooltip_text.is_empty(), "Interaction without a target is disabled with an explanation: " + action)
	check(w.menu_bar.run_button.disabled and not w.menu_bar.pause_button.disabled and not w.menu_bar.stop_button.disabled and run_menu.is_item_disabled(0) and not run_menu.is_item_disabled(1), "Run menu and top-right buttons share enabled state")
	await frames(12)
	check(c.simulation.kernel.time == 0, "Waiting for input freezes time")
	await f.click(panel.action_button("right"))
	check(c.simulation.current_actor() == b and c.selected_id() == b and c.simulation.kernel.properties(a).position == Vector2i(10, 10), "One click submits only an intention, then asks the next priority actor")
	await f.click(panel.action_button("wait"))
	await _tab(f, 0)
	await _wait_input(f)
	check(c.simulation.current_actor() == a and w.inspector_dock.current_index == 2 and c.selected_id() == a and c.simulation.kernel.time == 120 and c.simulation.kernel.properties(a).position == Vector2i(11, 10) and c.simulation.kernel.properties(a).facing == "right" and panel.result_label.text.contains("移动完成"), "Completion moves and turns at tick 2, requests again and brings Runtime back from Inspector")
	check(view.scene.marker_at(Vector2i(11, 10), a).facing == "right" and view.scene.marker_at(Vector2i(10, 10), a).is_empty() and view.scene.vision_cells() == c.simulation.kernel.vision_cells(a), "Canvas markers and selected FOV read completed runtime state")
	if f.native:
		await frames(3)
		var image := root.get_texture().get_image()
		var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(11, 10))))
		check(absf(pixel.r - 0.9) < 0.03 and absf(pixel.g - 0.3) < 0.03, "Native canvas draws the person at its runtime position: " + str(pixel))
		var lit := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(13, 10))))
		var shadow := image.get_pixelv(Vector2i(root.get_final_transform() * f.cell_point(view, Vector2i(11, 8))))
		var expected := Color("718db4").blend(Color(0.9, 0.3, 0.3, MapScene.VISION_FILL_ALPHA))
		check(absf(lit.r - expected.r) < 0.03 and absf(lit.g - expected.g) < 0.03 and absf(shadow.r - Color("718db4").r) < 0.03, "Native vision fill follows runtime facing, clearing the old cone")
	await f.click(w.menu_bar.pause_button)
	var time := c.simulation.kernel.time
	check(c.simulation.paused and not w.menu_bar.run_button.disabled and w.menu_bar.pause_button.disabled and panel.action_button("right").disabled and w.status_bar.msg_lbl.text.contains("已暂停"), "Pause shares action state, freezes inputs and updates status")
	await f.click(panel.action_button("right"))
	await frames(15)
	check(c.simulation.kernel.time == time and not c.submit_simulation_action("right"), "Paused time and disabled button/programmatic input remain blocked")
	await _locks(f, second, baseline)
	for size in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = size
		await frames()
		check(panel.size.x > 150 and panel.get_node("Scroll").size.y > 100 and panel.size.y <= w.inspector_dock.size.y and view == canvas and view.texture == texture and view.is_processing(), "Runtime resize retains usable dock and persistent canvas/texture")
	run_menu.position = Vector2i(350, 150)
	run_menu.reset_size()
	run_menu.popup()
	await f.menu_pick(run_menu, 0)
	check(not c.simulation.paused and not panel.action_button("right").disabled, "Run menu resumes the same paused runtime")
	await f.click(panel.action_button("right"))
	check(c.simulation.current_actor().is_empty(), "Resumed input starts an executing action")
	await f.click(w.menu_bar.stop_button)
	check(c.simulation == null and w.inspector_dock.get_page_count() == 2 and w.inspector_dock.current_index == 1 and view.scene.marker_at(Vector2i(10, 10), a).facing == "up" and is_same(initial_actor, first.document.node(a)) and _baseline(f) == baseline, "End restores the previous right tab and editor scene without touching model, history or files")
	await _transitions(f, first, second)
	await _controllers(f)
	await f.finish("Simulation UI")

func _locks(f: UIFixture, second: DocumentSession, baseline: Array) -> void:
	var c := f.context
	var w := f.workspace
	for action in [&"map.new", &"map.delete", &"grid.resize", &"node.delete", &"edit.undo", &"edit.redo", &"script.apply", &"script.discard", &"project.revert", &"tool.move", &"tool.terrain_brush", &"view.toggle_grid", &"view.focus_mode"]:
		check(not w.actions.is_enabled(action) and not w.actions.trigger(action), "Mutating action is disabled: " + String(action))
	check(w.actions.is_enabled(&"project.save") and w.actions.is_enabled(&"scene.export") and w.actions.is_enabled(&"tool.select") and w.actions.is_enabled(&"view.zoom_in"), "Save, export, selection and navigation remain usable")
	await _tab(f, 0)
	var inspector := w.inspector
	check(not inspector.name_edit.editable and not inspector.row_for("position").cell_x.editable and inspector.row_for("faction").options.disabled and inspector.row_for("actions").actions_editor.add_button.disabled, "Inspector displays initial properties with all editing controls disabled")
	check(inspector.row_for("position").cell_x.text == "10" and inspector.row_for("visible").check_box.button_pressed, "Read-only Inspector continues displaying the original position and visibility")
	await f.type_text(inspector.name_edit, "should not change", true)
	await f.tree_click("dynamicEntity", MOUSE_BUTTON_RIGHT)
	check(not w.tree_panel.context_menu.visible and f.row("character").is_button_disabled(0, f.row("character").get_button_by_id(0, SceneTreePanel.VISIBILITY_BUTTON)), "Tree creation menu and visibility edits are unavailable")
	c.select("character")
	w.viewport_workspace.show_script()
	await frames()
	check(not w.viewport_workspace.script_panel.editor.editable and w.viewport_workspace.script_panel.apply_button.disabled and w.viewport_workspace.script_panel.discard_button.disabled and w.viewport_workspace.script_panel.reload_button.disabled, "Script source is read-only during runtime")
	w.viewport_workspace.show_2d()
	check(c.edit("Bypass", SceneOps.rename.bind("map", "blocked"))[0].code == "SIMULATION_RUNNING" and c.edit_in(second, "Other document", SceneOps.rename.bind("map", "blocked"))[0].code == "SIMULATION_RUNNING", "EditorContext rejects direct transactions in any document")
	c.undo()
	c.redo()
	c.begin_placement("staticEntity", &"object")
	c.place_cell(Vector2i.ZERO)
	c.set_tool(&"move")
	c.select_frame(0)
	var count := c.documents.size()
	c.add_document(DocumentSession.new())
	c.remove_document(second)
	c.move_document(second, 0)
	check(c.documents.size() == count and c.documents[0] != second and c.placement == null and c.tool == &"select" and _baseline(f) == baseline, "Direct history, placement, frame and map mutations leave all baselines intact")
	var draft := SceneDocument.create("blocked", NodeTypes.spec(&"Basemap", "path").default, Vector2i(320, 240), Vector2.ZERO, Vector2(160, 0), 160, 10, 32, 24)
	check(not w.project_controller.create_map(draft, f.image_path) and c.documents.size() == count, "ProjectController rejects map creation before importing assets")
	var export_path := temp_dir("simulation_export").path_join("scene.simscene.json")
	check(w.project_controller.export_scene(c.active, export_path) and FileAccess.get_file_as_string(export_path) == SceneExport.text(c.active.document) and _baseline(f) == baseline, "Runtime export writes initial editor values and preserves the runtime and save point")
	# Saving must preserve history and runtime; a separate saved baseline follows the explicit save.
	check(w.project_controller.save() and c.simulation != null and c.active.history.state_id() == baseline[1], "Saving while paused retains runtime and editor history")
	baseline.assign(_baseline(f))
	w.inspector_dock.set_current_index(2)

func _transitions(f: UIFixture, first: DocumentSession, second: DocumentSession) -> void:
	var c := f.context
	var w := f.workspace
	await f.click(w.menu_bar.run_button)
	check(c.simulation != null, "Run starts another isolated session")
	var tabs := w.viewport_workspace.map_tabs
	await f.pointer(tabs.get_global_rect().position + tabs.get_tab_rect(1).get_center())
	check(c.active == second and c.simulation == null and w.inspector_dock.get_page_count() == 2, "Real map tab switching stops runtime before changing the active document")
	c.activate(first)
	await f.click(w.menu_bar.run_button)
	c.close_project()
	check(c.simulation == null and c.active == null and w.inspector_dock.get_page_count() == 2, "Closing the project stops and discards runtime")
	check(f.application.project_manager.open_project(f.folder), "Reopen the saved fixture")
	c.activate(c.documents[0])

func _controllers(f: UIFixture) -> void:
	var c := f.context
	var w := f.workspace
	c.edit("Deferred controllers", func(tx: SceneTransaction) -> void:
		tx.set_value("character", "controller", "patrolNpc")
		tx.set_value("character_2", "controller", "algorithm")
		var third := tx.add_node("dynamicEntity", &"character")
		tx.set_value(third.id, "position", Vector2i(20, 10))
		tx.set_value(third.id, "controller", "algorithm"))
	_logs.clear()
	await f.click(w.menu_bar.run_button)
	check(c.simulation.current_actor().is_empty() and _logs.size() == 3 and _logs[0].contains("patrolNpc") and _logs[1].contains("algorithm") and _logs[2].contains("algorithm"), "Deferred controllers log one explanation each and request no UI input")
	var start := Time.get_ticks_usec()
	var initial := c.simulation.kernel.time
	while Time.get_ticks_usec() - start < 600000: await frames(1)
	var elapsed := (Time.get_ticks_usec() - start) / 1000000.0
	var advanced := (c.simulation.kernel.time - initial) / 60.0
	check(absf(advanced - elapsed * 4) < 0.35 and w.status_bar.msg_lbl.text.contains(Simulation.format_time(c.simulation.kernel.time)) and w.simulation_panel.status_label.text == c.simulation.status(), "Realtime UI advances at four ticks/second and both time displays follow it")
	var menu := w.menu_bar.run_menu
	menu.position = Vector2i(350, 150)
	menu.reset_size()
	menu.popup()
	await f.menu_pick(menu, 1)
	check(c.simulation.paused, "Run menu pause invokes the same action")
	await frames(12)
	menu.position = Vector2i(350, 150)
	menu.reset_size()
	menu.popup()
	await f.menu_pick(menu, 2)
	check(c.simulation == null and not w.menu_bar.run_button.disabled, "Run menu End returns to editing (active=%s, menu=%s, run_disabled=%s)" % [c.simulation != null, menu.visible, w.menu_bar.run_button.disabled])
