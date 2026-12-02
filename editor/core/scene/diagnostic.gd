class_name Diagnostic extends RefCounted

var severity: StringName = &"error"
var code: String
var message: String:
	set(value):
		message = value
		text = TextMessage.make(value)
var text: Dictionary = {}
var scene_uid: String
var node_id: String
var file: String
var line: int = 1
var field: String

static func create(p_code: String, p_message: Variant, p_node_id := "", p_field := "") -> Diagnostic:
	var result := Diagnostic.new()
	result.code = p_code
	result.message = TextMessage.english(p_message)
	result.text = p_message if p_message is Dictionary else TextMessage.make(p_message)
	result.node_id = p_node_id
	result.field = p_field
	return result
