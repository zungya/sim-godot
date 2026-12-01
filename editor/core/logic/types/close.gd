extends LogicType

func _init() -> void:
	id = "close"
	category = "actions"
	label = "Close terrain"
	template_label = "Close this terrain"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("terrain", ["terrain"], true, true)]

func execute(sim, row: Dictionary, actor: String, rule_id: String) -> void:
	sim.close_terrain(row.terrain, actor, rule_id)
