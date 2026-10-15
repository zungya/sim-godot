## Property overrides applied when a terrain node loads or changes kind.
class_name TerrainPresets
extends RefCounted

const KINDS := {
	"ground_preset": {"color": Color(0.78, 0.796, 0.824, 1),
		"collision_layer": 1, "collision_mask": 0, "can_be_destroyed": false},
	"floor_preset": {"color": Color(0.929, 0.941, 0.957, 1)},
	"wall_preset": {"color": Color(0.5, 0.5, 0.5, 1),
		"collision_layer": 2, "collision_mask": 0, "can_be_destroyed": true},
	"entrance_preset": {"color": Color(0.55, 0.38, 0.22, 1),
		"collision_layer": 2, "collision_mask": 0, "can_be_destroyed": true}}

static func kind_attributes(kind: String) -> Dictionary:
	var defaults := {"opacity": 1.0, "collision_layer": 1, "collision_mask": 1,
		"priority": 1.0, "independent_occupy": true, "pass_event": "", "can_be_destroyed": false, "destroy_timecost": 5, "destroy_event_trigger": ""}
	defaults.merge(KINDS[kind], true)
	return defaults
