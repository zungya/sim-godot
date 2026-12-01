## Trusted registration module for one timing, condition or action.
class_name LogicType extends RefCounted

var id: String
var category: String
var label: String
var template_label := ""

func parameters() -> Array[PropertySpec]:
	return []

func matches(_row: Dictionary, _occurrence: Dictionary) -> bool:
	return false

func accepts(_sim, _row: Dictionary, _actor: String) -> bool:
	return false

func execute(_sim, _row: Dictionary, _actor: String, _rule_id: String) -> void:
	pass

static func node_parameter(name: String, targets: PackedStringArray, required := true, loaded := false) -> PropertySpec:
	var spec := PropertySpec.new(name, &"node_ref", "")
	spec.label = {"object": "Object", "target": "Target", "detector": "Detector", "area": "Area", "character": "Character", "terrain": "Terrain"}.get(name, name)
	spec.targets = targets
	spec.required = required
	spec.loaded = loaded
	return spec
