extends LogicType

func _init() -> void:
	id = "actor_is"
	category = "conditions"
	label = "Actor is"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("character", ["character"])]

func accepts(sim, row: Dictionary, actor: String) -> bool:
	return not actor.is_empty() and actor == row.character
