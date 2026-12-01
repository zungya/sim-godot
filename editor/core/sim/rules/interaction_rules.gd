## One trusted registry supplies settings, export and runtime factories.
class_name InteractionRules extends RefCounted

const MODULES := [preload("res://editor/core/sim/rules/none_rule.gd"), preload("res://editor/core/sim/rules/capture_rule.gd"), preload("res://editor/core/sim/rules/fps_rule.gd")]

static func map_properties() -> Array[PropertySpec]:
	var choice := PropertySpec.new("interaction_rule", &"enum", "none")
	choice.label = "Interaction rule"
	choice.group = "Interaction rule"
	var specs: Array[PropertySpec] = [choice]
	for module in MODULES:
		choice.options.append(module.ID)
		choice.option_labels[module.ID] = module.TITLE
		specs.append_array(module.map_settings())
	return specs

static func export_rule(properties: Dictionary) -> Dictionary:
	var result := {"type": properties.interaction_rule}
	for module in MODULES:
		if module.ID != properties.interaction_rule: continue
		for spec: PropertySpec in module.map_settings(): result[spec.name.trim_prefix(module.ID + "_")] = spec.encode(properties[spec.name])
	return result

static func create(settings: Dictionary) -> InteractionRule:
	for module in MODULES:
		if module.ID == settings.type: return module.new(settings)
	assert(false, "Exported rule must be registered")
	return null

static func action_names() -> Array:
	var names: Array = []
	for module in MODULES:
		names.append_array(module.ACTIONS)
	return names
