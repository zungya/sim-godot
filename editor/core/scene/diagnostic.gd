class_name Diagnostic extends RefCounted

var severity: StringName = &"error"
var code: String
var message: String
var scene_uid: String
var node_id: String
var file: String
var line: int = 1
var field: String

static func create(p_code: String, p_message: String, p_node_id := "", p_field := "") -> Diagnostic:
	var result := Diagnostic.new()
	result.code = p_code
	result.message = p_message
	result.node_id = p_node_id
	result.field = p_field
	return result
