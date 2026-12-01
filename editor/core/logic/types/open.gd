extends LogicType

func _init() -> void:
	id = "open"
	category = "actions"
	label = "Open terrain"
	template_label = "Open this terrain"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("terrain", ["terrain"], true, true)]

func execute(sim, row: Dictionary, actor: String, rule_id: String) -> void:
	sim.open_terrain(row.terrain, actor, rule_id)
