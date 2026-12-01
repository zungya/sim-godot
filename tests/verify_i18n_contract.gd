## Fixed English output and registry contract; UI translation is a separate layer.
extends VerifySuite

var han := RegEx.create_from_string("[一-鿿]")

func _init() -> void: call_deferred("_run")

func _fixed(value: Variant, failures: Array[String], path := "") -> void:
	if value is String or value is StringName:
		if han.search(String(value)) != null: failures.append(path + ": " + value)
	elif value is Dictionary:
		for key: Variant in value:
			_fixed(str(key), failures, path)
			_fixed(value[key], failures, path + "." + str(key))
	elif value is Array or value is PackedStringArray:
		for index in value.size(): _fixed(value[index], failures, path + "[%d]" % index)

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
	check([SimulationProtocol.VERSION, SceneExport.VERSION, NodeCodec.VERSION, ProjectStorage.VERSION] == [5, 8, 9, 10], "Text changes preserve protocol, export, node and project versions")
	var doc := AnalysisFixture.document(3, 2)
	var tx := SceneTransaction.new(doc, "User data")
	tx.set_value("map", "name", "地图😀")
	tx.set_value("character", "name", "角色中文😀")
	check(tx.validate().is_empty(), "Unicode user-data fixture is valid")
	tx.commit().apply(doc)
	var export_text := SceneExport.text(doc)
	check(export_text.contains("地图😀") and export_text.contains("角色中文😀"), "User data is preserved in exported bytes")
	var previous := TranslationServer.get_locale()
	var expected := ""
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		var protocol := SimulationProtocol.new(SceneExport.encode(doc))
		var message := protocol.receive("{bad")[0]
		check(message.code == "malformed_json" and message.message == "Object keys must use double quotes", "StrictJson and protocol use a fixed English template")
		var bytes := SimulationProtocol.encode(message)
		if expected.is_empty(): expected = bytes
		check(bytes == expected and SceneExport.text(doc) == export_text, "Locale cannot change protocol or user data bytes")
	TranslationServer.set_locale(previous)
	var echoed := SimulationProtocol.new(SceneExport.encode(doc)).receive('{"type":"用户数据😀"}')[0]
	check(echoed.message == "Unknown message type: 用户数据😀", "English message templates preserve echoed user input")
	finish("English output contract")
