## Settings window: shared entry points, registry-driven rows, instant saving, rejection and the running lock.
extends VerifySuite

const USER_SETTINGS := "user://settings.cfg"
const PLAIN_MODE := 420 # 0644
const EXECUTABLE_MODE := 493 # 0755

func _init() -> void: call_deferred("_run")

func _free_port() -> int:
	var tcp := TCPServer.new()
	assert(tcp.listen(0, "127.0.0.1") == OK)
	var port := tcp.get_local_port()
	tcp.stop()
	return port

func _uv() -> String:
	var output: Array = []
	OS.execute("/bin/sh", ["-c", "command -v uv"], output)
	return output[0].strip_edges() if not output.is_empty() else ""

func _program(folder: String, name: String, body: String, mode: int) -> String:
	var path := folder.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("#!/bin/sh\n" + body + "\n")
	file.close()
	FileAccess.set_unix_permissions(path, mode)
	return path

func _user_settings() -> Array:
	if not FileAccess.file_exists(USER_SETTINGS): return []
	return [FileAccess.get_modified_time(USER_SETTINGS), FileAccess.get_file_as_bytes(USER_SETTINGS)]

func _stored(path: String, key: String) -> Variant:
	var config := ConfigFile.new()
	config.load(path)
	return config.get_value("run", key) if config.has_section_key("run", key) else null

func _project_mentions(folder: String, needles: Array) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "json": continue
		var text := FileAccess.get_file_as_string(folder.path_join(file))
		for needle: String in needles:
			if text.contains(needle): found.append(folder.path_join(file) + ": " + needle)
	for child in DirAccess.get_directories_at(folder): found.append_array(_project_mentions(folder.path_join(child), needles))
	return found

func _registry(f: UIFixture) -> void:
	var c := f.context
	var window := f.application.settings_window
	var titles := PackedStringArray()
	for index in window.category_list.item_count: titles.append(window.category_list.get_item_text(index))
	var labels := PackedStringArray()
	for category in LocalSettings.categories(): labels.append(LocalSettings.category_label(category))
	var rows_match := true
	for category in LocalSettings.categories():
		for spec in LocalSettings.specs(category):
			var row := window.row(category, spec.key)
			rows_match = rows_match and row != null and row.get_node("Title").text == spec.label and row.get_node("Hint").text == spec.hint
	check(titles == labels and titles == PackedStringArray(["Run", "Interface"]) and rows_match, "Categories and rows are generated from the LocalSettings registry")
	var demo := SettingSpec.new(&"demo_port", &"port", 6000, "演示端口")
	demo.hint = "只用于验证登记"
	var demo_specs: Array[SettingSpec] = [demo]
	LocalSettings.CATEGORIES[&"demo"] = {"label": "演示", "settings": demo_specs}
	var probe_context := EditorContext.new()
	probe_context.settings.path = temp_dir("settings_registry").path_join("settings.cfg")
	var probe: SettingsWindow = load("res://editor/ui/settings/settings_window.tscn").instantiate()
	root.add_child(probe)
	probe.bind(probe_context)
	probe.open(&"demo")
	await frames()
	var demo_row := probe.row(&"demo", &"demo_port")
	check(probe.category_list.item_count == 3 and probe.category_list.get_item_text(2) == "演示" and probe.current_category() == &"demo"
		and probe.page_title.text == "演示" and demo_row.visible and demo_row.port_edit.visible and demo_row.port_edit.text == "6000"
		and not probe.row(&"run", &"uv_path").visible, "A newly registered category gets its own list entry and rows without window changes")
	var list := probe.category_list
	await f.pointer(list.get_global_rect().position + list.get_item_rect(0).get_center(), probe)
	check(probe.current_category() == &"run" and probe.row(&"run", &"sim_port").visible and not demo_row.visible, "Clicking a category shows only that category's rows")
	probe.free()
	probe_context.free()
	LocalSettings.CATEGORIES.erase(&"demo")
	await frames()
	check(c.settings.value(&"run", &"sim_port") == 5577, "Removing the probe category leaves the editor settings untouched")

func _entries(f: UIFixture) -> void:
	var w := f.workspace
	var window := f.application.settings_window
	check(f.application.find_children("*", "SettingsWindow", true, false).size() == 1 and w.get_node_or_null("SimulationPortDialog") == null
		and not ResourceLoader.exists("res://editor/ui/workspace/simulation_port_dialog.tscn"), "The application has one settings window and no external port dialog")
	var menu := w.menu_bar.project_menu
	var index := menu.get_item_index(4)
	check(menu.get_item_text(index) == "Settings..." and not menu.is_item_disabled(index) and menu.get_item_shortcut(index) == w.actions.shortcut_for(&"app.settings")
		and w.actions.shortcut_for(&"app.settings").events[0].keycode == KEY_COMMA, "Project menu lists 设置… with the shared Mod+, shortcut")
	menu.position = Vector2i(60, 40)
	menu.popup()
	await f.menu_pick(menu, index)
	check(window.visible and window.current_category() == &"run", "Project menu 设置… opens the settings window")
	window.hide()
	await f.click(w.fs_panel.filter_edit)
	f.key(KEY_COMMA, 0, true)
	await frames()
	check(window.visible and window.current_category() == &"run", "Mod+, opens the same window, even from a text field")
	window.hide()
	var run_menu := w.menu_bar.run_menu
	index = run_menu.get_item_index(4)
	check(run_menu.get_item_text(index) == "Run Settings..." and not run_menu.is_item_disabled(index), "Run menu lists 运行设置…")
	run_menu.position = Vector2i(300, 40)
	run_menu.popup()
	await f.menu_pick(run_menu, index)
	check(window.visible and window.current_category() == &"run" and window.row(&"run", &"sim_port").visible, "Run menu 运行设置… opens the run category")

func _port(f: UIFixture) -> int:
	var c := f.context
	var row := f.application.settings_window.row(&"run", &"sim_port")
	for value in ["0", "65536", "1.5", "abc", "", "5577x"]:
		await f.type_text(row.port_edit, value, true)
		check(row.port_edit.text == "5577" and c.simulation_port == 5577 and not FileAccess.file_exists(c.settings.path)
			and row.message_label.visible and row.message_label.text.contains("1 to 65535") and row.message_label.has_theme_color_override("font_color"),
			"Port form rejects without clamping, restores the stored value and explains why: " + value)
	var port := _free_port()
	await f.type_text(row.port_edit, str(port), true)
	check(c.simulation_port == port and c.settings.value(&"run", &"sim_port") == port and _stored(c.settings.path, "sim_port") == port
		and row.message_label.text == "Saved." and not row.message_label.has_theme_color_override("font_color"), "A valid port is saved at once and used by the next run")
	var second := _free_port()
	await f.type_text(row.port_edit, str(second))
	await f.click(f.application.settings_window.row(&"run", &"uv_path").path_edit)
	check(c.simulation_port == second and _stored(c.settings.path, "sim_port") == second, "Leaving the field saves the typed port without a confirm button")
	var window := f.application.settings_window
	var third := _free_port()
	await f.type_text(row.port_edit, str(third))
	window.hide()
	await frames()
	check(c.simulation_port == third and _stored(c.settings.path, "sim_port") == third, "Closing the window commits the port that was still being typed")
	window.open(&"run")
	await frames()
	check(row.port_edit.text == str(third) and not row.message_label.visible, "Reopening shows the stored port without the earlier result")
	return third

func _uv_path(f: UIFixture, uv: String) -> void:
	var c := f.context
	var window := f.application.settings_window
	var row := window.row(&"run", &"uv_path")
	var folder := temp_dir("settings_programs")
	var cases := {
		"uv": "absolute path",
		"/nonexistent/sim-front/uv": "File not found",
		folder: "directory",
		_program(folder, "plain", "echo 'uv 0.0.0'", PLAIN_MODE): "not executable",
		_program(folder, "other", "echo hello", EXECUTABLE_MODE): "output \"hello\"",
		_program(folder, "failing", "exit 3", EXECUTABLE_MODE): "exited with code 3",
		_program(folder, "silent", "exit 0", EXECUTABLE_MODE): "no output",
		_program(folder, "slow", "exec sleep 30", EXECUTABLE_MODE): "seconds",
	}
	var mismatched := PackedStringArray()
	for value: String in cases:
		await f.type_text(row.path_edit, value, true)
		if row.path_edit.text != "" or c.settings.value(&"run", &"uv_path") != "" or _stored(c.settings.path, "uv_path") != null \
				or not row.message_label.text.contains(cases[value]) or not row.message_label.has_theme_color_override("font_color"):
			mismatched.append(value + " → " + row.message_label.text)
	check(mismatched.is_empty(), "uv path rejects relative, missing, folder, non-executable, non-uv, failing, silent and hanging programs with the reason: " + str(mismatched))
	await f.type_text(row.path_edit, uv, true)
	check(c.settings.value(&"run", &"uv_path") == uv and _stored(c.settings.path, "uv_path") == uv and row.message_label.text.begins_with("Saved: uv "),
		"Typing the real uv path runs --version and saves it at once")
	await f.type_text(row.path_edit, "", true)
	check(c.settings.value(&"run", &"uv_path") == "" and _stored(c.settings.path, "uv_path") == "" and row.message_label.text == "Saved.", "Clearing the uv path saves it as unset")
	await f.click(row.browse_button)
	var dialog := window.program_dialog
	check(dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE and dialog.access == FileDialog.ACCESS_FILESYSTEM, "选择… opens a filesystem file picker")
	dialog.current_dir = folder
	await f.type_text(dialog.get_line_edit(), "other", true)
	check(not dialog.visible and c.settings.value(&"run", &"uv_path") == "" and row.message_label.text.contains("Not uv"), "A picked file passes the same check as typed text")
	await f.click(row.browse_button)
	dialog.current_dir = uv.get_base_dir()
	await f.type_text(dialog.get_line_edit(), uv.get_file(), true)
	check(not dialog.visible and c.settings.value(&"run", &"uv_path") == uv and row.path_edit.text == uv and row.message_label.text.begins_with("Saved: uv "),
		"Picking uv in the file dialog saves it at once")

func _storage(f: UIFixture, port: int, uv: String) -> void:
	var c := f.context
	var restarted := LocalSettings.new()
	restarted.path = c.settings.path
	check(restarted.load_file().is_empty() and restarted.value(&"run", &"sim_port") == port and restarted.value(&"run", &"uv_path") == uv,
		"A restarted editor reads both values from the machine-local file")
	check(f.workspace.project_controller.save(), "Save the project after changing local settings")
	var leaked := _project_mentions(f.folder, ["uv_path", "sim_port", uv])
	var exported := SceneExport.text(c.active.document)
	check(leaked.is_empty() and not exported.contains("uv_path") and not exported.contains("sim_port") and not exported.contains(uv),
		"Local settings never enter project files or the scene export: " + str(leaked))
	var logs: Array[String] = []
	var record := func(message: String, _severity: StringName) -> void: logs.append(message)
	c.log_message.connect(record)
	f.write(c.settings.path, "[run]\nexternal_port=6000\nsim_port=0\nuv_path=5\n\n[other]\nkept=1\n")
	c.load_settings()
	check(c.simulation_port == 5577 and c.settings.value(&"run", &"uv_path") == "" and logs.size() == 4 and logs[0].contains("[run] external_port") and logs[1].contains("Simulation port") and logs[2].contains("uv path")
		and logs[3].contains("[other] kept"), "The renamed external_port, invalid and unregistered stored entries are reported, not clamped, and defaults stay in use: " + str(logs))
	check(c.set_setting(&"run", &"sim_port", port).is_empty() and _stored(c.settings.path, "sim_port") == port and _stored(c.settings.path, "uv_path") == 5
		and FileAccess.get_file_as_string(c.settings.path).contains("kept=1"), "Saving one setting keeps the other stored entries as they were")
	c.log_message.disconnect(record)
	f.write(c.settings.path, "[run]\nsim_port=%d\nuv_path=\"%s\"\n" % [port, uv])
	c.load_settings()
	check(c.simulation_port == port and c.settings.value(&"run", &"uv_path") == uv, "Restore valid isolated settings")

func _lock(f: UIFixture, port: int) -> void:
	var c := f.context
	var w := f.workspace
	var window := f.application.settings_window
	window.hide()
	await f.click(w.menu_bar.run_button)
	check(c.simulation != null, "The fixture map starts running")
	w.actions.trigger(&"simulation.settings")
	await frames()
	var port_row := window.row(&"run", &"sim_port")
	var uv_row := window.row(&"run", &"uv_path")
	var lock := c.setting_lock(&"run", &"sim_port")
	check(window.visible and not port_row.port_edit.editable and port_row.message_label.text == lock and lock.contains("running")
		and uv_row.path_edit.editable and not uv_row.browse_button.disabled, "While running the port row is read-only with the reason; the uv path stays editable")
	check(c.set_setting(&"run", &"sim_port", _free_port()) == lock and c.simulation_port == port and _stored(c.settings.path, "sim_port") == port,
		"The context refuses a running port change even without the form")
	await f.click(w.menu_bar.stop_button)
	check(c.simulation == null and port_row.port_edit.editable and not port_row.message_label.visible, "Ending the run unlocks the port row at once")

func _project_manager(f: UIFixture, port: int) -> void:
	var app := f.application
	var window := app.settings_window
	window.hide()
	await f.click(app.get_node("%BackButton"))
	check(app.project_manager.visible and f.context.project_root.is_empty(), "Back returns to the project manager")
	await f.click(app.project_manager.get_node("%SettingsButton"))
	check(window.visible and window.current_category() == &"run", "The project manager 设置 button opens the same window without a project")
	var row := window.row(&"run", &"sim_port")
	var next := _free_port()
	await f.type_text(row.port_edit, str(next), true)
	check(f.context.simulation_port == next and _stored(f.context.settings.path, "sim_port") == next, "Settings can be changed with no project open")
	window.hide()
	f.key(KEY_COMMA, 0, true)
	await frames()
	check(window.visible, "Mod+, also opens settings on the project manager page")
	window.hide()
	check(f.context.set_setting(&"run", &"sim_port", port).is_empty(), "Restore the isolated port")

func _run() -> void:
	var user_before := _user_settings()
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	check(LocalSettings.new().path == USER_SETTINGS and LocalSettings.PATH == USER_SETTINGS, "Editor settings live in user://settings.cfg")
	c.settings.path = temp_dir("settings_ui").path_join("settings.cfg")
	c.load_settings()
	check(c.simulation_port == 5577 and c.settings.value(&"run", &"uv_path") == "" and not FileAccess.file_exists(c.settings.path),
		"Absent local settings use the registered defaults without creating a file")
	var uv := _uv()
	check(not uv.is_empty(), "uv is on PATH, as the default verification requires")
	await _registry(f)
	await _entries(f)
	var port := await _port(f)
	await _uv_path(f, uv)
	await _storage(f, port, uv)
	await _lock(f, port)
	await _project_manager(f, port)
	for size in [Vector2i(1440, 900), Vector2i(960, 600)]:
		root.size = size
		f.application.settings_window.open(&"run")
		await frames()
		var window := f.application.settings_window
		check(root.get_visible_rect().grow(1).encloses(Rect2(window.position, window.size)), "The settings window fits a %d × %d editor" % [size.x, size.y])
		window.hide()
	root.size = Vector2i(1440, 900)
	check(_user_settings() == user_before, "Verification never changes the real user://settings.cfg")
	await f.finish("Settings window")
