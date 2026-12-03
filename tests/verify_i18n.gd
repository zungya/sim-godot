## Display localization must never change machine output or user data.
extends VerifySuite
const F := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
func _init() -> void: call_deferred("_run")

func _diagnostic_calls(source: String) -> bool:
	for call in RegEx.create_from_string("(?:Diagnostic\\.create|AnalysisRules\\.issue|input_rejected\\.emit|\\.reject_form)\\(").search_all(source):
		var depth := 1
		var quote := ""
		var escaped := false
		var end: int = call.get_end()
		while end < source.length() and depth > 0:
			var ch := source[end]
			if not quote.is_empty():
				if escaped: escaped = false
				elif ch == "\\": escaped = true
				elif ch == quote: quote = ""
			elif ch in ['"', "'"]: quote = ch
			elif ch == "(": depth += 1
			elif ch == ")": depth -= 1
			end += 1
		if source.substr(call.get_end(), end - call.get_end()).contains("UiText."): return false
	return true

func _audit(path: String, failures: Array[String]) -> void:
	var han := RegEx.create_from_string("[\\x{4e00}-\\x{9fff}\\x{3000}-\\x{303f}\\x{ff00}-\\x{ffef}]")
	for file in DirAccess.get_files_at(path):
		if file.get_extension() not in ["gd", "tscn"]: continue
		var text := FileAccess.get_file_as_string(path.path_join(file))
		if not _diagnostic_calls(text): failures.append(path.path_join(file) + " translated diagnostic construction")
		if file.get_extension() == "tscn" and text.contains("theme_override_font_sizes/"): failures.append(path.path_join(file) + " local font size")
		if file == "local_settings.gd": text = text.replace('"简体中文"', '"Chinese autonym"')
		if han.search(text) != null: failures.append(path.path_join(file))
		if path.begins_with("res://editor/core") and (text.contains("UiText.") or text.contains("TranslationServer.") or text.contains("tr(")):
			# str() and constructor names are not translation calls.
			if RegEx.create_from_string("(?:UiText\\.|TranslationServer\\.|\\btr\\()").search(text) != null: failures.append(path.path_join(file) + " translation in core")
	for folder in DirAccess.get_directories_at(path): _audit(path.path_join(folder), failures)

func _diagnostic(issue: Diagnostic, expected: String) -> void:
	check(issue != null and issue.message == expected, "R3 canonical English diagnostic: " + expected)
	check(UiText.render(issue.text) != expected and RegEx.create_from_string("[\\x{4e00}-\\x{9fff}]").search(UiText.render(issue.text)) != null, "R3 diagnostic renders Chinese: " + issue.code)

func _diagnostic_sources() -> void:
	TranslationServer.set_locale("zh_CN")
	var doc := AnalysisFixture.document(3, 2)
	var project := SimulationFixture.project(self, [doc])
	var context := EditorContext.new()
	root.add_child(context)
	var controller := ProjectController.new()
	root.add_child(controller)
	controller.setup(context)
	controller.open(project)
	var session := context.active
	var source := NodeCodec.text(session.document.node("character"))
	session.drafts.set_text("character", source + " ", source)
	var errors := context.edit("Refuse removal", func(tx: SceneTransaction) -> void: tx.remove_node("character"))
	_diagnostic(errors[0], 'Node "character" has unapplied drafts. Apply or discard them before removal.')
	session.drafts.clear()
	var changed := NodeCodec.encode(session.document.node("character"))
	changed.id = "different_identity"
	session.drafts.set_text("character", NodeCodec.write(changed), source)
	errors = context.validate_drafts(session)
	_diagnostic(errors.filter(func(issue: Diagnostic) -> bool: return issue.code == "IMMUTABLE_IDENTITY")[0], "Node text cannot change id, type or parent")

	session.drafts.clear()
	session.drafts.set_text("character", source + " ", source)
	context.edit("Edit behind draft", func(tx: SceneTransaction) -> void: tx.set_value("character", "name", "Changed"))
	errors = context.validate_drafts(session)
	_diagnostic(errors.filter(func(issue: Diagnostic) -> bool: return issue.code == "SOURCE_CONFLICT")[0], "The node changed after the draft was created. Discard the draft or preserve its contents separately.")
	session.drafts.clear()

	context.analysis_active = true
	_diagnostic(context.locked_error()[0], "Analyse is read-only. Switch to 2D or Script to edit the map.")
	context.analysis_active = false
	context.simulation = SimulationSession.new(SceneExport.encode(session.document))
	_diagnostic(context.locked_error()[0], "Cannot edit a scene while running. End the simulation first.")
	context.simulation.stop()
	context.simulation = null

	var external := project.path_join(session.files.map)
	var file := FileAccess.open(external, FileAccess.WRITE)
	file.store_string(session.disk_texts.map + " ")
	file.close()
	controller.check_external_changes()
	_diagnostic(context.diagnostics.all().filter(func(issue: Diagnostic) -> bool: return issue.code == "EXTERNAL_CHANGE")[0], "Project files changed externally. Reload before saving.")
	controller.free()
	context.free()

	var cache := BasemapCache.new()
	var missing := temp_dir("i18n_missing_asset")
	_diagnostic(cache.load(missing, doc), "Cannot read basemap asset.")
	var path: String = missing.path_join(doc.node("image").props.path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("wrong hash")
	file.close()
	_diagnostic(cache.load(missing, doc), "Basemap content does not match the filename hash.")
	var unsafe := temp_dir("i18n_unsafe_asset")
	var output: Array = []
	check(OS.execute("/bin/ln", ["-s", missing.path_join("assets"), unsafe.path_join("assets")], output, true) == 0, "Create an isolated escaping asset symlink")
	_diagnostic(cache.load(unsafe, doc), "Unsafe basemap asset path.")
	var png := temp_dir("i18n_asset_size").path_join("source.png")
	Image.create(2, 2, false, Image.FORMAT_RGBA8).save_png(png)
	var asset := ProjectStorage.import_asset(missing, png)
	var tx := SceneTransaction.new(doc, "Different asset size")
	tx.set_value("image", "path", asset.relative_path)
	check(tx.validate().is_empty(), "Size mismatch is an IO diagnostic, not an invalid model")
	tx.commit().apply(doc)
	_diagnostic(cache.load(missing, doc), "Basemap dimensions do not match the scene declaration.")

	var worker := AnalysisWorker.new()
	worker.start_thread = func(_thread: Thread, _action: Callable) -> Error: return ERR_CANT_CREATE
	worker.start(SceneAnalysis.new().create_task(doc, {"goal": Vector2i(2, 1)}))
	var failed: Dictionary = worker.poll()
	_diagnostic(failed.result.diagnostics[0], "Cannot start analysis thread: " + error_string(ERR_CANT_CREATE))
	worker.complete()
	TranslationServer.set_locale("en")

func _run() -> void:
	_diagnostic_sources()
	var failures: Array[String] = []
	_audit("res://editor", failures)
	check(failures.is_empty(), "English editor source, only the language autonym is exempt: " + str(failures))
	var translation: Translation = load("res://editor/i18n/zh_CN.po")
	var impossible := RegEx.create_from_string("\\{[A-Za-z_][^{}]*\\}")
	check(Array(translation.get_message_list()).all(func(id: String) -> bool: return impossible.search(id) == null), "N9 editor catalog has no unmatchable Python f-string entries")
	check(translation.get_message("Open") == "打开" and translation.get_message("OK") == "确定", "N9 cleanup retains implicit Godot dialog translations")
	var markers := RegEx.create_from_string("%[-+0-9.]*[sdfi]")
	var bad_entries := PackedStringArray()
	for id in translation.get_message_list():
		var parts: PackedStringArray = String(id).split(String.chr(4))
		var source: String = parts[-1]
		var translated: String = translation.get_message(source, parts[0] if parts.size() == 2 else "")
		if translated.is_empty() or markers.search_all(source).map(func(m: RegExMatch) -> String: return m.get_string()) != markers.search_all(translated).map(func(m: RegExMatch) -> String: return m.get_string()): bad_entries.append(id)
	check(bad_entries.is_empty(), "Every catalog entry is translated with unchanged ordered format markers: " + str(bad_entries))
	var setting: SettingSpec = LocalSettings.specs(&"interface")[0]
	check(setting.default == "en" and setting.options == PackedStringArray(["en", "zh_CN"]) and not setting.parse("fr").ok and not setting.check(1).is_empty(), "Language is an explicit two-option setting with an English default")
	var settings := LocalSettings.new()
	settings.path = temp_dir("i18n_defaults").path_join("settings.cfg")
	TranslationServer.set_locale("zh_CN") # Simulate the OS-selected locale before application startup.
	settings.load_file()
	EditorLocale.initialize(settings)
	check(TranslationServer.get_locale().begins_with("en") and not FileAccess.file_exists(settings.path), "Missing file overrides the system locale without writing a file")
	var cfg := ConfigFile.new()
	cfg.set_value("run", "sim_port", 5999)
	cfg.save(settings.path)
	var bytes := FileAccess.get_file_as_bytes(settings.path)
	TranslationServer.set_locale("zh_CN")
	settings.load_file()
	EditorLocale.initialize(settings)
	check(TranslationServer.get_locale().begins_with("en") and FileAccess.get_file_as_bytes(settings.path) == bytes, "Missing language entry defaults to English without rewriting settings")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202
	var data := F.generate(8, 6, 2, 1, 1, rng, 1, [1, 2], true)
	var doc: SceneDocument = data.doc
	var tx := SceneTransaction.new(doc, "User names")
	tx.set_value(data.intruder, "name", "Cancel 保存😀")
	tx.commit().apply(doc)
	var project := SimulationFixture.project(self, [doc])
	var command: Array = []
	OS.execute("/bin/sh", ["-c", "command -v uv"], command)
	var uv: String = command[0].strip_edges()
	var expected_record := PackedByteArray()
	var expected: Dictionary = {}
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		var options := {"intruder": data.intruder, "goal": data.goal, "strength": "low"}
		var stepped := SceneAnalysis.new().create_task(doc, options, F.rules())
		var result := stepped.run()
		var worker := AnalysisWorker.new()
		worker.start(SceneAnalysis.new().create_task(doc.overlay({}, []), options, F.rules()))
		var state: Dictionary = worker.poll()
		while not state.done:
			await frames(1)
			state = worker.poll()
		var folder := temp_dir("i18n_results")
		check(AnalysisResultWriter.save(folder.path_join("step.json"), result) == AnalysisResultWriter.save(folder.path_join("thread.json"), state.result), "Thread/step full results are byte-identical in " + locale)
		worker.complete()
		stepped.release_workspace()
		var loaded := ProjectStorage.load_project(project)
		check(ProjectStorage.save_project(project, loaded.scenes, loaded.current_scene, loaded.fingerprint).ok, "Project saves in " + locale)
		var record := folder.path_join("record.jsonl")
		var output: Array = []
		check(OS.execute(uv, ["run", "--project", ProjectSettings.globalize_path("res://pysim"), "--locked", "python", ProjectSettings.globalize_path("res://tests/helpers/i18n_record_probe.py"), record], output, true) == 0, "Real journal writes in " + locale)
		var record_bytes := FileAccess.get_file_as_bytes(record)
		if expected_record.is_empty(): expected_record = record_bytes
		check(record_bytes == expected_record and not record_bytes.is_empty(), "Record v2 bytes are identical across editor languages")
		var protocol := SimulationProtocol.new(SceneExport.encode(doc))
		var actual := {"schema": StrictJson.stringify(SceneExport.schema()), "export": SceneExport.text(doc), "node": NodeCodec.encode(doc.node(data.intruder)), "protocol": SimulationProtocol.encode(protocol.hello()), "result": FileAccess.get_file_as_bytes(folder.path_join("step.json")), "files": ProjectStorage.fingerprint(project)}
		if expected.is_empty(): expected = actual
		check(actual == expected, "Schema, export, node, protocol and analysis bytes are language independent")
		var message := TextMessage.make('Step %d (tick %s): %s', [2, "1.5", TextMessage.make('"%s" %s', ["Cancel 保存😀", TextMessage.make("moving up")])])
		check(UiText.render(message).contains("Cancel 保存😀"), "Structured messages preserve user arguments")
		if locale == "zh_CN":
			check(UiText.t("Cancel") == "取消" and UiText.render(message).contains("第 2 步") and UiText.core('File not found: /tmp/Save').contains("/tmp/Save"), "Chinese catalog covers commands, worker messages and shared diagnostics")
			check(UiText.t("Quota") == "Quota" and UiText.t("Increase on path") == "Increase on path", "Professional labels remain English")
	var cli: Array = []
	check(OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--language", "zh_CN", "-s", "res://tools/dump_schema.gd"], cli, true) == 0, "CLI runs with a Chinese engine locale")
	check(not cli.is_empty() and cli[0].contains('"format": "sim-schema"') and not RegEx.create_from_string("[\\x{4e00}-\\x{9fff}]").search(cli[0]), "CLI schema and labels remain English with a Chinese engine locale")
	TranslationServer.set_locale("en")
	finish("UI language contract")
