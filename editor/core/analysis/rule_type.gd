## Trusted hooks for a single Analyse-only probability rule.
class_name AnalysisRuleType extends RefCounted

var id: String
var label: String
var node_types: PackedStringArray
var dynamic := false
var event := "enter"

func accepts_entry(_was_inside: bool) -> bool:
	return false

## Dynamic hooks read kernel snapshots; detector rules consume native enter records.
var phase := "settled"

func coverage(_frame: Dictionary, _node: SceneNode) -> Dictionary:
	return {}

func matches_event(_record: Dictionary, _node: SceneNode) -> bool:
	return false
