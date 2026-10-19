## Trusted rule hooks. The kernel owns scheduling, elimination, events and detection.
class_name InteractionRule extends RefCounted

func setup(_kernel) -> void: pass
func actions(_kernel, _actor: String) -> Array[Dictionary]: return []
func complete_action(_kernel, _actor: String, _action: String, _target: Dictionary) -> Dictionary:
	assert(false, "Rule action must be implemented by its registered rule")
	return {}
func after_action(_kernel, _actor: String, _action: String, _destination: Vector2i) -> void: pass
func after_time(_kernel) -> void: pass
func character_fields(_actor: String, _scope: StringName) -> Dictionary: return {}
