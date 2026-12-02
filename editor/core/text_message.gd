## Locale-independent display data. Safe to construct and format on analysis workers.
class_name TextMessage extends RefCounted

static func make(id: String, args: Array = []) -> Dictionary:
	return {"id": id, "args": args}

static func english(value: Variant) -> String:
	if not value is Dictionary: return str(value)
	if value.has("english"): return value.english
	if value.has("join"): return value.separator.join(PackedStringArray(value.join.map(english)))
	var args: Array = value.args.map(func(arg: Variant) -> Variant: return english(arg) if arg is Dictionary else arg)
	return value.id if args.is_empty() else value.id % args

static func join(parts: Array, separator := "") -> Dictionary:
	return {"join": parts, "separator": separator}

static func source(value: String) -> Dictionary:
	return {"english": value}
