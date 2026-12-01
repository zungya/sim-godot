class_name CaptureRule extends InteractionRule

const ID := "capture"
const ACTIONS := []
const TITLE := "Collision capture"
var _catcher: String

static func map_settings() -> Array[PropertySpec]:
	var catcher := PropertySpec.new("capture_catcher", &"enum", "red")
	catcher.options = PackedStringArray(["red", "blue"])
	catcher.option_labels = {"red": "Red", "blue": "Blue"}
	catcher.group = "capture"
	catcher.label = "Catcher"
	catcher.rule = ID
	return [catcher]

func _init(settings: Dictionary) -> void:
	_catcher = settings.catcher

func after_action(kernel, actor: String, action: String, destination: Vector2i) -> void:
	if action not in ["up", "down", "left", "right", "jump"] or not CellShapes.contains(kernel.size, destination): return
	var moving: Dictionary = kernel.properties(actor)
	# Nodes retain document order; actor scheduling order is deliberately separate.
	for node: Dictionary in kernel.nodes.values():
		if node.type != "character" or not kernel.exists(node.id) or node.properties.faction == moving.faction or node.properties.position != destination: continue
		if moving.faction == _catcher: kernel.eliminate(node.id, actor, "capture", "\"%s\" captured \"%s\"; the target is eliminated" % [moving.name, node.properties.name])
		else:
			kernel.eliminate(actor, node.id, "capture", "\"%s\" was captured by \"%s\" and is eliminated" % [moving.name, node.properties.name])
			return
