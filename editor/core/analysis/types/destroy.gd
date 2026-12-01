extends AnalysisRuleType

func _init() -> void:
	id = "destroy"
	label = "Increase on destruction"
	node_types = ["terrain", "object"]
	event = "destroy"
