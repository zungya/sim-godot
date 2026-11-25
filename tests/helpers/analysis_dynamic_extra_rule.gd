extends AnalysisRuleType
func _init() -> void:
	id = "test_tick_area"
	label = "测试交替区域"
	node_types = ["area"]
	dynamic = true
	event = "test_tick_area"
func coverage(frame: Dictionary, node: SceneNode) -> Dictionary:
	return node.props.cells if (frame.time / 60) % 2 == 0 else {}
