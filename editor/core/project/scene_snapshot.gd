class_name SceneSnapshot extends RefCounted

var uid: String
var name: String
var document: SceneDocument
var files: Dictionary = {}
var texts: Dictionary = {}
var diagnostics: Array[Diagnostic] = []
var warnings: Array[Diagnostic] = []

var analysis := AnalysisSettings.defaults()
var analysis_diagnostics: Array[Diagnostic] = []
