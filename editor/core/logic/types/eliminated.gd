extends LogicType

func _init() -> void:
	id = "eliminated"
	category = "when"
	label = "角色出局"
	template_label = "出局时"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("character", ["character"], false)]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.character == occurrence.source or row.character.is_empty())
