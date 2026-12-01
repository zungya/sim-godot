extends AnalysisRuleType

func _init() -> void:
	id = "camera_enter"
	label = "Increase on camera entry"
	node_types = ["camera"]
	dynamic = true
	event = "camera_enter"
	phase = "detector"

func coverage(frame: Dictionary, node: SceneNode) -> Dictionary:
	return frame.cameras[node.id].cells if frame.cameras.has(node.id) else {}

func matches_event(record: Dictionary, node: SceneNode) -> bool:
	return record.kind == "enter" and record.source_id == node.id
