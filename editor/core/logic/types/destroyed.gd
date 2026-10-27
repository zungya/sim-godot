extends LogicType

func _init() -> void:
	id = "destroyed"
	category = "when"
	label = "被摧毁"
	template_label = "被摧毁时"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("target", ["object", "camera", "terrain"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.target == occurrence.source)
