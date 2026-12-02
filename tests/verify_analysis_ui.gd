extends VerifySuite

func _init() -> void: call_deferred("_run")

func _snapshot(f: UIFixture) -> Array:
	var session := f.context.active
	return [f.snapshot(session.document), session.history.state_id(), session.saved_state, SceneExport.text(session.document)]

func _pick(f: UIFixture, button: OptionButton, key: String) -> void:
	await f.click(button)
	var index := -1
	for candidate in button.item_count:
		if str(button.get_item_metadata(candidate)) == key: index = candidate
	check(index >= 0, "Dropdown contains " + key)
	await f.menu_pick(button.get_popup(), index)

func _point(f: UIFixture, control: Control, cell: Vector2i) -> void:
	await f.click(control)
	await f.pointer(f.cell_point(f.workspace.map_view, cell))

func _select_row(f: UIFixture, index: int) -> void:
	var tree := f.workspace.analysis_panel.results
	var item := tree.get_root().get_children()[index]
	f.workspace.analysis_panel.get_node("Scroll").ensure_control_visible(tree)
	await frames(3)
	tree.scroll_to_item(item)
	await frames(3)
	await f.pointer(tree.global_position + tree.get_item_area_rect(item, 0).get_center())

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var w := f.workspace
	var c := f.context
	var actor := f.add_node(&"character")
	c.edit("Analysis fixture actor", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "position", Vector2i(2, 2))
		tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
		tx.set_value(actor, "route", [{"cell": Vector2i(3, 4), "wait": 2}, {"cell": Vector2i(10, 4), "wait": 0}]))
	var wall := f.add_node(&"terrain", "wall_preset")
	var cells := {}
	for y in 9: cells[Vector2i(6, y)] = true
	c.edit("Analysis fixture wall", func(tx: SceneTransaction) -> void: tx.set_value(wall, "cells", cells))
	var area := f.add_node(&"area")
	c.edit("Analysis fixture area", func(tx: SceneTransaction) -> void: tx.set_value(area, "cells", {Vector2i(3, 2): true, Vector2i(4, 2): true, Vector2i(5, 2): true}))
	c.select(actor)
	check(w.project_controller.save(), "Save fixture before temporary analysis")
	var baseline := _snapshot(f)
	w.inspector_dock.set_current_index(1)
	await f.click(w.menu_bar.analyse_tab)
	var panel := w.analysis_panel
	var state := c.active.analysis
	check(w.inspector_dock.get_page(w.inspector_dock.current_index) == panel and panel.is_visible_in_tree(), "Analyse selects the retained analysis page")
	await f.click(w.menu_bar.edit_tab)
	check(w.inspector_dock.current_index == 1 and w.inspector_dock.get_page_index(panel) == -1, "Leaving Analyse restores previous dock tab and disables its page")
	await f.click(w.menu_bar.analyse_tab)
	await _point(f, panel.get_node("%GoalTool"), Vector2i(12, 2))
	check(state.options.goal == Vector2i(12, 2) and _snapshot(f) == baseline, "Canvas goal does not change model/history/saved state/export")
	await _point(f, panel.get_node("%StartTool"), Vector2i(12, 2))
	check(not state.options.has("start") and state.notice.contains("must differ from start"), "Moving start onto goal is rejected as a cross-field error")
	await f.click(panel.get_node("%StartTool"))
	var at := f.cell_point(w.map_view, Vector2i(3, 3))
	await f.move(at)
	f.mouse_button(at, true)
	check(w.map_view.tool.active and not state.options.has("start"), "Start press only previews")
	f.key(KEY_ESCAPE)
	f.mouse_button(at, false)
	check(not state.options.has("start") and not w.map_view.tool.active, "Esc cancels endpoint preview")
	await _point(f, panel.get_node("%StartTool"), Vector2i(2, 3))
	check(state.options.start == Vector2i(2, 3), "Real canvas click sets start")
	await _point(f, panel.get_node("%StartTool"), Vector2i(6, 2))
	check(state.options.start == Vector2i(2, 3) and state.notice.contains("blocked"), "Blocked endpoint is rejected")
	await _point(f, panel.get_node("%StartTool"), Vector2i(2, 2))
	await f.click(panel.get_node("%AddRule"))
	var row: AnalysisRuleRow = panel.rules_box.get_child(0)
	await f.click(panel.get_node("%AddRule"))
	check(state.rules.size() == 2 and state.rules[0].target != state.rules[1].target, "Consecutive additions choose unused valid rule combinations")
	await f.click(panel.rules_box.get_child(1).get_node("Header/Remove"))
	check(state.rules.size() == 1, "New rule can be removed independently")
	check(state.rules[0].pd == 0.5 and row.node_type.item_count == panel.registry.node_types(true).size(), "Rule defaults and node choices derive from registry")
	await _pick(f, row.kind, "destroy")
	await f.type_text(row.pd, "0.8", true)
	check(state.rules[0].type == "destroy" and state.rules[0].pd == 0.8, "Real rule kind and PD controls update temporary state")
	for invalid in ["-0.1", "1.1", "bad"]:
		await f.type_text(row.pd, invalid, true)
		check(state.rules[0].pd == 0.8 and row.pd.text == "0.8", "Invalid PD restores old value: " + invalid)
	await f.click(panel.get_node("%AddRule"))
	row = panel.rules_box.get_child(1)
	await _pick(f, row.node_type, "area")
	check(row.kind.item_count == 2 and row.target.item_count == 2, "Area exposes only registered rules and all/specific targets")
	await _pick(f, row.target, "node:" + area)
	await f.type_text(row.pd, "0.3", true)
	await _pick(f, row.kind, "enter")
	check(state.rules[1].target == "node:" + area and state.rules[1].type == "enter", "Rule target uses stable ID")
	for entry in [["RiskCost", "0", "10.0"], ["RiskCost", "-1", "10.0"], ["RiskCost", "100000.1", "10.0"], ["RiskCost", "bad", "10.0"], ["Response", "1.0", "0"]]:
		await f.type_text(panel.get_node("%" + entry[0]), entry[1], true)
		check(panel.get_node("%" + entry[0]).text == entry[2], "Invalid analysis parameter restores its value: " + entry[0])
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(not state.paths.is_empty() and not state.stale and panel.results.get_root().get_child_count() == state.rows().size(), "Run fills merged result rows")
	for index in state.rows().size():
		var path: Dictionary = state.rows()[index]
		var item := panel.results.get_root().get_children()[index]
		check(item.get_tooltip_text(1) == str(path.ticks) and item.get_tooltip_text(2) == str(path.steps) and item.get_tooltip_text(3) == str(path.destructions) and item.get_tooltip_text(4) == str(path.pd) and item.get_tooltip_text(5) == str(path.pi) and item.get_tooltip_text(6) == ("—" if path.cdp == null else str(path.cdp + 1)), "Result table contains every metric")
		await _select_row(f, index)
		check(state.selected == index and w.map_view.scene.analysis_geometry().path == state.rows()[index], "Real row selection switches overlay data")
		if not path.events.is_empty(): check(panel.events.text.contains("pd=") and panel.events.text.contains("remaining="), "Events include source/rule/time/pd/remaining/timeliness")
	check(panel.find_children("UsePD", "", true, false).is_empty() and panel.find_children("UseTicks", "", true, false).is_empty() and panel.find_children("PDWeight", "", true, false).is_empty() and panel.find_children("TickWeight", "", true, false).is_empty(), "Obsolete checkboxes and weight inputs are absent")
	var hint: Label = panel.get_node("%RiskHint")
	check(hint.text.contains("PD 0.4 ≈ 5.11 tick"), "Default conversion explains risk in ticks")
	await f.type_text(panel.get_node("%RiskCost"), "20.5")
	check(state.options.risk_cost == 10.0 and hint.text.contains("PD 0.4 ≈ 10.47 tick"), "Conversion responds to decimal input before submission")
	await f.type_text(panel.get_node("%RiskCost"), "0.001", true)
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(AnalysisFixture.labelled({"paths": state.paths}, "selected").actions == AnalysisFixture.labelled({"paths": state.paths}, "fastest").actions, "Small risk cost selects fastest actions")
	await f.type_text(panel.get_node("%RiskCost"), "100000", true)
	await f.click(panel.run_button)
	await f.analysis_done(state)
	var compromise := AnalysisFixture.labelled({"paths": state.paths}, "selected")
	var quiet := AnalysisFixture.labelled({"paths": state.paths}, "stealthiest")
	check(compromise.pd == quiet.pd and compromise.time == quiet.time, "Large risk cost reaches the stealthiest optimum despite equal-cost action ties")
	await frames()
	check(state.notice.contains("4 categories produced 4 routes; all routes differ") and panel.get_node("%Status").text == state.notice, "Completion status explains merged route categories: " + state.notice + " / " + panel.get_node("%Status").text)
	for item: TreeItem in panel.results.get_root().get_children():
		if "selected" in state.rows()[item.get_metadata(0)].labels:
			check(item.get_text(0).contains("Bal") and item.get_tooltip_text(0).contains("Balanced"), "Result row uses the new full and compact names")
	# Restore the fast route for the existing destruction / PD / CDP pixel checks.
	await f.type_text(panel.get_node("%RiskCost"), "0.001", true)
	await f.click(panel.run_button)
	await f.analysis_done(state)
	await frames()
	check(state.notice.contains("Balanced, Fastest are identical") and panel.get_node("%Status").text.contains("Balanced, Fastest are identical"), "Real completion names the merged compromise and fastest objectives")
	check(w.left_dock.timeline_panel.summary.text.contains("Balanced") and not panel.events.text.contains("按勾选"), "Time chain and event details use the compromise name")
	check(panel.route_summary([{"labels": ["selected", "fastest", "stealthiest", "weakest"]}]) == "4 categories produced 1 routes: Balanced, Fastest, Stealthiest, Weakest are identical.", "All four identical routes have one clearly named group")
	check(panel.route_summary([{"labels": ["selected"]}, {"labels": ["fastest"]}, {"labels": ["stealthiest"]}, {"labels": ["weakest"]}]) == "4 categories produced 4 routes; all routes differ.", "Four distinct routes are explained without inventing a merge")
	check(panel.route_summary([{"labels": ["selected", "stealthiest"]}, {"labels": ["weakest"]}]) == "3 categories produced 2 routes: Balanced, Stealthiest are identical.", "Only successful categories count when an objective has no route")
	if f.native:
		var path := state.selected_path()
		var image := root.get_texture().get_image()
		var matched := false
		for index in range(1, path.cells.size()):
			var point: Vector2 = w.map_view.scene.global_position + (w.map_view.scene.analysis_center(path.cells[index - 1]) + w.map_view.scene.analysis_center(path.cells[index])) * 0.5
			var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * point))
			if pixel.g > 0.7 and pixel.b > 0.6 and pixel.r < 0.5: matched = true
		check(matched, "Native canvas actually paints the selected cyan path")
		check(path.destructions > 0 and not path.events.is_empty() and path.cdp != null, "Native marker fixture has destruction, PD and CDP")
		var center: Vector2 = w.map_view.scene.global_position + w.map_view.scene.analysis_center(path.events[path.cdp].cell)
		var colors := {"destroy": false, "event": false, "cdp": false}
		for y in range(-16, 17):
			for x in range(-16, 17):
				var pixel := image.get_pixelv(Vector2i(root.get_final_transform() * (center + Vector2(x, y))))
				if pixel.r > 0.8 and pixel.g < 0.6 and pixel.b < 0.5: colors.destroy = true
				if pixel.r > 0.85 and pixel.g > 0.6 and pixel.b < 0.6: colors.event = true
				if pixel.r > 0.7 and pixel.g < 0.7 and pixel.b > 0.8: colors.cdp = true
		check(colors.destroy and colors.event and colors.cdp, "Native canvas paints destruction, event and CDP markers: " + str(colors))

	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(state)
	check(state.options.waypoints == [Vector2i(3, 4), Vector2i(10, 4)] and not state.custom.is_empty(), "Load route copies cell values without waits or model mutation")
	await f.click(panel.get_node("%RouteTool"))
	await f.drag(w.map_view, [Vector2i(3, 4), Vector2i(4, 5)])
	await f.analysis_done(state)
	check(state.options.waypoints[0] == Vector2i(4, 5) and not state.custom.is_empty(), "Dragging route point recalculates only after release")
	at = f.cell_point(w.map_view, Vector2i(4, 5))
	await f.move(at)
	f.mouse_button(at, true)
	await f.move(f.cell_point(w.map_view, Vector2i(4, 6)), root, Vector2.ZERO, true)
	check(state.options.waypoints[0] == Vector2i(4, 5) and w.map_view.scene.analysis_geometry().points[0] == Vector2i(4, 6), "Route drag is a transient preview")
	f.key(KEY_ESCAPE)
	f.mouse_button(at, false)
	check(state.options.waypoints[0] == Vector2i(4, 5), "Esc cancels route drag")
	await f.pointer(f.cell_point(w.map_view, Vector2i(4, 5)), root, MOUSE_BUTTON_RIGHT)
	await f.analysis_done(state)
	check(state.options.waypoints.size() == 1, "Right click deletes a route point")
	await f.pointer(f.cell_point(w.map_view, Vector2i(4, 7)))
	await f.analysis_done(state)
	check(state.options.waypoints.back() == Vector2i(4, 7), "Route canvas click appends a waypoint")
	check(_snapshot(f) == baseline, "All analysis settings/rules/routes/results preserve model and history")
	# A waypoint outside the actor's directed reach must only fail the custom row.
	w.viewport_workspace.show_2d()
	c.edit("Directed actor fixture", func(tx: SceneTransaction) -> void: tx.set_value(actor, "actions", [{"name": "right", "quota": 1}, {"name": "destroy"}, {"name": "wait", "quota": 1}]))
	w.viewport_workspace.show_analyse()
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(not state.paths.is_empty() and not state.custom_error.is_empty() and state.rows().back().has("error"), "N2 custom failure keeps all four searched labels and an error row: " + str([state.paths.size(), state.custom_error, state.notice, panel.run_button.get_global_rect(), panel.run_button.disabled]))
	var searched := state.paths.duplicate(true)
	# Script drafts are stored immediately; analysis refuses without applying or discarding.
	await f.click(w.menu_bar.script_tab)
	var script_panel := w.viewport_workspace.script_panel
	var text := NodeCodec.encode(c.selected_node())
	text.properties.name = "Draft only"
	await f.type_text(script_panel.editor, NodeCodec.write(text))
	var draft_snapshot := _snapshot(f)
	await f.click(w.menu_bar.analyse_tab)
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(not c.active.drafts.is_empty() and _snapshot(f) == draft_snapshot and state.paths == searched and state.notice.contains("Apply or discard"), "N4 rejects analysis with drafts and preserves model/drafts/results")
	await f.click(w.menu_bar.script_tab)
	await f.click(script_panel.discard_button)
	await f.click(w.menu_bar.analyse_tab)
	# Expiry hides derived results while retaining editable inputs.
	w.viewport_workspace.show_2d()
	c.edit("Invalidate results", func(tx: SceneTransaction) -> void: tx.set_value(actor, "name", "Changed"))
	w.viewport_workspace.show_analyse()
	check(state.stale and w.map_view.scene.analysis_geometry().path.is_empty() and w.map_view.scene.analysis_geometry().endpoints.has("goal") and w.map_view.scene.analysis_geometry().points == state.options.waypoints and state.notice.contains("stale"), "Document edit hides results but retains endpoints and waypoints")
	# Delete a rule target; it must remain visible as an invalid stable reference.
	c.select(area)
	w.viewport_workspace.show_2d()
	c.delete_selected()
	w.viewport_workspace.show_analyse()
	await frames()
	row = panel.rules_box.get_child(1)
	check(not row.get_node("Invalid").text.is_empty() and row.target.get_item_metadata(row.target.selected) == "node:" + area, "Deleted rule target remains explicitly invalid")
	await f.click(row.get_node("Header/Remove"))
	check(state.rules.size() == 1, "Real remove button repairs stale target")
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(not state.paths.is_empty(), "Regenerate results before map persistence check")
	var result_snapshot := state.rows().duplicate(true)
	var first_session := c.active
	w.viewport_workspace.show_2d()
	f.add_map("Other map")
	w.viewport_workspace.show_analyse()
	var second_state := c.active.analysis
	check(second_state != state and second_state.paths.is_empty() and second_state.rules.is_empty(), "Each map starts with independent analysis state")
	c.activate(first_session)
	check(c.active.analysis == state and state.rules.size() == 1 and state.options.goal == Vector2i(12, 2), "Map switch restores temporary settings and results")
	check(state.rows() == result_snapshot, "Map switch preserves all nonempty results and the custom error row")
	for dimensions in [Vector2i(960, 600), Vector2i(1440, 900)]:
		root.size = dimensions
		await frames()
		check(panel.get_combined_minimum_size().x <= panel.size.x and panel.get_node("Scroll").get_h_scroll_bar().max_value <= panel.get_node("Scroll").size.x + 1, "Analysis page fits width at " + str(dimensions))
	check(w.project_controller.save(), "Analysis state does not prevent normal project save")
	var loaded := ProjectStorage.load_project(f.folder)
	check(loaded.manifest_ok and f.snapshot(loaded.scenes[0].document) == f.snapshot(c.active.document), "Project reload preserves the scene while analysis inputs stay in the manifest")
	var exported := SceneExport.text(c.active.document)
	check(not exported.contains("risk_cost") and FileAccess.get_file_as_string(f.folder.path_join("project.sim.json")).contains("analysis"), "Only the project manifest persists analysis inputs; export stays unchanged")
	c.close_project()
	check(c.documents.is_empty() and not c.analysis_active and w.inspector_dock.get_page_index(panel) == -1, "Close clears per-map state and the analysis page")
	f.application.queue_free()
	await frames()
	await AnalysisDynamicUICases.new(self).run()
	await AnalysisReworkCases.new(self).run()
