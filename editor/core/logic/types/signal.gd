extends LogicType

func _init() -> void:
	id = "signal"
	category = "actions"
	label = "发送信号"
	template_label = "发送到此通道"

func parameters() -> Array[PropertySpec]:
	var target := node_parameter("target", NodeTypes.signal_types())
	target.label = "通道"
	var payload := PropertySpec.new("payload", &"signal_payload", {})
	payload.label = "信号内容"
	return [target, payload]

func execute(sim, row: Dictionary, actor: String, rule_id: String) -> void:
	sim.send_signal(row.target, row.payload, actor, rule_id)
