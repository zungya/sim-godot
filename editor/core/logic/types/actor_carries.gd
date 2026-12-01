extends LogicType

func _init() -> void:
	id = "actor_carries"
	category = "conditions"
	label = "Actor carries"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("object", ["object"])]

func accepts(sim, row: Dictionary, actor: String) -> bool:
	return not actor.is_empty() and row.object in sim.carried(actor)
