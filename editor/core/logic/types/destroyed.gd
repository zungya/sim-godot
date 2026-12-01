extends LogicType

func _init() -> void:
	id = "destroyed"
	category = "when"
	label = "Destroyed"
	template_label = "On destruction"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("target", ["object", "camera", "terrain"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.target == occurrence.source)
