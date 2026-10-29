## Export through the authored UI and the CLI; Python owns the requested output folder.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 1 and args[0].is_absolute_path())
	var folder := args[0]
	var f := UIFixture.new(self)
	await f.start()
	var actor := f.add_node(&"character")
	var object := f.add_node(&"object")
	var event := f.add_node(&"rule")
	var channel := f.add_node(&"signalFormatOut")

	check(f.context.edit("Python export interop", func(tx: SceneTransaction) -> void:
		tx.set_value("map", "name", "Python互操作")
		tx.set_value(actor, "controller", "formatInput")
		tx.set_value(actor, "quota", 3)
		tx.set_value(object, "name", JsonControlFixture.text())
		tx.set_value(channel, "fields", [{"key": "text", "value": ""}])
		tx.set_value(event, "when", [{"type": "every", "ticks": 1}])
		tx.set_value(event, "actions", [{"type": "signal", "target": channel, "payload": {"fields": [{"key": "text", "value": JsonControlFixture.text()}]}}])).is_empty(), "Editor interop fixture uses a valid transaction")
	check(f.workspace.project_controller.save(), "Save the UI scene before comparing CLI export")
	f.key(KEY_E, 0, true)
	await frames()
	var dialog := f.workspace.export_dialog
	check(dialog.visible, "The real Mod+E action opens the export dialog")
	dialog.current_dir = folder
	dialog.current_file = "editor.simscene.json"
	await f.dialog_click(dialog, dialog.get_ok_button())
	var target := folder.path_join("editor.simscene.json")
	check(not dialog.visible and FileAccess.file_exists(target) and FileAccess.get_file_as_string(target) == SceneExport.text(f.context.active.document), "Real file-dialog confirmation exports the complete editor scene")
	var output: Array = []
	var cli_target := folder.path_join("cli.simscene.json")
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/export_scene.gd", "--", f.folder, f.context.active.uid, cli_target], output, true)
	check(code == 0 and FileAccess.get_file_as_bytes(cli_target) == FileAccess.get_file_as_bytes(target), "The CLI exporter produces the same bytes as the actual editor UI")
	await f.finish("Python editor export interop")
