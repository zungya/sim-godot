## Machine-local port; never part of a scene or project manifest.
class_name SimulationPreferences extends RefCounted
const PATH := "user://simulation.cfg"

static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok": true, "port": 5577, "message": ""}
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK: return {"ok": false, "message": "无法读取仿真端口设置：" + error_string(result)}
	if not config.has_section_key("simulation", "port"): return {"ok": false, "message": "仿真设置缺少端口。"}
	var value: Variant = config.get_value("simulation", "port")
	if typeof(value) != TYPE_INT or value < 1 or value > 65535: return {"ok": false, "message": "仿真端口必须是 1–65535 的整数。"}
	return {"ok": true, "port": value, "message": ""}

static func write(port: int, path: String) -> String:
	var config := ConfigFile.new()
	config.set_value("simulation", "port", port)
	var result := config.save(path)
	return "" if result == OK else "无法保存仿真端口设置：" + error_string(result)
