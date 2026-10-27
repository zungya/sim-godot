## The single registry for rule formats and trusted runtime hooks.
class_name LogicTypes extends RefCounted

const MODULES := [
	preload("res://editor/core/logic/types/picked_up.gd"),
	preload("res://editor/core/logic/types/destroyed.gd"),
	preload("res://editor/core/logic/types/enemy_enter.gd"),
	preload("res://editor/core/logic/types/enemy_exit.gd"),
	preload("res://editor/core/logic/types/area_enter.gd"),
	preload("res://editor/core/logic/types/area_exit.gd"),
	preload("res://editor/core/logic/types/eliminated.gd"),
	preload("res://editor/core/logic/types/every.gd"),
	preload("res://editor/core/logic/types/actor_faction.gd"),
	preload("res://editor/core/logic/types/actor_is.gd"),
	preload("res://editor/core/logic/types/actor_carries.gd"),
	preload("res://editor/core/logic/types/open.gd"),
	preload("res://editor/core/logic/types/close.gd"),
	preload("res://editor/core/logic/types/signal.gd")]

static var _registry := _build()

static func _build() -> Dictionary:
	var result := {"when": {}, "conditions": {}, "actions": {}}
	for module in MODULES:
		var entry: LogicType = module.new()
		result[entry.category][entry.id] = entry
	return result

static func entries(category: String) -> Array[LogicType]:
	var result: Array[LogicType] = []
	result.append_array(_registry[category].values())
	return result

static func find(category: String, type: String) -> LogicType:
	return _registry[category].get(type)
