extends LogicType

func _init() -> void:
	id = "actor_faction"
	category = "conditions"
	label = "触发者阵营为"

func parameters() -> Array[PropertySpec]:
	var faction := PropertySpec.new("faction", &"enum", "red")
	faction.label = "阵营"
	faction.options = ["red", "blue"]
	faction.option_labels = NodeTypes.spec(&"character", "faction").option_labels
	return [faction]

func accepts(sim, row: Dictionary, actor: String) -> bool:
	return not actor.is_empty() and sim.properties(actor).faction == row.faction
