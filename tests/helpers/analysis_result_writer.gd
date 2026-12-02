## Complete deterministic result encoding, including traces and diagnostics; no fields omitted.
class_name AnalysisResultWriter extends RefCounted

static func write(file: FileAccess, value: Variant) -> void:
	if value is Vector2i:
		file.store_string("[%d,%d]" % [value.x, value.y])
	elif value is Dictionary:
		file.store_string("{")
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		for index in keys.size():
			if index > 0: file.store_string(",")
			file.store_string(StrictJson.stringify(str(keys[index])) + ":")
			write(file, value[keys[index]])
		file.store_string("}")
	elif value is Array or value is PackedInt32Array or value is PackedStringArray:
		file.store_string("[")
		for index in value.size():
			if index > 0: file.store_string(",")
			write(file, value[index])
		file.store_string("]")
	elif value is Diagnostic:
		write(file, {"severity": str(value.severity), "code": value.code, "message": value.message, "text": value.text,
			"scene_uid": value.scene_uid, "node_id": value.node_id, "file": value.file, "line": value.line, "field": value.field})
	else: file.store_string(StrictJson.stringify(value))

static func save(path: String, result: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	write(file, result)
	file.store_string("\n")
	file.close()
	return FileAccess.get_sha256(path)
