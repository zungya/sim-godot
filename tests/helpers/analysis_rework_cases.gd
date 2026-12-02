## Real-input regressions for analyse phase 3 R1–R8; shares the authored application.
class_name AnalysisReworkCases extends RefCounted
var suite: VerifySuite
var f: UIFixture

func _init(owner: VerifySuite) -> void:
	suite = owner

func _check(value: bool, message: String) -> void:
	suite.check(value, message)

func _tab(session: DocumentSession) -> void:
	var tabs := f.workspace.viewport_workspace.map_tabs
	var index := f.context.documents.find(session)
	await f.pointer(tabs.global_position + tabs.get_tab_rect(index).position + Vector2(24, tabs.size.y * 0.5))
	_check(f.context.active == session, "Real tab click switches the intended map")

func _pick(button: OptionButton, value: String) -> void:
	await f.click(button)
	var index := -1
	for candidate in button.item_count:
		if str(button.get_item_metadata(candidate)) == value: index = candidate
	_check(index >= 0, "Registered dropdown contains " + value)
	await f.menu_pick(button.get_popup(), index)

func _point(button: Control, cell: Vector2i) -> void:
	await f.analysis_done(f.context.active.analysis)
	await f.click(button)
	await f.pointer(f.cell_point(f.workspace.map_view, cell))
	await f.analysis_done(f.context.active.analysis)

func _snapshot() -> Array:
	var c := f.context
	var state := c.active.analysis
	var drafts := {}
	for id in c.active.drafts.ids(): drafts[id] = c.active.drafts.text(id)
	return [state.options.duplicate(true), state.rules.duplicate(true), state.rows().duplicate(true), state.selected,
		SceneExport.text(c.active.document), c.active.history.state_id(), c.active.is_dirty(), drafts]

func _drag_with_right(index: int, right_index: int, target: Vector2i) -> void:
	await f.analysis_done(f.context.active.analysis)
	var state := f.context.active.analysis
	var before: Array = state.options.waypoints.duplicate()
	var view := f.workspace.map_view
	var start := f.cell_point(view, before[index])
	await f.move(start)
	f.mouse_button(start, true)
	await f.move(f.cell_point(view, target), null, Vector2.ZERO, true)
	var right := f.cell_point(view, target if right_index == index else before[right_index])
	f.mouse_button(right, true, null, MOUSE_BUTTON_RIGHT)
	f.mouse_button(right, false, null, MOUSE_BUTTON_RIGHT)
	await suite.frames(2)
	_check(state.options.waypoints == before, "R1 right button during a drag never deletes or reindexes points")
	f.mouse_button(f.cell_point(view, target), false)
	await f.analysis_done(state)
	before[index] = target
	_check(state.options.waypoints == before and not view.tool.active, "R1 only the dragged point moves on left release")

func _has_color(image: Image, point: Vector2, kind: String) -> bool:
	for y in range(-15, 16):
		for x in range(-15, 16):
			var pixel := image.get_pixelv(Vector2i(suite.root.get_final_transform() * (point + Vector2(x, y))))
			if kind == "start" and pixel.g > 0.8 and pixel.r < 0.65 and pixel.b < 0.75: return true
			if kind == "goal" and pixel.r > 0.9 and pixel.g < 0.65 and pixel.b > 0.5: return true
			if kind == "point" and pixel.r > 0.55 and pixel.g > 0.65 and pixel.b > 0.85: return true
	return false

func run() -> void:
	f = UIFixture.new(suite)
	await f.start()
	var w := f.workspace
	var c := f.context
	var actor := f.add_node(&"character")
	c.edit("Rework actor", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "position", Vector2i(2, 2))
		tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
		tx.set_value(actor, "route", [{"cell": Vector2i(3, 4), "wait": 0}, {"cell": Vector2i(10, 4), "wait": 0}])
		var cells := {}
		for y in 9: cells[Vector2i(6, y)] = true
		SimulationFixture.terrain(tx, "wall_preset", cells)
		var area := SimulationFixture.node(tx, &"area")
		tx.set_value(area, "cells", {Vector2i(3, 2): true, Vector2i(4, 2): true, Vector2i(5, 2): true}))
	c.select(actor)
	var a := c.active
	await f.click(w.menu_bar.analyse_tab)
	var panel := w.analysis_panel
	var state := a.analysis
	await _point(panel.get_node("%GoalTool"), Vector2i(12, 2))
	w.analysis_controller.set_rule(-1, AnalysisFixture.rule("terrain", "kind:wall_preset", "destroy", 0.8))
	w.analysis_controller.set_rule(-1, AnalysisFixture.rule("area", "all", "enter", 0.123456789))
	await suite.frames()
	await f.type_text(panel.get_node("%RiskCost"), "0.001", true)
	await f.click(panel.run_button)
	await f.analysis_done(c.active.analysis)
	_check(panel.events.text.contains("0.123456789"), "R7 event details retain the full probability")
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)
	await _point(panel.get_node("%RouteTool"), Vector2i(4, 7))
	await _drag_with_right(2, 2, Vector2i(4, 8))
	await _drag_with_right(1, 0, Vector2i(11, 6))
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)

	# R3 every route operation is rejected before changing settings or derived results.
	await f.click(w.menu_bar.script_tab)
	var text := NodeCodec.encode(c.selected_node())
	text.properties.name = "Unapplied route guard"
	await f.type_text(w.viewport_workspace.script_panel.editor, NodeCodec.write(text))
	await f.click(w.menu_bar.analyse_tab)
	var before := _snapshot()
	await _point(panel.get_node("%RouteTool"), Vector2i(4, 7))
	_check(_snapshot() == before and state.notice.contains("Apply or discard"), "R3 draft rejects route append atomically")
	var start := f.cell_point(w.map_view, Vector2i(3, 4))
	await f.move(start)
	f.mouse_button(start, true)
	await f.move(f.cell_point(w.map_view, Vector2i(4, 5)), null, Vector2.ZERO, true)
	_check(not w.map_view.tool.active and w.map_view.scene.analysis_geometry().points == state.options.waypoints, "R3 draft does not start a route preview")
	f.mouse_button(f.cell_point(w.map_view, Vector2i(4, 5)), false)
	await suite.frames(4)
	_check(_snapshot() == before and state.notice.contains("Apply or discard"), "R3 draft rejects route drag atomically")
	await f.pointer(f.cell_point(w.map_view, Vector2i(3, 4)), null, MOUSE_BUTTON_RIGHT)
	_check(_snapshot() == before and state.notice.contains("Apply or discard"), "R3 draft rejects right-click delete atomically")
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)
	_check(_snapshot() == before and state.notice.contains("Apply or discard"), "R3 draft rejects route loading atomically")
	await f.click(panel.get_node("%ClearRoute"))
	_check(_snapshot() == before and state.notice.contains("Apply or discard"), "R3 draft rejects clearing atomically")
	# List deletion has its own intent, and must use the same guard.
	var list: ItemList = panel.get_node("%Points")
	await f.click(list)
	list.select(0)
	await f.click(panel.get_node("%RemovePoint"))
	_check(_snapshot() == before and state.notice.contains("Apply or discard"), "R3 draft rejects list deletion atomically")
	await f.click(w.menu_bar.script_tab)
	await f.click(w.viewport_workspace.script_panel.discard_button)
	await f.click(w.menu_bar.analyse_tab)

	# R4 clearing/removing the last point removes the row/tag, including after rerun.
	await f.click(panel.get_node("%ClearRoute"))
	_check(state.options.waypoints.is_empty() and state.custom.is_empty() and state.custom_error.is_empty() and not state.show_custom and state.rows().all(func(row: Dictionary) -> bool: return "custom" not in row.labels), "R4 clear removes custom result and every custom tag")
	_check(state.rows().is_empty() or state.selected < state.rows().size(), "R4 clearing leaves a valid selected row")
	await f.click(panel.run_button)
	await f.analysis_done(c.active.analysis)
	_check(state.rows().all(func(row: Dictionary) -> bool: return "custom" not in row.labels), "R4 rerunning an empty route does not restore a custom tag")
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)
	await f.click(panel.get_node("%RouteTool"))
	for cell in [Vector2i(3, 4), Vector2i(10, 4)]:
		await f.pointer(f.cell_point(w.map_view, cell), null, MOUSE_BUTTON_RIGHT)
		await f.analysis_done(state)
	_check(state.options.waypoints.is_empty() and not state.show_custom and state.custom.is_empty() and state.selected < state.rows().size(), "R4 deleting the last point clears the custom row and selection")

	# R5 inputs survive expiry and remain hit-testable; only derived geometry disappears.
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)
	var inputs: Array = state.options.waypoints.duplicate()
	w.viewport_workspace.show_2d()
	c.edit("Expire route results", func(tx: SceneTransaction) -> void: tx.set_value(actor, "name", "Expired actor"))
	w.viewport_workspace.show_analyse()
	await suite.frames()
	var geometry := w.map_view.scene.analysis_geometry()
	_check(state.stale and geometry.path.is_empty() and geometry.points == inputs and geometry.endpoints.has("start") and geometry.endpoints.has("goal"), "R5 expiry retains S/G/waypoints and hides only derived results")
	if f.native:
		var image := suite.root.get_texture().get_image()
		for entry in [[Vector2i(2, 2), "start"], [Vector2i(12, 2), "goal"], [Vector2i(3, 4), "point"]]:
			_check(_has_color(image, w.map_view.scene.global_position + w.map_view.scene.analysis_center(entry[0]), entry[1]), "R5 native expired input marker remains visible: " + entry[1])
	await f.click(panel.get_node("%RouteTool"))
	await f.pointer(f.cell_point(w.map_view, inputs[0]))
	_check(state.options.waypoints == inputs, "R5 clicking an expired existing point does not append a duplicate")
	await f.drag(w.map_view, [inputs[0], Vector2i(4, 5)])
	_check(state.options.waypoints == [Vector2i(4, 5), Vector2i(10, 4)] and state.stale, "R5 expired point can be dragged without reviving results")
	await f.pointer(f.cell_point(w.map_view, Vector2i(10, 4)), null, MOUSE_BUTTON_RIGHT)
	_check(state.options.waypoints == [Vector2i(4, 5)] and state.stale, "R5 expired point can be removed")
	await f.click(panel.run_button)
	await f.analysis_done(c.active.analysis)
	var expected := SceneAnalysis.new().custom_route(c.active.document, state.options, state.rules)
	_check(not state.stale and state.custom == expected.path, "R5 rerun metrics correspond to the edited route")

	# B starts without a goal. Route coordinates are accepted without inventing a failure.
	w.viewport_workspace.show_2d()
	var b := f.add_map("Map B")
	var actor_b := f.add_node(&"character")
	c.edit("B route", func(tx: SceneTransaction) -> void:
		tx.set_value(actor_b, "position", Vector2i(2, 2))
		tx.set_value(actor_b, "route", [{"cell": Vector2i(3, 4), "wait": 0}, {"cell": Vector2i(10, 4), "wait": 0}]))
	w.viewport_workspace.show_analyse()
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)
	_check(b.analysis.options.waypoints.size() == 2 and b.analysis.rows().is_empty() and b.analysis.custom_error.is_empty() and b.analysis.notice.contains("select a goal"), "R4 no goal stores inputs without an impassable row")
	await _point(panel.get_node("%GoalTool"), Vector2i(12, 2))
	await f.click(panel.run_button)
	await f.analysis_done(c.active.analysis)
	_check(not b.analysis.custom.is_empty() and b.analysis.show_custom, "R4 selecting goal and running evaluates the saved route")
	await f.click(panel.get_node("%AddRule"))
	var b_rules := b.analysis.rules.duplicate(true)
	await _tab(a)
	await f.type_text(panel.rules_box.get_child(1).pd, "0.9")
	await _tab(b)
	_check(a.analysis.rules[1].pd == 0.9 and b.analysis.rules == b_rules, "R2 pending PD commits to A when B has fewer rows")
	await _tab(a)
	await f.type_text(panel.get_node("%RiskCost"), "2.5")
	await _tab(b)
	_check(a.analysis.options.risk_cost == 2.5 and b.analysis.options.risk_cost == 10.0, "R2 pending weight commits only to original map")
	await f.click(panel.get_node("%AddRule"))
	b_rules = b.analysis.rules.duplicate(true)
	await _tab(a)
	await f.type_text(panel.rules_box.get_child(1).pd, "0.2")
	await _tab(b)
	_check(a.analysis.rules[1].pd == 0.2 and b.analysis.rules == b_rules, "R2 equal row counts do not overwrite B")
	await _tab(a)
	await f.type_text(panel.rules_box.get_child(1).pd, "bad")
	await _tab(b)
	_check(a.analysis.rules[1].pd == 0.2 and b.analysis.rules == b_rules, "R2 invalid pending PD is rejected while tab switching completes")
	await _tab(a)
	await f.type_text(panel.get_node("%RiskCost"), "0")
	await _tab(b)
	_check(a.analysis.options.risk_cost == 2.5 and b.analysis.options.risk_cost == 10.0, "R2 invalid pending weight is rejected without blocking switch")
	await _tab(a)
	_check(panel.rules_box.get_child(1).pd.text == "0.2" and panel.get_node("%RiskCost").text == "2.5", "R2 returning restores normalized original-map values")

	# R6 fill exactly the registry's area combinations, then prove exhaustion restores type.
	while not state.rules.is_empty(): await f.click(panel.rules_box.get_child(0).get_node("Header/Remove"))
	for index in 4:
		await f.click(panel.get_node("%AddRule"))
		await _pick(panel.rules_box.get_child(index).node_type, "area")
		_check(state.rules[index].node_type == "area", "R6 type switch uses a free area combination")
	var identities := {}
	for row: Dictionary in state.rules: identities[str([row.type, row.target])] = true
	_check(identities.size() == 4 and state.rules[0].type == "pass" and state.rules[0].target == "all", "R6 all registered area combinations are used without duplicates")
	await f.click(panel.get_node("%AddRule"))
	await _pick(panel.rules_box.get_child(4).node_type, "area")
	_check(state.rules[4].node_type == "terrain" and state.notice.contains("already in use") and panel.rules_box.get_child(4).node_type.get_item_metadata(panel.rules_box.get_child(4).node_type.selected) == "terrain", "R6 only full exhaustion refuses and restores the original type")

	# R7 a directed map yields all five merged labels in one row.
	w.viewport_workspace.show_2d()
	f.add_map("Compact results")
	var directed := f.add_node(&"character")
	c.edit("Directed table actor", func(tx: SceneTransaction) -> void:
		tx.set_value(directed, "position", Vector2i(2, 2))
		tx.set_value(directed, "actions", [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}])
		tx.set_value(directed, "route", [{"cell": Vector2i(4, 2), "wait": 0}]))
	w.viewport_workspace.show_analyse()
	await _point(panel.get_node("%GoalTool"), Vector2i(12, 2))
	await f.click(panel.run_button)
	await f.analysis_done(c.active.analysis)
	await f.click(panel.get_node("%LoadRoute"))
	await f.analysis_done(c.active.analysis)
	_check(c.active.analysis.rows().size() == 1 and c.active.analysis.rows()[0].labels.size() == 5, "R7 fixture merges all five labels")
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
		suite.root.size = dimensions
		await suite.frames(8)
		var tree := panel.results
		var item := tree.get_root().get_child(0)
		var width := 0
		for column in 7:
			width += tree.get_column_width(column)
			_check(tree.get_item_area_rect(item, column).end.x <= tree.size.x, "R7 metric column is within default viewport: %d at %s" % [column, dimensions])
		_check(width <= tree.size.x and tree.get_scroll().x == 0, "R7 all seven columns fit without horizontal scrolling")
		_check(item.get_tooltip_text(0).contains("Balanced") and item.get_tooltip_text(0).contains("Custom"), "R7 full merged names remain available in tooltip")
	await _large_metrics(panel)
	await f.finish("Analysis UI")

func _large_metrics(panel: AnalysisPanel) -> void:
	# Presentation fixtures reuse a solved path; they never change the document or solver.
	var state := f.context.active.analysis
	var base: Dictionary = state.rows()[0].duplicate(true)
	var samples := [[1049.0, 1012], [1450.5, 1234], [12345.0, 9876], [99999.0, 99999],
		[0.0, 0], [0.2, 1], [0.5, 5], [9.999, 9], [10.5, 10], [99.95, 99],
		[999.96, 999], [1000.0, 1000], [9999.5, 9999], [98765.49, 98765], [99998.5, 99998]]
	var paths: Array = []
	for index in samples.size():
		var path := base.duplicate(true)
		path.labels = base.labels if index == 0 else ["fastest"]
		path.ticks = samples[index][0]
		path.steps = samples[index][1]
		paths.append(path)
	state.show_custom = false
	state.paths = paths
	f.context.analysis_changed.emit()
	await suite.frames()
	var tree := panel.results
	for dimensions in [Vector2i(1440, 900), Vector2i(960, 600)]:
		suite.root.size = dimensions
		await suite.frames(8)
		var failures := PackedStringArray()
		var font := tree.get_theme_font("font")
		var font_size := tree.get_theme_font_size("font_size")
		for index in samples.size():
			var item := tree.get_root().get_child(index)
			for column in [1, 2]:
				var text := item.get_text(column)
				if not text.is_valid_float() or absf(text.to_float() - float(samples[index][column - 1])) > 0.5:
					failures.append("precision %d/%d: %s" % [index, column, text])
				var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				if text_width + 2 * tree.get_theme_constant("h_separation") > tree.get_item_area_rect(item, column).size.x:
					failures.append("clipped %d/%d: %s" % [index, column, text])
				if item.get_tooltip_text(column) != str(samples[index][column - 1]): failures.append("tooltip %d/%d" % [index, column])
		_check(failures.is_empty(), "R8 ticks/steps retain precision and fit their cells at %s: %s" % [dimensions, failures])
		var width := 0
		for column in 7:
			width += tree.get_column_width(column)
			_check(tree.get_item_area_rect(tree.get_root().get_child(0), column).end.x <= tree.size.x, "R8 all seven columns remain visible: %d at %s" % [column, dimensions])
		_check(width <= tree.size.x and tree.get_scroll().x == 0 and state.rows()[0].labels.size() == 5, "R8 five-label row and seven columns fit without horizontal scrolling")
	var items := tree.get_root().get_children()
	_check(items[0].get_text(1) == "1049" and items[0].get_text(2) == "1012"
		and items[1].get_text(1) == "1451" and items[2].get_text(1) == "12345"
		and items[2].get_text(2) == "9876", "R8 review examples display distinct full values directly in the table")
