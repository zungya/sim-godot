## One registered machine-local preference; kind selects the form control and the input boundary.
class_name SettingSpec extends RefCounted

const VERSION_TIMEOUT_SECONDS := 5
const _EXECUTE_BITS := FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_EXECUTE_GROUP | FileAccess.UNIX_EXECUTE_OTHER

var key: StringName
## port: integer 1–65535; program: absolute executable path, empty when unset.
var kind: StringName
var default: Variant
var label: String
var hint := ""
## program kind: the name that `<path> --version` must print first, e.g. "uv".
var program := ""
var locked_while_running := false
var options := PackedStringArray()
var option_labels := PackedStringArray()

func _init(p_key: StringName, p_kind: StringName, p_default: Variant, p_label: String) -> void:
	key = p_key
	kind = p_kind
	default = p_default
	label = p_label

## Form text → {ok, value, detail} or {ok: false, message}; nothing is clamped or substituted.
func parse(text: String) -> Dictionary:
	if kind == &"option":
		return {"ok": true, "value": text, "detail": ""} if text in options else _rejected("Unknown language option.")
	if kind == &"port":
		var parsed := StrictJson.parse(text)
		if not parsed.ok or typeof(parsed.value) != TYPE_INT or not _is_port(parsed.value): return _rejected("Port must be an integer from 1 to 65535.")
		return {"ok": true, "value": parsed.value, "detail": ""}
	var path := text.strip_edges()
	if path.is_empty(): return {"ok": true, "value": "", "detail": ""}
	var checked := check_program(path)
	if not checked.ok: return checked
	return {"ok": true, "value": path, "detail": checked.version}

## A value read from the settings file: type and range only; a program path is verified when it is used.
func check(value: Variant) -> String:
	if kind == &"option": return "" if value is String and value in options else "Unknown language option"
	if kind == &"port": return "" if typeof(value) == TYPE_INT and _is_port(value) else "Port must be an integer from 1 to 65535"
	return "" if typeof(value) == TYPE_STRING else "Path must be text"

## Accepts an absolute executable whose `--version` output starts with the registered program name.
func check_program(path: String) -> Dictionary:
	if not path.is_absolute_path() or path.contains("://"): return _rejected("Enter the absolute path to the %s executable." % program)
	if DirAccess.dir_exists_absolute(path): return _rejected("This is a directory, not a %s executable: %s" % [program, path])
	if not FileAccess.file_exists(path): return _rejected("File not found: " + path)
	if OS.get_name() != "Windows" and FileAccess.get_unix_permissions(path) & _EXECUTE_BITS == 0: return _rejected("File is not executable: " + path)
	var result := ChildProcess.run(path, PackedStringArray(["--version"]), VERSION_TIMEOUT_SECONDS * 1000)
	if not result.started: return _rejected("Cannot run: " + path)
	if result.timed_out: return _rejected("\"%s --version\" did not finish within %d seconds; it is not %s." % [path, VERSION_TIMEOUT_SECONDS, program])
	var version: String = result.output.strip_edges().get_slice("\n", 0)
	if result.code == 0 and version.begins_with(program + " "): return {"ok": true, "version": version, "message": ""}
	var outcome := ("exited with code %d" % result.code) if result.code != 0 else ("no output" if version.is_empty() else "output \"%s\"" % version)
	return _rejected("Not %s: \"%s --version\" %s." % [program, path, outcome])

static func _is_port(value: int) -> bool:
	return value >= 1 and value <= 65535

static func _rejected(message: String) -> Dictionary:
	return {"ok": false, "message": message}
