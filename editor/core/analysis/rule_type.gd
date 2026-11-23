## Trusted hooks for a single Analyse-only probability rule.
class_name AnalysisRuleType extends RefCounted

var id: String
var label: String
var node_types: PackedStringArray
var dynamic := false
var event := "enter"

func accepts_entry(_was_inside: bool) -> bool:
	return false
