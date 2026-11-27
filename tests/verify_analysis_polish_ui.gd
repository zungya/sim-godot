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
	check(not state.stale and state.notice.contains("请开始分析") and not state.notice.contains("过期"), "Editing a map with no prior result asks to start analysis")
	for id in [actor, terrain, area, camera, "map"]:
		c.select(id)
		await f.click(w.menu_bar.analyse_tab)
		check(w.map_view.navigation_hint.text.contains("Analyse 只读") and not w.map_view.navigation_hint.text.contains("编辑"), "Analyse gives read-only guidance for " + id)
		await f.click(w.menu_bar.edit_tab)
	c.select(terrain)
	check(w.map_view.navigation_hint.text.contains("编辑"), "Returning to 2D restores the selected terrain editing hint")
	await f.click(w.menu_bar.analyse_tab)
	var panel := w.analysis_panel
	await f.click(panel.get_node("%GoalTool"))
	check(w.map_view.navigation_hint.text.contains("分析 ·") and not w.map_view.navigation_hint.text.contains("Analyse 只读"), "Active analysis tool presents its own instructions")
	await f.pointer(f.cell_point(w.map_view, Vector2i(4, 1)))
	await f.click(panel.run_button)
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
	check(state.stale and panel.results.get_column_title(0) == "已过期" and panel.get_node("%ResultsHeading").text.contains("已过期") and panel.results.modulate.r < 0.8, "Stale result table and heading are visibly grey and explicitly labelled")
	check(before == panel.results.get_root().get_children().map(func(item: TreeItem) -> String: return item.get_text(1)), "Stale numerical cells remain readable and unchanged")
	w.analysis_controller.set_breakpoint(60)
	check(state.selected_path().is_empty() and state.cursor_time == null, "Stale rows cannot supply a breakpoint path")
	if f.native: check(_brightness(panel.results) < brightness * 0.8, "Native pixels confirm whole-table grey modulation")
	await f.click(panel.run_button)
	check(not state.stale and panel.results.modulate == Color.WHITE and panel.results.get_column_title(0) == "路径" and not panel.get_node("%ResultsHeading").text.contains("已过期"), "Reanalysis restores normal colors and heading")
	await f.finish("Analysis polish UI")
