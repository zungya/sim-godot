## Default templates for each group's cell terrain attributes; groups edit copies.
class_name TerrainPresets
extends RefCounted

const KINDS := {
	"ground_preset": {"color": Color(0.78, 0.796, 0.824, 1),
		"collision_layer": 1, "collision_mask": 0, "can_be_destroyed": false},
	"floor_preset": {"color": Color(0.929, 0.941, 0.957, 1)},
	"wall_preset": {"color": Color(0.5, 0.5, 0.5, 1),
		"collision_layer": 2, "collision_mask": 0, "can_be_destroyed": true}}

static func attributes(id: String) -> Dictionary:
	if not KINDS.has(id):
		return {}
	var defaults := {"visible": true, "opacity": 1.0, "collision_layer": 1,
		"collision_mask": 1, "priority": 1.0, "can_be_destroyed": false,
		"destroy_timecost": 5, "destroy_event_trigger": ""}
	defaults.merge(KINDS[id].duplicate(true), true)
	return defaults

static func kind_attributes(kind: String) -> Dictionary:
	var defaults := {"opacity": 1.0, "collision_layer": 1, "collision_mask": 1,
		"priority": 1.0, "can_be_destroyed": false, "destroy_timecost": 5, "destroy_event_trigger": ""}
	defaults.merge(KINDS[kind], true)
	return defaults
