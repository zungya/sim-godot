extends LogicType

func _init() -> void:
	id = "signal"
	category = "actions"
	label = "Send signal"
	template_label = "Send to this channel"

func parameters() -> Array[PropertySpec]:
	var target := node_parameter("target", NodeTypes.signal_types())
	target.label = "Channel"
	var payload := PropertySpec.new("payload", &"signal_payload", {})
	payload.label = "Signal payload"
	return [target, payload]

func execute(sim, row: Dictionary, actor: String, rule_id: String) -> void:
	sim.send_signal(row.target, row.payload, actor, rule_id)
