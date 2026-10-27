extends LogicType

func _init() -> void:
	id = "picked_up"
	category = "when"
	label = "物品被拾取"
	template_label = "被拾取时"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("object", ["object"])]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.object == occurrence.source)
