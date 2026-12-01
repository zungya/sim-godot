extends LogicType

func _init() -> void:
	id = "eliminated"
	category = "when"
	label = "Character eliminated"
	template_label = "On elimination"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("character", ["character"], false)]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (row.character == occurrence.source or row.character.is_empty())
