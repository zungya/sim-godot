## Field declarations are ordered keys; values are remapped only by explicit editor intent.
class_name SignalFields extends RefCounted

static func mismatch(declarations: Array, values: Array) -> Dictionary:
	for index in maxi(declarations.size(), values.size()):
		var path := "[%d].key" % index
		if index >= values.size(): return {"path": path, "message": "Missing field %s." % declarations[index].key}
		if index >= declarations.size(): return {"path": path, "message": "Unexpected field %s." % values[index].key}
		if declarations[index].key != values[index].key:
			return {"path": path, "message": "Expected field %s, got %s (field name or order differs)." % [declarations[index].key, values[index].key]}
	return {}

static func payload(name: String, declarations: Array, previous: Array = []) -> Dictionary:
	var values := {}
	for field in previous: values[field.key] = field.value
	var fields: Array = []
	for field in declarations: fields.append({"key": field.key, "value": values[field.key] if values.has(field.key) else field.value})
	return {name: fields}

static func synchronize(name: String, declarations: Array, previous: Array, origins: PackedInt32Array) -> Dictionary:
	var fields: Array = []
	for index in declarations.size():
		fields.append({"key": declarations[index].key, "value": previous[origins[index]].value if origins[index] >= 0 else declarations[index].value})
	return {name: fields}
