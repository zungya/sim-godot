extends LogicType

func _init() -> void:
	id = "area_exit"
	category = "when"
	label = "Character exits area"
	template_label = "On character exit"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("area", ["area"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.area == occurrence.source)
