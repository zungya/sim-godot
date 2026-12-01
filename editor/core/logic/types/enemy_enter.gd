extends LogicType

func _init() -> void:
	id = "enemy_enter"
	category = "when"
	label = "Enemy enters detection"
	template_label = "On enemy entry"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("detector", ["camera", "detection"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.detector == occurrence.source)
