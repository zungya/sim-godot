extends AnalysisRuleType

func _init() -> void:
	id = "enter"
	label = "单次经过增加"
	node_types = ["area", "detection"]

func accepts_entry(was_inside: bool) -> bool:
	return not was_inside
