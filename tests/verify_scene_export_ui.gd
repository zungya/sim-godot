extends VerifySuite

var _counts := {"export": 0, "pending": 0, "output": 0, "notice": 0, "log": 0}

func _init() -> void: call_deferred("_run")

func _baseline(f: UIFixture) -> Dictionary:
	var session := f.context.active
	return {"dirty": f.context.is_project_dirty(), "state": session.history.state_id(), "undo": session.history.next_undo(),
		"redo": session.history.next_redo(), "saved": session.saved_state, "disk": session.disk_texts.duplicate(),
		"files": session.files.duplicate(), "fingerprint": ProjectStorage.fingerprint(f.folder), "model": f.snapshot(session.document)}

func _choose(f: UIFixture, folder: String) -> String:
	var dialog := f.workspace.export_dialog
	dialog.current_dir = folder
	var target := folder.path_join(dialog.current_file)
	await f.dialog_click(dialog, dialog.get_ok_button())
	check(not dialog.visible and FileAccess.file_exists(target), "Real FileDialog confirmation selects an export path")
	return target

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var actions := f.workspace.actions
	var menu := f.workspace.menu_bar.file_menu
	var index := menu.get_item_index(5)
	check(actions.has(&"scene.export") and not actions.is_enabled(&"scene.export") and menu.is_item_disabled(index), "Empty project disables the registered export action and menu")
	f.key(KEY_E, 0, true)
	check(not f.workspace.export_dialog.visible, "Mod+E without a document does not open a dialog")
	var session := f.add_map()
	check(f.workspace.project_controller.save(), "Save the UI export fixture")
	await frames()
	actions.triggered.connect(func(id: StringName) -> void:
		if id == &"scene.export": _counts.export += 1)
	f.context.commit_pending_requested.connect(func() -> void: _counts.pending += 1)
	f.context.output_requested.connect(func() -> void: _counts.output += 1)
	f.context.notice.connect(func(_message: String) -> void: _counts.notice += 1)
	f.context.log_message.connect(func(_message: String, _severity: StringName) -> void: _counts.log += 1)
	var folder := temp_dir("export_ui_output")
	var clean := _baseline(f)
	check(not menu.is_item_disabled(index) and menu.get_item_shortcut(index) == actions.shortcut_for(&"scene.export"), "Normal document enables the export menu and displays its shared shortcut")
	menu.popup()
	await f.menu_pick(menu, index)
	check(f.workspace.export_dialog.visible and f.workspace.export_dialog.current_file == "example.simscene.json" and _counts.export == 1
		and f.workspace.export_dialog.current_dir == f.folder.get_base_dir(),
		"Scene menu dispatches once, supplies the scene name and starts in the project parent directory")
	var target := await _choose(f, folder)
	check(_baseline(f) == clean and FileAccess.get_file_as_string(target) == SceneExport.text(session.document)
		and _counts.pending == 1 and _counts.log == 1, "Clean UI export commits pending input, logs success and preserves dirty state, history and disk baselines")
	var cli_target := folder.path_join("cli.simscene.json")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/export_scene.gd",
		"--", f.folder, session.uid, cli_target], output, true)
	check(code == 0 and FileAccess.get_file_as_string(cli_target) == FileAccess.get_file_as_string(target), "CLI and editor exports of the same saved scene are byte identical")
	f.context.edit("Unsaved one", SceneOps.rename.bind("map", "Unsaved one"))
	f.context.edit("Unsaved two", SceneOps.rename.bind("map", "Unsaved two"))
	f.context.undo()
	var dirty := _baseline(f)
	f.key(KEY_E, 0, true)
	await frames()
	check(f.workspace.export_dialog.visible and _counts.export == 2 and f.workspace.export_dialog.current_dir == folder,
		"Mod+E opens the same dialog once in 2D and retains the previously selected directory")
	var blocked: int = _counts.export
	f.key(KEY_E, 0, true)
	f.key(KEY_G)
	check(_counts.export == blocked and _baseline(f) == dirty, "The modal export dialog blocks repeated export and canvas shortcuts")
	target = await _choose(f, folder)
	check(_baseline(f) == dirty and FileAccess.get_file_as_string(target) == SceneExport.text(session.document), "Unsaved export retains both Undo and Redo entries, dirty state and saved project bytes")
	f.context.select("grid")
	await frames()
	await f.type_text(f.workspace.inspector.row_for("cell_m").number.get_line_edit(), "12.5")
	var disk := session.disk_texts.duplicate()
	check(f.workspace.project_controller.export_scene(session, target) and session.document.node("grid").props.cell_m == 12.5
		and StrictJson.parse(FileAccess.get_file_as_string(target)).value.grid.cell_m == 12.5 and session.disk_texts == disk,
		"Controller export synchronously commits the Inspector field being edited without saving the project")
	f.context.reveal(session.uid, "image")
	await frames()
	var editor := f.workspace.viewport_workspace.script_panel.editor
	var source := NodeCodec.text(session.document.node("image")).replace('"offset": [0.0, 0.0]', '"offset": [0.1, -12.25]')
	await f.type_text(editor, source)
	f.key(KEY_ENTER, 0, true)
	await frames()
	check(session.document.node("image").props.offset == Vector2(0.1, -12.25) and editor.text.contains('"offset": [0.1, -12.25]'),
		"Script applies decimal vector input and keeps the same readable canonical components")
	var before := _baseline(f)
	f.key(KEY_E, 0, true)
	await frames()
	check(f.workspace.export_dialog.visible and _counts.export == 3, "Mod+E remains available with CodeEdit focused in Script")
	await f.dialog_click(f.workspace.export_dialog, f.workspace.export_dialog.get_cancel_button())
	check(_baseline(f) == before, "Canceling export preserves the complete editor state")
	f.context.reveal(session.uid, "map")
	await frames()
	var node := NodeCodec.encode(session.document.node("map"))
	node.properties.name = "Applied on export"
	await f.type_text(editor, NodeCodec.write(node))
	var state := session.history.state_id()
	var previous := session.document.node("map")
	check(f.workspace.project_controller.export_scene(session, target) and session.drafts.is_empty() and session.history.state_id() != state
		and StrictJson.parse(FileAccess.get_file_as_string(target)).value.name == "Applied on export" and session.disk_texts == disk,
		"Export applies the current scene draft as an undoable edit before writing, leaving the disk baseline unchanged")
	f.context.undo()
	check(session.document.node("map") == previous, "Undo restores the exact model from before export applied the draft")
	await frames()
	await f.type_text(editor, "{invalid")
	before = _baseline(f)
	var content := FileAccess.get_file_as_string(target)
	var notices: int = _counts.notice
	var outputs: int = _counts.output
	check(not f.workspace.project_controller.export_scene(session, target) and _baseline(f) == before and not session.drafts.is_empty()
		and FileAccess.get_file_as_string(target) == content and _counts.notice > notices and _counts.output == outputs + 1,
		"Invalid draft aborts export, retains model/history/draft/existing file and reveals Output with a notice")
	check(not f.workspace.project_controller.export_scene(session, folder.path_join("invalid.simscene.json"))
		and not FileAccess.file_exists(folder.path_join("invalid.simscene.json")), "Invalid draft also prevents creation of a new export")
	f.workspace.script_controller.discard()
	var logs: int = _counts.log
	notices = _counts.notice
	before = _baseline(f)
	check(not f.workspace.project_controller.export_scene(session, folder.path_join("missing/out.json")) and _baseline(f) == before
		and _counts.log == logs + 1 and _counts.notice == notices + 1, "IO failure logs and notifies without changing editor or disk state")
	var broken := DocumentSession.new()
	broken.uid = SceneDocument.create("Broken", NodeTypes.spec(&"Basemap", "path").default, Vector2i(2, 2), Vector2.ZERO, Vector2(1, 0), 1.0, 1.0, 1, 1).uid
	broken.manifest_name = "Broken"
	broken.disk_texts = {"map": "{invalid"}
	f.context.add_document(broken)
	await frames()
	var dispatches: int = _counts.export
	f.key(KEY_E, 0, true)
	check(not actions.is_enabled(&"scene.export") and menu.is_item_disabled(index) and not f.workspace.export_dialog.visible
		and _counts.export == dispatches, "Broken current document disables menu and shortcut without attempting export")
	await f.finish("Scene export UI")
