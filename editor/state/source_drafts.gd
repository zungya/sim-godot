class_name SourceDrafts extends RefCounted

var _texts: Dictionary = {}
var _bases: Dictionary = {}

func set_text(id: String, source: String, canonical: String) -> void:
	if source == canonical:
		remove(id)
		return
	if not has(id): _bases[id] = canonical
	_texts[id] = source

func text(id: String) -> String:
	return _texts[id]

func base(id: String) -> String:
	return _bases[id]

func has(id: String) -> bool:
	return _texts.has(id)

func ids() -> PackedStringArray:
	return PackedStringArray(_texts.keys())

func is_empty() -> bool:
	return _texts.is_empty()

func remove(id: String) -> void:
	_texts.erase(id)
	_bases.erase(id)

func clear() -> void:
	_texts.clear()
	_bases.clear()
