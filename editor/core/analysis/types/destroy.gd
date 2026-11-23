extends AnalysisRuleType

func _init() -> void:
	id = "destroy"
	label = "破坏增加"
	node_types = ["terrain", "object"]
	event = "destroy"
