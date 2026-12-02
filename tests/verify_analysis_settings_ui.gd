## Manifest-backed settings through real application save, close, reload and conflict flows.
extends VerifySuite

var f: UIFixture
var ids := {}

func _init() -> void: call_deferred("_run")

func _manifest() -> String:
	return f.folder.path_join(ProjectStorage.MANIFEST)

func _read() -> Dictionary:
	return StrictJson.parse(FileAccess.get_file_as_string(_manifest())).value

func _write(value: Dictionary) -> void:
	f.write(_manifest(), StrictJson.stringify(value, "\t") + "\n")

func _nodes() -> Dictionary:
	var result := {}
	for session in f.context.documents:
		for file in session.files.values(): result[file] = FileAccess.get_file_as_bytes(f.folder.path_join(file))
	return result

func _unchanged(session: DocumentSession, history: int, nodes: Dictionary, exported: String) -> bool:
	return session.history.state_id() == history and session.saved_state == history and _nodes() == nodes and SceneExport.text(session.document) == exported

func _run() -> void:
	f = UIFixture.new(self)
	await f.start()
	var c := f.context
	var w := f.workspace
	var controller := w.analysis_controller
	c.edit("Settings fixture", func(tx: SceneTransaction) -> void:
		ids.actor = SimulationFixture.node(tx, &"character")
		tx.set_value(ids.actor, "position", Vector2i(2, 2))
		tx.set_value(ids.actor, "actions", SimulationFixture.ACTIONS)
		ids.other = SimulationFixture.node(tx, &"character")
		tx.set_value(ids.other, "position", Vector2i(8, 8))
		tx.set_value(ids.other, "actions", SimulationFixture.ACTIONS)
		ids.area = SimulationFixture.node(tx, &"area")
		tx.set_value(ids.area, "cells", {Vector2i(3, 2): true}))
	var a := c.active
	var b := f.add_map("Second settings map")
	check(w.project_controller.save(), "Save two maps before settings-only edits")
	c.activate(a)
	await f.click(w.menu_bar.analyse_tab)
	var state := a.analysis
	controller.set_option("intruder", ids.actor)
	controller.set_option("start", Vector2i(2, 2))
	controller.set_option("goal", Vector2i(5, 2))
	controller.set_option("risk_cost", 1.5)
	controller.set_option("response_time", 4)
	controller.set_option("time_limit", 30)
	controller.set_option("strength", "high")
	controller.set_route([Vector2i(3, 2)])
	await f.analysis_done(state)
	controller.set_rule(-1, AnalysisFixture.rule("area", "node:" + ids.area, "enter", 0.4))
	var settings := state.settings()
	c.activate(b)
	controller.set_option("response_time", 11)
	var second := b.analysis.settings()
	c.activate(a)
	await frames()
	check(c.is_project_dirty() and a.is_dirty() and b.is_dirty() and f.application.get_node("%SaveButton").text.ends_with("*"), "Each map and the actual Save button reflect changed analysis inputs")
	check(w.project_controller.save() and not c.is_project_dirty(), "Saving clears both maps' settings-only dirty flags")
	var nodes := _nodes()
	var history := a.history.state_id()
	var exported := SceneExport.text(a.document)
	var disk := FileAccess.get_file_as_bytes(_manifest())
	for edit in [["intruder", ids.other], ["start", Vector2i(1, 2)], ["goal", Vector2i(6, 2)], ["risk_cost", 2.0], ["response_time", 5], ["time_limit", null], ["strength", "low"]]:
		var field: String = edit[0]
		var original: Variant = state.options[field]
		controller.set_option(field, edit[1])
		check(a.is_dirty() and c.is_project_dirty() and _unchanged(a, history, nodes, exported) and FileAccess.get_file_as_bytes(_manifest()) == disk, "Changing %s dirties only analysis settings without writing disk or history" % field)
		controller.set_option(field, original)
		check(not c.is_project_dirty(), "Restoring saved %s clears dirty without a history operation" % field)
	controller.set_route([Vector2i(4, 2)])
	await f.analysis_done(state)
	check(a.is_dirty() and _unchanged(a, history, nodes, exported), "Route points participate in dirty tracking without editing the actor route")
	controller.set_route([Vector2i(3, 2)])
	await f.analysis_done(state)
	controller.set_rule(0, AnalysisFixture.rule("area", "node:" + ids.area, "enter", 0.7))
	check(a.is_dirty() and _unchanged(a, history, nodes, exported), "PD rule changes dirty only persisted settings")
	controller.set_rule(0, settings.rules[0])
	check(not c.is_project_dirty(), "Returning all settings to their saved values clears dirty")
	controller.run()
	for frame in 200:
		if not state.running: break
		await frames(1)
	check(not state.running and not state.paths.is_empty() and not c.is_project_dirty(), "Computing and selecting results does not dirty a saved project")
	await f.type_text(w.analysis_panel.get_node("%RiskCost"), "2.75")
	c.actions.trigger(&"project.save")
	settings = state.settings()
	check(settings.risk_cost == 2.75 and not c.is_project_dirty() and _nodes() == nodes, "Normal Save commits focused pending analysis text and reuses every node file")
	check(w.project_controller.save(), "A second UI save succeeds")
	disk = FileAccess.get_file_as_bytes(_manifest())
	check(w.project_controller.save() and FileAccess.get_file_as_bytes(_manifest()) == disk, "Unchanged UI saves preserve exact manifest bytes")
	controller.set_option("response_time", 8)
	for action in [&"project.close", &"app.quit"]:
		c.actions.trigger(action)
		await frames()
		check(f.application.unsaved_dialog.visible and f.application.unsaved_dialog.dialog_text.contains("analysis settings") and c.active == a, "%s prompts for unsaved analysis inputs" % action)
		await f.dialog_click(f.application.unsaved_dialog, f.application.unsaved_dialog.get_cancel_button())
	c.actions.trigger(&"project.revert")
	await frames()
	check(f.application.revert_dialog.visible, "Re-read confirms discarding unsaved analysis settings")
	await f.dialog_click(f.application.revert_dialog, f.application.revert_dialog.get_ok_button())
	check(c.active != a and c.active.analysis.settings() == settings and not c.is_project_dirty() and c.active.analysis.paths.is_empty(), "Re-read restores disk inputs in a new session and discards derived results")
	c.actions.trigger(&"project.close")
	await frames()
	check(c.documents.is_empty() and f.application.project_manager.visible, "A saved settings-only project closes without prompting")
	f.application.project_manager.open_project(f.folder)
	await frames()
	check(c.documents.size() == 2 and c.active.analysis.settings() == settings and c.documents[1].analysis.settings() == second and c.active.analysis.paths.is_empty() and c.active.analysis.outcome.is_empty(), "Close and reopen restore every map's inputs, without results or cached outcome")
	await _external(settings, nodes)
	await _recovery(nodes)
	await f.finish("Analysis settings UI")

func _external(settings: Dictionary, nodes: Dictionary) -> void:
	var c := f.context
	var w := f.workspace
	var a := c.active
	var value := _read()
	value.scenes[0].analysis.response_time = 19
	_write(value)
	w.project_controller.check_external_changes()
	await frames()
	check(c.active != a and c.active.analysis.options.response_time == 19 and not c.is_project_dirty() and _nodes() == nodes, "Clean analysis-only external change reloads from disk")
	a = c.active
	w.analysis_controller.set_option("response_time", 21)
	value.scenes[0].analysis.response_time = 22
	_write(value)
	var external := FileAccess.get_file_as_bytes(_manifest())
	w.project_controller.check_external_changes()
	await frames()
	check(c.active == a and a.analysis.options.response_time == 21 and a.is_dirty() and f.has_issue("EXTERNAL_CHANGE"), "Unsaved analysis settings prevent auto-reload and report the external conflict")
	var issues := c.diagnostics.all().filter(func(issue: Diagnostic) -> bool: return issue.code == "EXTERNAL_CHANGE")
	check(issues.any(func(issue: Diagnostic) -> bool: return issue.scene_uid == a.uid and issue.field == "scenes[0].analysis" and issue.file == _manifest()), "External conflict identifies the map and analysis manifest field")
	check(not w.project_controller.save() and FileAccess.get_file_as_bytes(_manifest()) == external and a.analysis.options.response_time == 21 and a.is_dirty(), "Conflicted save preserves both external disk bytes and unsaved inputs")
	w.project_controller.revert()
	await frames()
	a = c.active
	w.analysis_controller.set_option("risk_cost", 3.5)
	var before := FileAccess.get_file_as_bytes(_manifest())
	check(FileAccess.set_unix_permissions(f.folder, 320) == OK, "Make the disposable manifest directory unwritable")
	var saved := w.project_controller.save()
	var restored := FileAccess.set_unix_permissions(f.folder, 448)
	check(restored == OK and not saved and f.has_issue("WRITE_MANIFEST") and FileAccess.get_file_as_bytes(_manifest()) == before and a.analysis.options.risk_cost == 3.5 and a.is_dirty(), "Failed atomic manifest write preserves old disk and unsaved analysis settings")
	check(w.project_controller.save() and not c.is_project_dirty() and _nodes() == nodes, "Retry after restoring permissions saves the retained settings")
	# Keep the original all-field fixture for the semantic-read checks below.
	value = _read()
	value.scenes[0].analysis = settings.duplicate(true)
	_write(value)
	w.project_controller.revert()
	await frames()

func _recovery(nodes: Dictionary) -> void:
	var c := f.context
	var w := f.workspace
	var value := _read()
	value.scenes[0].analysis.rules[0].target = "node:deleted_area"
	value.scenes[0].analysis.goal = [900, -1]
	_write(value)
	w.project_controller.revert()
	await f.click(w.menu_bar.analyse_tab)
	await frames()
	check(not c.is_project_dirty() and c.diagnostics.all().is_empty() and c.active.analysis.options.goal == Vector2i(900, -1), "Out-of-grid coordinates and deleted targets load without structural diagnostics or dirtying")
	var row: AnalysisRuleRow = w.analysis_panel.rules_box.get_child(0)
	check(row.target.get_item_text(row.target.selected).contains("Invalid") and row.get_node("Invalid").text.contains("missing"), "Restored stale rule remains visible with its invalid stable reference")
	w.analysis_controller.run()
	await f.analysis_done(c.active.analysis)
	check(not c.active.analysis.running and c.active.analysis.paths.is_empty() and c.active.analysis.notice.contains("Rule target is missing"), "Analysis reports semantic input failure through the existing request validation")
	value.scenes[0].analysis.risk_cost = 0
	_write(value)
	w.project_controller.revert()
	await frames()
	var panel: ValidationPanel = w.bottom_dock.get_node("%ValidationPanel")
	var issues := panel.visible_diagnostics()
	check(c.active.analysis.settings() == AnalysisSettings.defaults() and not c.is_project_dirty() and issues.any(func(issue: Diagnostic) -> bool: return issue.code == "ANALYSIS_SETTINGS" and issue.scene_uid == c.active.uid and issue.field == "scenes[0].analysis.risk_cost" and issue.line > 0), "Malformed settings fall back per map with a located diagnostic in the actual Validation panel")
	check(c.documents[1].analysis.options.response_time == 11 and c.documents.all(func(session: DocumentSession) -> bool: return not session.is_broken()) and _nodes() == nodes, "Malformed analysis leaves other maps and all scene models intact")
	for scene: Dictionary in value.scenes: scene.erase("analysis")
	_write(value)
	var before := FileAccess.get_file_as_bytes(_manifest())
	w.project_controller.revert()
	await frames()
	check(c.documents.all(func(session: DocumentSession) -> bool: return session.analysis.settings() == AnalysisSettings.defaults()) and not c.is_project_dirty() and c.diagnostics.all().is_empty() and FileAccess.get_file_as_bytes(_manifest()) == before, "V10 without analysis opens with clean defaults and never writes on open")
	check(w.project_controller.save() and _read().scenes.all(func(scene: Dictionary) -> bool: return scene.has("analysis")) and _nodes() == nodes, "Explicit Save adds defaults for each legacy map without touching nodes")
