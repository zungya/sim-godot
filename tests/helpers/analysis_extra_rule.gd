## Test-only registry extension: entering a new area, declared without solver changes.
extends AnalysisRuleType
func _init() -> void:
	id = "test_enter"
	label = "测试进入"
	node_types = PackedStringArray(["area"])
func accepts_entry(was_inside: bool) -> bool:
	return not was_inside
