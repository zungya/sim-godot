## Machine-local preferences by registered category; never part of a project, scene or export.
## A new category or setting is one registry entry; the settings window and the file read only this table.
class_name LocalSettings extends RefCounted

const PATH := "user://settings.cfg"
static var CATEGORIES := {
	&"run": {"label": "Run", "settings": _run_settings()},
	&"interface": {"label": "Interface", "settings": _interface_settings()},
}
var path := PATH
var _values := {}

static func _interface_settings() -> Array[SettingSpec]:
	var language := SettingSpec.new(&"language", &"option", "en", "Language")
	language.options = PackedStringArray(["en", "zh_CN"])
	language.option_labels = PackedStringArray(["English", "简体中文"])
	language.hint = "Restart for language changes to take effect."
	return [language]

static func _run_settings() -> Array[SettingSpec]:
	var port := SettingSpec.new(&"sim_port", &"port", 5577, "Simulation port")
	port.hint = "Simulation port used by the editor for formatInput maps (1-65535). The editor also passes this port to panels it starts."
	port.locked_while_running = true
	var uv := SettingSpec.new(&"uv_path", &"program", "", "uv path")
	uv.program = "uv"
	uv.hint = uv_hint(OS.get_name())
	return [port, uv]

static func uv_hint(platform: String) -> String:
	match platform:
		"Windows": return "Absolute path to the uv executable used to start the monitoring panel, e.g. C:/Users/<name>/.local/bin/uv.exe. Changes apply the next time the panel starts."
		"macOS": return "Absolute path to the uv executable used to start the monitoring panel, e.g. /opt/homebrew/bin/uv. Changes apply the next time the panel starts."
		_: return "Absolute path to the uv executable used to start the monitoring panel, e.g. /usr/local/bin/uv. Changes apply the next time the panel starts."

static func categories() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(CATEGORIES.keys())
	return result

static func category_label(category: StringName) -> String:
	return CATEGORIES[category].label

static func specs(category: StringName) -> Array[SettingSpec]:
	return CATEGORIES[category].settings

static func spec(category: StringName, key: StringName) -> SettingSpec:
	if not CATEGORIES.has(category): return null
	for setting in specs(category):
		if setting.key == key: return setting
	return null

func _init() -> void:
	_reset()

func value(category: StringName, key: StringName) -> Variant:
	return _values[category][key]

## Reads the file again; each invalid or unregistered entry is reported and the registered default stays in use.
func load_file() -> PackedStringArray:
	_reset()
	if not FileAccess.file_exists(path): return PackedStringArray()
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK: return PackedStringArray(["Cannot read local settings %s: %s" % [path, error_string(result)]])
	var messages := PackedStringArray()
	for section in config.get_sections():
		for key in config.get_section_keys(section):
			var setting := spec(StringName(section), StringName(key))
			if setting == null:
				messages.append("Local settings %s contain unregistered entry [%s] %s; ignored." % [path, section, key])
				continue
			var stored: Variant = config.get_value(section, key)
			var issue := setting.check(stored)
			if issue.is_empty(): _values[StringName(section)][setting.key] = stored
			else: messages.append("Local setting \"%s\" is invalid (%s); using default %s." % [setting.label, issue, "Not set" if str(setting.default).is_empty() else str(setting.default)])
	return messages

## Persists one value that already passed SettingSpec.parse; other entries in the file stay as they were.
func write(category: StringName, key: StringName, new_value: Variant) -> String:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		var loaded := config.load(path)
		if loaded != OK: return "Cannot read local settings %s (%s); changes were not saved." % [path, error_string(loaded)]
	config.set_value(String(category), String(key), new_value)
	var result := config.save(path)
	if result != OK: return "Cannot save local settings %s: %s" % [path, error_string(result)]
	_values[category][key] = new_value
	return ""

func _reset() -> void:
	_values.clear()
	for category in CATEGORIES:
		_values[category] = {}
		for setting in specs(category): _values[category][setting.key] = setting.default
