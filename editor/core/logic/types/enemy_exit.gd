extends LogicType

func _init() -> void:
	id = "enemy_exit"
	category = "when"
	label = "Enemy exits detection"
	template_label = "On enemy exit"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("detector", ["camera", "detection"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.detector == occurrence.source)
