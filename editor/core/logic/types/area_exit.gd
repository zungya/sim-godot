extends LogicType

func _init() -> void:
	id = "area_exit"
	category = "when"
	label = "角色离开区域"
	template_label = "角色离开时"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("area", ["area"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.area == occurrence.source)
