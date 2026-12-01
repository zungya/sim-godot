extends AnalysisRuleType

func _init() -> void:
	id = "pass"
	label = "Increase on pass"
	node_types = ["terrain", "area", "detection"]

func accepts_entry(_was_inside: bool) -> bool:
	return true
