extends LogicType

func _init() -> void:
	id = "enemy_enter"
	category = "when"
	label = "敌人进入检测"
	template_label = "敌人进入时"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("detector", ["camera", "detection"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.detector == occurrence.source)
