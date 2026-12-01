## Fixed English output and registry contract; UI translation is a separate layer.
extends VerifySuite

var non_english := RegEx.create_from_string("[\\x{4e00}-\\x{9fff}\\x{3000}-\\x{303f}\\x{ff00}-\\x{ffef}]")

func _init() -> void: call_deferred("_run")

func _fixed(value: Variant, failures: Array[String], path := "") -> void:
	if value is String or value is StringName:
		if non_english.search(String(value)) != null: failures.append(path + ": " + value)
	elif value is Dictionary:
		for key: Variant in value:
			_fixed(str(key), failures, path)
			_fixed(value[key], failures, path + "." + str(key))
	elif value is Array or value is PackedStringArray:
		for index in value.size(): _fixed(value[index], failures, path + "[%d]" % index)

func _library_messages() -> void:
	var actual := {}
	for pair in [["red", "capture"], ["blue", "runner_capture"]]:
		var doc := InteractionFixture.create("capture", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
			tx.set_value("character", "name", "Alpha")
			tx.set_value("character_2", "name", "Bravo"), {"capture_catcher": pair[0]})
		var kernel := Simulation.new(SceneExport.encode(doc))
		InteractionFixture.act(kernel, {"character": "right"}, 60)
		actual[pair[1]] = kernel.elimination("character_2" if pair[0] == "red" else "character").message
	var doc := InteractionFixture.create("fps", [Vector2i.ONE, Vector2i(2, 1)], func(tx: SceneTransaction) -> void:
		tx.set_value("character", "name", "Alpha")
		tx.set_value("character_2", "name", "Bravo")
		var item := SimulationFixture.node(tx, &"object")
		tx.set_value(item, "name", "Key")
		tx.set_value(item, "position", Vector2i(2, 1)), {"fps_health": 1})
	var kernel := Simulation.new(SceneExport.encode(doc))
	InteractionFixture.act(kernel, {"character_2": "pick"}, 60)
	InteractionFixture.act(kernel, {"character": "attack"}, 120)
	actual["health"] = kernel.elimination("character_2").message
	actual["drop"] = kernel.world_events.filter(func(event: Dictionary) -> bool: return event.kind == "drop")[0].message
	var expected: Dictionary = StrictJson.parse(FileAccess.get_file_as_string("res://tests/fixtures/i18n_messages.json")).value
	check(actual == expected, "Capture, health and drop descriptions match the shared English fixture exactly")
	var failures: Array[String] = []
	_fixed(actual, failures, "library messages")
	check(failures.is_empty(), "Fixed library descriptions contain neither Han nor CJK punctuation: " + str(failures))

func _run() -> void:
	var failures: Array[String] = []
	_fixed(SceneExport.schema(), failures, "schema")
	_fixed(NodeTypes.ITEM_TYPES.keys().map(func(type: StringName) -> String: return NodeTypes.item_label(type)), failures, "node labels")
	for category in ["when", "conditions", "actions"]:
		for entry: LogicType in LogicTypes.entries(category): _fixed([entry.label, entry.template_label], failures, "logic")
	_fixed([BehaviorTreePresentation.NAMES, BehaviorTreePresentation.GROUPS, BehaviorTreePresentation.TARGET_NAMES, BehaviorTemplates.all().keys()], failures, "behavior")
	var registry := AnalysisRules.new()
	for type: String in registry.node_types(true):
		for entry: AnalysisRuleType in registry.entries(type, true): _fixed(entry.label, failures, "analysis")
	_fixed(AnalysisRules.TERRAIN_TARGETS, failures, "analysis targets")
	for category: StringName in LocalSettings.categories():
		_fixed(LocalSettings.category_label(category), failures, "settings")
		for spec: SettingSpec in LocalSettings.specs(category): _fixed(spec.label, failures, "settings")
	check(failures.is_empty(), "All externally registered names and schema text are English: " + str(failures))
	_library_messages()
	check([SimulationProtocol.VERSION, SceneExport.VERSION, NodeCodec.VERSION, ProjectStorage.VERSION] == [5, 8, 9, 10], "Text changes preserve protocol, export, node and project versions")
	var doc := AnalysisFixture.document(3, 2)
	var tx := SceneTransaction.new(doc, "User data")
	tx.set_value("map", "name", "地图「样例」（Ａ）😀")
	tx.set_value("character", "name", "角色中文😀")
	check(tx.validate().is_empty(), "Unicode user-data fixture is valid")
	tx.commit().apply(doc)
	var export_text := SceneExport.text(doc)
	check(export_text.contains("地图「样例」（Ａ）😀") and export_text.contains("角色中文😀"), "Han and CJK punctuation in user data are preserved in exported bytes")
	var previous := TranslationServer.get_locale()
	var expected := ""
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		var protocol := SimulationProtocol.new(SceneExport.encode(doc))
		var message := protocol.receive("{bad")[0]
		check(message.code == "malformed_json" and message.message == "Object keys must use double quotes", "StrictJson and protocol use a fixed English template")
		check(non_english.search(message.message) == null, "Fixed protocol messages contain neither Han nor CJK punctuation")
		var bytes := SimulationProtocol.encode(message)
		if expected.is_empty(): expected = bytes
		check(bytes == expected and SceneExport.text(doc) == export_text, "Locale cannot change protocol or user data bytes")
	TranslationServer.set_locale(previous)
	var echoed := SimulationProtocol.new(SceneExport.encode(doc)).receive('{"type":"用户数据😀"}')[0]
	check(echoed.message == "Unknown message type: 用户数据😀", "English message templates preserve echoed user input")
	finish("English output contract")
