## Display localization must never change machine output or user data.
extends VerifySuite
const F := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
func _init() -> void: call_deferred("_run")

func _audit(path: String, failures: Array[String]) -> void:
	var han := RegEx.create_from_string("[\\x{4e00}-\\x{9fff}\\x{3000}-\\x{303f}\\x{ff00}-\\x{ffef}]")
	for file in DirAccess.get_files_at(path):
		if file.get_extension() not in ["gd", "tscn"]: continue
		var text := FileAccess.get_file_as_string(path.path_join(file))
		if file == "local_settings.gd": text = text.replace('"简体中文"', '"Chinese autonym"')
		if han.search(text) != null: failures.append(path.path_join(file))
		if path.begins_with("res://editor/core") and (text.contains("UiText.") or text.contains("TranslationServer.") or text.contains("tr(")):
			# str() and constructor names are not translation calls.
			if RegEx.create_from_string("(?:UiText\\.|TranslationServer\\.|\\btr\\()").search(text) != null: failures.append(path.path_join(file) + " translation in core")
	for folder in DirAccess.get_directories_at(path): _audit(path.path_join(folder), failures)

func _run() -> void:
	var failures: Array[String] = []
	_audit("res://editor", failures)
	check(failures.is_empty(), "English editor source, only the language autonym is exempt: " + str(failures))
	var translation: Translation = load("res://editor/i18n/zh_CN.po")
	var markers := RegEx.create_from_string("%[-+0-9.]*[sdfi]")
	var bad_entries := PackedStringArray()
	for id in translation.get_message_list():
		var translated: String = translation.get_message(id)
		if translated.is_empty() or markers.search_all(id).map(func(m: RegExMatch) -> String: return m.get_string()) != markers.search_all(translated).map(func(m: RegExMatch) -> String: return m.get_string()): bad_entries.append(id)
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
