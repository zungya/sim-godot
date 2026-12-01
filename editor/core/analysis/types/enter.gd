extends AnalysisRuleType

func _init() -> void:
	id = "enter"
	label = "Increase on entry"
	node_types = ["area", "detection"]

func accepts_entry(was_inside: bool) -> bool:
	return not was_inside
