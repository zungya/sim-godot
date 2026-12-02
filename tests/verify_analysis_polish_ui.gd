## Native and headless input regression for stale results and read-only hints.
extends VerifySuite
func _init() -> void: call_deferred("_run")

func _brightness(tree: Tree) -> float:
	var image := root.get_texture().get_image()
	var maximum := 0.0
	for y in range(5, int(tree.size.y) - 5, 3):
		for x in range(5, int(tree.size.x) - 5, 3):
			var point: Vector2i = root.get_final_transform() * (tree.global_position + Vector2(x, y))
			var color := image.get_pixelv(point)
			maximum = maxf(maximum, maxf(color.r, maxf(color.g, color.b)))
	return maximum

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var actor := f.add_node(&"character")
	c.edit("Polish actor", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "position", Vector2i.ONE)
		tx.set_value(actor, "actions", SimulationFixture.ACTIONS))
	var terrain := f.add_node(&"terrain", "wall_preset")
	var area := f.add_node(&"area")
	var camera := f.add_node(&"camera")
	var state := c.active.analysis
	check(not state.stale and state.notice.contains("Please start an analysis") and not state.notice.contains("stale"), "Editing a map with no prior result asks to start analysis")
	for id in [actor, terrain, area, camera, "map"]:
		c.select(id)
		await f.click(w.menu_bar.analyse_tab)
		check(w.map_view.navigation_hint.text.contains("Analyse is read-only") and not w.map_view.navigation_hint.text.contains("edit"), "Analyse gives read-only guidance for " + id)
		await f.click(w.menu_bar.edit_tab)
	c.select(terrain)
	check(w.map_view.navigation_hint.text.contains("edit"), "Returning to 2D restores the selected terrain editing hint")
	await f.click(w.menu_bar.analyse_tab)
	var panel := w.analysis_panel
	var strength_hint: String = panel.get_node("%StrengthHint").text
	check(strength_hint.contains("Fastest") and strength_hint.contains("Balanced") and strength_hint.contains("times as long") and not strength_hint.contains("3–5"), "N16 intensity explains the high objectives and time cost without promising a fixed distinct count")
	await f.click(panel.get_node("%GoalTool"))
	check(w.map_view.navigation_hint.text.contains("Analyse -") and not w.map_view.navigation_hint.text.contains("Analyse is read-only"), "Active analysis tool presents its own instructions")
	await f.pointer(f.cell_point(w.map_view, Vector2i(4, 1)))
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(not state.paths.is_empty() and not state.stale and panel.results.modulate == Color.WHITE, "Fresh analysis presents normal result colors")
	var before := panel.results.get_root().get_children().map(func(item: TreeItem) -> String: return item.get_text(1))
	panel.get_node("Scroll").ensure_control_visible(panel.results)
	await frames(4)
	var brightness := _brightness(panel.results) if f.native else 0.0
	await f.click(w.menu_bar.edit_tab)
	c.edit("Expire successful result", func(tx: SceneTransaction) -> void: tx.set_value("map", "name", "Edited"))
	await f.click(w.menu_bar.analyse_tab)
	panel.get_node("Scroll").ensure_control_visible(panel.results)
	await frames(4)
	check(state.stale and panel.results.get_column_title(0) == "Stale" and panel.get_node("%ResultsHeading").text.contains("Stale") and panel.results.modulate.r < 0.8, "Stale result table and heading are visibly grey and explicitly labelled")
	check(before == panel.results.get_root().get_children().map(func(item: TreeItem) -> String: return item.get_text(1)), "Stale numerical cells remain readable and unchanged")
	w.analysis_controller.set_breakpoint(60)
	check(state.selected_path().is_empty() and state.cursor_time == null, "Stale rows cannot supply a breakpoint path")
	if f.native: check(_brightness(panel.results) < brightness * 0.8, "Native pixels confirm whole-table grey modulation")
	await f.click(panel.run_button)
	await f.analysis_done(state)
	check(not state.stale and panel.results.modulate == Color.WHITE and panel.results.get_column_title(0) == "Route" and not panel.get_node("%ResultsHeading").text.contains("Stale"), "Reanalysis restores normal colors and heading")
	await _cancel_hint(f, false)
	await _cancel_hint(f, true)
	await f.finish("Analysis polish UI")

func _cancel_hint(f: UIFixture, had_results: bool) -> void:
	var c := f.context
	var w := f.workspace
	await f.click(w.menu_bar.edit_tab)
	f.add_map("Cancel hint %s" % had_results)
	c.edit("Cancellation fixture", func(tx: SceneTransaction) -> void:
		var actor := SimulationFixture.node(tx, &"character")
		tx.set_value(actor, "position", Vector2i.ONE)
		tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
		var camera := SimulationFixture.node(tx, &"camera")
		tx.set_value(camera, "position", Vector2i(8, 8)))
	var controller := w.analysis_controller
	controller.set_option("goal", Vector2i(4, 1))
	await f.click(w.menu_bar.analyse_tab)
	var panel := w.analysis_panel
	var state := c.active.analysis
	if had_results:
		await f.click(panel.run_button)
		await f.analysis_done(state)
		check(not state.paths.is_empty(), "R1.2 fixture has a successful result before restarting")
	controller.set_rule(-1, AnalysisFixture.rule("camera", "all", "camera_enter", 0.4))
	await f.type_text(panel.get_node("%TimeLimit"), "10000", true)
	await f.click(panel.run_button)
	check(state.running and state.paths.is_empty(), "Cancellation regression starts a real live job: previous result %s" % had_results)
	await f.click(w.menu_bar.edit_tab)
	c.select("map")
	await f.type_text(w.inspector.name_edit, "Edited during analysis %s" % had_results, true)
	await f.click(w.menu_bar.analyse_tab)
	var notice: String = panel.get_node("%Status").text
	check(not state.running and state.paths.is_empty() and notice.contains("cancel") and state.stale == had_results,
		"Editing through the Inspector cancels without changing invalidation semantics: %s" % had_results)
	check((notice.contains("results are stale") and panel.results.modulate.r < 0.8) if had_results else
		(not notice.contains("stale") and notice.contains("Please start an analysis") and panel.results.modulate == Color.WHITE),
		"R1.2 keeps stale text/grey for previous results" if had_results else "R1.1 first analysis asks to start, with no stale text or grey")
	await frames(4)
	check(not state.running and state.paths.is_empty(), "Cancelled job cannot publish a late result: %s" % had_results)
