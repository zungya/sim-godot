extends LogicType

func _init() -> void:
	id = "signal"
	category = "actions"
	label = "发送信号"
	template_label = "发送到此通道"

func parameters() -> Array[PropertySpec]:
	return [node_parameter("target", NodeTypes.signal_types()), PropertySpec.new("payload", &"signal_payload", {})]

func execute(sim, row: Dictionary, actor: String, rule_id: String) -> void:
	sim.send_signal(row.target, row.payload, actor, rule_id)
