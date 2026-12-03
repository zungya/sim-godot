## Two-language presentation, real language selection/restart decisions and compact layouts.
extends VerifySuite
var f: UIFixture
func _init() -> void: call_deferred("_run")

func _inside(control: Control, title: String) -> void:
	check(control.is_visible_in_tree() and control.get_viewport_rect().grow(1).encloses(control.get_global_rect()), title + " remains inside its viewport: " + str(control.get_global_rect()))

func _layout(locale: String) -> void:
	var w := f.workspace
	var settings := f.application.settings_window
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		await frames()
		settings.open(&"interface")
		await frames()
		_inside(settings.row(&"interface", &"language").option, locale + " Language " + str(size))
		check(settings.row(&"interface", &"language").option.get_item_text(0) == "English" and settings.row(&"interface", &"language").option.get_item_text(1) == "简体中文", "Language autonyms stay unchanged")
		settings.hide()
		w.new_map_dialog.show_form()
		await frames()
		_inside(w.new_map_dialog.get_ok_button(), locale + " New map " + str(size))
		check(w.new_map_dialog.size.y <= 400, "New map opens compactly on its first display in " + locale)
		_inside(w.new_map_dialog.import_button, locale + " Import choice " + str(size))
		_inside(w.new_map_dialog.create_button, locale + " Black choice " + str(size))
		for button: Button in [w.new_map_dialog.import_button, w.new_map_dialog.create_button]:
			var normal := button.get_theme_stylebox("normal")
			check(normal is StyleBoxFlat and normal.bg_color.a > 0 and normal.border_width_left > 0, "R7 map actions have a visible background and border in " + locale + " " + str(size))
			var heading: Label = button.get_parent().get_child(0)
			check(heading.theme_type_variation == &"SectionLabel", "R7 both choices have a separate section heading")
		w.new_map_dialog.hide()
		w.grid_init_window.begin(f.image_path, ImageTexture.create_from_image(Image.load_from_file(f.image_path)))
		w.grid_init_window.size = size
		await frames()
		_inside(w.grid_init_window.real_length, locale + " Calibration " + str(size))
		_inside(w.grid_init_window.create_button, locale + " Calibration button " + str(size))
		w.grid_init_window.cancel()
		f.context.select("grid")
		w.inspector_dock.set_current_index(w.inspector_dock.get_page_index(w.inspector))
		await frames()
		_inside(w.inspector, locale + " Inspector " + str(size))
		w.actions.trigger(&"mode.analyse")
		await frames()
		w.analysis_panel.get_node("Scroll").ensure_control_visible(w.analysis_panel.results)
		await frames()
		_inside(w.analysis_panel.results, locale + " Analysis " + str(size))
		var row: AnalysisRuleRow = load("res://editor/ui/panels/analysis_rule_row.tscn").instantiate()
		w.analysis_panel.rules_box.add_child(row)
		row.present(f.context.active.document, AnalysisRules.new(), {"node_type": "character", "type": "vision_enter", "target": "character", "pd": 0.2}, "")
		await frames()
		var longest := 0.0
		for index in row.kind.item_count:
			longest = maxf(longest, row.kind.get_theme_font("font").get_string_size(row.kind.get_item_text(index), HORIZONTAL_ALIGNMENT_LEFT, -1, row.kind.get_theme_font_size("font_size")).x)
		check(not row.kind.clip_text and row.kind.size.x >= longest + 24, "N2 full English rule names fit in " + locale + " " + str(size))
		row.free()
		w.actions.trigger(&"mode.canvas")
		var actors := Array(f.context.active.document.ids()).filter(func(id: String) -> bool: return f.context.active.document.node(id).type == &"character")
		var actor: String = f.add_node(&"character") if actors.is_empty() else actors[0]
		w.simulation_controller.start_simulation()
		await frames()
		_inside(w.simulation_panel, locale + " Simulation " + str(size))
		check(w.simulation_panel.status_label.text.contains("tick"), "Simulation status is displayed")
		w.simulation_controller.stop_simulation()
		f.context.select(actor)
		f.application.show_project_manager()
		await frames()
		_inside(f.application.project_manager.get_node("%CreateButton"), locale + " Project manager " + str(size))
		f.application.project_manager.open_project(f.folder)
		if f.context.active == null: f.add_map("Cancel")
		await frames()

func _language_and_restart() -> void:
	var app := f.application
	var settings := app.settings_window
	settings.open(&"interface")
	await frames()
	var option := settings.row(&"interface", &"language").option
	await f.click(option)
	await f.menu_pick(option.get_popup(), 1)
	var cfg := ConfigFile.new()
	cfg.load(app.settings_path)
	check(cfg.get_value("interface", "language") == "zh_CN" and EditorLocale.current == "en" and TranslationServer.get_locale().begins_with("en"), "Real language selection saves immediately but does not change the running locale")
	check(f.workspace.gateway_controller.arguments().slice(-2) == PackedStringArray(["--language", "en"]), "Pending language preference does not change the language passed to a new panel")
	var restarted := [0]
	app.restart_application = func() -> void: restarted[0] += 1
	await f.click(settings.get_node("%Restart/Now"))
	check(app.unsaved_dialog.visible and restarted[0] == 0, "Restart uses the unsaved-project decision")
	await f.dialog_click(app.unsaved_dialog, app.unsaved_dialog.get_cancel_button())
	check(restarted[0] == 0 and f.context.is_project_dirty(), "Cancel keeps unsaved edits and does not restart")
	await f.click(settings.get_node("%Restart/Now"))
	await f.dialog_click(app.unsaved_dialog, app.unsaved_dialog.get_ok_button())
	check(restarted[0] == 1 and not f.context.is_project_dirty(), "Save writes the project before the injected restart")
	f.add_node(&"object")
	await f.click(settings.get_node("%Restart/Now"))
	var discard: Button
	for child in app.unsaved_dialog.get_children(true):
		if child is Button and child.text == UiText.t("Discard changes and continue"): discard = child
	# Dialog buttons are nested internal controls; find by text instead of a private implementation path.
	for child in app.unsaved_dialog.find_children("*", "Button", true, false):
		if child.text == UiText.t("Discard changes and continue"): discard = child
	check(discard != null, "Normal unsaved dialog provides Discard")
	await f.dialog_click(app.unsaved_dialog, discard)
	check(restarted[0] == 2 and f.context.is_project_dirty(), "Discard reaches the injected restart without saving")
	settings.hide()

func _run() -> void:
	for locale in ["en", "zh_CN"]:
		f = UIFixture.new(self)
		await f.start(true, Vector2i(320, 240), locale)
		check(f.workspace.gateway_controller.arguments().slice(-2) == PackedStringArray(["--language", locale]), "Panel launcher inherits the active editor language")
		check(EditorLocale.current == locale, "Application initializes the saved language " + locale)
		var app := f.application
		var w := f.workspace
		var source := "Goal must differ from start"
		f.context.log_message.emit(source, &"warning")
		var issue := Diagnostic.create("ANALYSIS_INPUT", source)
		f.context.diagnostics.set_channel("i18n_probe", [issue])
		check(w.viewport_workspace.output_panel.output_label.get_parsed_text().contains(UiText.t(source)), "Output localizes shared diagnostic templates in " + locale)
		var validation := w.viewport_workspace.validation_panel
		check(validation.visible_diagnostics()[0].message == source and validation.tree.get_root().get_children()[0].get_children()[0].get_text(0).contains(UiText.t(source)), "Validation renders translated text without changing its diagnostic")
		check(w.new_map_dialog.import_button.text == "Import basemap..." and w.new_map_dialog.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_ALWAYS, "Dialog commands and authored static text use the selected language")

		check(UiText.render(SimulationSession.link_failure(SimulationLink.State.BUSY, false, 5999)) == UiText.t("A simulation is already attached to the panel."), "Link reasons are selected by status")
		var id := f.add_node(&"object")
		f.context.edit("User label", func(tx: SceneTransaction) -> void: tx.set_value(id, "name", "Cancel"))
		check(f.row(id).get_text(0) == "Cancel", "An English-looking user name is never automatically translated")
		var actor := f.add_node(&"character")
		if locale == "zh_CN":
			f.context.select(actor)
			var rejected: Array = []
			var receive := func(items: Array[Diagnostic]) -> void: rejected.assign(items)
			f.context.edit_rejected.connect(receive)
			var row := w.inspector.row_for("quota")
			await f.type_text(row.integer_edit, "invalid integer", true)
			check(not rejected.is_empty() and rejected[0].message == "%s must be an integer" % row.spec.label, "R3 form signals preserve the English diagnostic message")
			check(UiText.render(rejected[0].text).contains("整数") and w.status_bar.msg_lbl.text == UiText.render(rejected[0].text), "R3 form rejection still appears in Chinese")
			f.context.edit_rejected.disconnect(receive)

		w.actions.trigger(&"mode.analyse")
		w.analysis_controller.set_option("intruder", actor)
		w.analysis_controller.set_option("goal", Vector2i(4, 0))
		await f.click(w.analysis_panel.run_button)
		await f.analysis_done(f.context.active.analysis)
		var chain := w.left_dock.timeline_panel
		check(not chain.entries.is_empty() and UiText.render(chain.entries[0].label).begins_with("起点" if locale == "zh_CN" else "Start"), "Timeline messages are localized on the main thread")
		var panel := w.analysis_panel
		if locale == "zh_CN":
			check("/".join(AnalysisPanel.SHORT_LABELS.values().map(func(id: String) -> String: return UiText.t(id))) == "折/快/隐/脆/自", "N7 short labels are distinct from the Hide action")
			check(panel.get_node("%Strength").get_item_text(0) == "低" and panel.get_node("%Strength").get_item_text(1) == "中" and panel.get_node("%Strength").get_item_text(2) == "高" and UiText.t("Low") == "低档", "N7 strength context leaves worker warnings unchanged")
			check(panel.route_summary([{ "labels": ["selected", "stealthiest", "weakest"] }, { "labels": ["fastest"] }]) == "4 类得到 2 条路线：折中、最隐蔽、最脆弱相同。", "N7 merged routes use Chinese punctuation")
			check(panel.route_summary([{ "labels": ["selected"] }]) == "1 类得到 1 条路线，各类路线不同。", "N7 all-different sentence has Chinese punctuation")
			check(panel.get_node("%RouteTool").text == "路线" and panel.results.get_column_title(0) == "路线", "N4 UI route labels are translated without changing registry names")
		var scroll: ScrollContainer = panel.get_node("Scroll")
		scroll.ensure_control_visible(panel.get_node("%StrengthHelp"))
		await frames()
		await f.click(panel.get_node("%StrengthHelp"))
		var popup: PopupPanel = panel.get_node("%StrengthPopup")
		check(popup.visible and panel.get_node("%Heuristic").text == "Heuristic search does not guarantee an optimal route.", "Strength help opens from the adjacent ? with authored translated text")
		# Headless Popup windows are clamped to its 1×1 virtual display. Native owns geometry checks.
		if f.native:
			check(popup.size.y < 400, "Help popup stays compact rather than keeping its initial wrapping height")
			for line_id in ["Low", "Medium", "High", "Heuristic"]:
				var line: Label = panel.get_node("%" + line_id)
				check(line.get_viewport_rect().grow(1).encloses(line.get_global_rect()), "Help row fits without clipping: " + line_id + " rect=" + str(line.get_global_rect()) + " viewport=" + str(line.get_viewport_rect()) + " popup=" + str(popup.size))
		f.key(KEY_ESCAPE, 0, false, popup)
		await frames()
		check(not popup.visible, "Esc closes strength help")
		await f.click(panel.get_node("%StrengthHelp"))
		await f.pointer(Vector2(10, 80))
		check(not popup.visible, "Click outside closes strength help")
		if locale == "zh_CN":
			check(w.inspector_dock.get_node("Strip/HBox/Tabs").get_tab_title(0) == "分析" and w.left_dock.scene_dock.get_node("Strip/HBox/Tabs").get_tab_title(0) == "时间链", "N4 ordinary panel titles use their UI context")
		w.actions.trigger(&"mode.canvas")
		check(w.inspector_dock.get_node("Strip/HBox/Tabs").get_tab_title(0) == "Inspector" and w.inspector_dock.get_node("Strip/HBox/Tabs").get_tab_title(1) == "Node", "Restoring dock pages retains their authored titles")

		if locale == "en": await _language_and_restart()
		await _layout(locale)
		app.queue_free()
		await frames()
	TranslationServer.set_locale("en")
	finish("Bilingual UI", " · " + DisplayServer.get_name())
