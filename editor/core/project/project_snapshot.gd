class_name ProjectSnapshot extends RefCounted

var manifest_ok := false
var fingerprint := ""
var current_scene := ""
var scenes: Array[SceneSnapshot] = []
var diagnostics: Array[Diagnostic] = []
