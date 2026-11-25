extends AnalysisRuleType

func _init() -> void:
	id = "vision_enter"
	label = "进入视野增加"
	node_types = ["character"]
	dynamic = true
	event = "vision_enter"

func coverage(frame: Dictionary, node: SceneNode) -> Dictionary:
	return frame.characters[node.id].vision if frame.characters.has(node.id) else {}
