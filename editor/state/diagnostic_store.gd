class_name DiagnosticStore extends RefCounted

signal changed

var _channels: Dictionary = {}

func set_channel(channel: String, items: Array[Diagnostic]) -> void:
	if items.is_empty(): _channels.erase(channel)
	else: _channels[channel] = items.duplicate()
	changed.emit()

func clear_prefix(prefix: String) -> void:
	for channel in _channels.keys():
		if channel.begins_with(prefix): _channels.erase(channel)
	changed.emit()

func all() -> Array[Diagnostic]:
	var result: Array[Diagnostic] = []
	for items in _channels.values(): result.append_array(items)
	return result

func for_scene(uid: String) -> Array[Diagnostic]:
	return all().filter(func(item: Diagnostic) -> bool: return item.scene_uid == uid)

func for_node(uid: String, id: String) -> Array[Diagnostic]:
	return for_scene(uid).filter(func(item: Diagnostic) -> bool: return item.node_id == id)
