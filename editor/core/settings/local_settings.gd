## Machine-local preferences by registered category; never part of a project, scene or export.
## A new category or setting is one registry entry; the settings window and the file read only this table.
class_name LocalSettings extends RefCounted

const PATH := "user://settings.cfg"
static var CATEGORIES := {
	&"run": {"label": "Run", "settings": _run_settings()},
}
var path := PATH
var _values := {}

static func _run_settings() -> Array[SettingSpec]:
	var port := SettingSpec.new(&"sim_port", &"port", 5577, "Simulation port")
	port.hint = "运行有 formatInput 角色的地图时，编辑器接入本机监控面板的这个端口（1–65535）；编辑器启动面板时也把它交给面板。"
	port.locked_while_running = true
	var uv := SettingSpec.new(&"uv_path", &"program", "", "uv path")
	uv.program = "uv"
	uv.hint = "启动监控面板所用的 uv 可执行文件绝对路径，例如 /opt/homebrew/bin/uv；修改在下次启动面板时生效。"
	return [port, uv]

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
	if result != OK: return PackedStringArray(["无法读取本机设置 %s：%s" % [path, error_string(result)]])
	var messages := PackedStringArray()
	for section in config.get_sections():
		for key in config.get_section_keys(section):
			var setting := spec(StringName(section), StringName(key))
			if setting == null:
				messages.append("本机设置 %s 含未登记的项 [%s] %s，已忽略。" % [path, section, key])
				continue
			var stored: Variant = config.get_value(section, key)
			var issue := setting.check(stored)
			if issue.is_empty(): _values[StringName(section)][setting.key] = stored
			else: messages.append("本机设置「%s」无效（%s），使用默认值 %s。" % [setting.label, issue, "未设置" if str(setting.default).is_empty() else str(setting.default)])
	return messages

## Persists one value that already passed SettingSpec.parse; other entries in the file stay as they were.
func write(category: StringName, key: StringName, new_value: Variant) -> String:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		var loaded := config.load(path)
		if loaded != OK: return "无法读取本机设置 %s（%s），修改未保存。" % [path, error_string(loaded)]
	config.set_value(String(category), String(key), new_value)
	var result := config.save(path)
	if result != OK: return "无法保存本机设置 %s：%s" % [path, error_string(result)]
	_values[category][key] = new_value
	return ""

func _reset() -> void:
	_values.clear()
	for category in CATEGORIES:
		_values[category] = {}
		for setting in specs(category): _values[category][setting.key] = setting.default
