extends LogicType

func _init() -> void:
	id = "area_enter"
	category = "when"
	label = "Character enters area"
	template_label = "On character entry"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("area", ["area"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.area == occurrence.source)
