extends AnalysisRuleType

func _init() -> void:
	id = "vision_enter"
	label = "Increase on vision entry"
	node_types = ["character"]
	dynamic = true
	event = "vision_enter"

func coverage(frame: Dictionary, node: SceneNode) -> Dictionary:
	return frame.characters[node.id].vision if frame.characters.has(node.id) else {}
