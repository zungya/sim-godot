extends LogicType

func _init() -> void:
	id = "enemy_exit"
	category = "when"
	label = "敌人离开检测"
	template_label = "敌人离开时"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("detector", ["camera", "detection"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.detector == occurrence.source)
