class_name DocumentSession extends RefCounted

var uid: String
var document: SceneDocument
var manifest_name: String
var history := CommandHistory.new()
var drafts := SourceDrafts.new()
var files: Dictionary = {}
var disk_texts: Dictionary = {}
var saved_state := -1
var selection := "map"
var selected_frame := -1
var view: Dictionary = {}
var analysis := AnalysisState.new()
var saved_analysis := AnalysisSettings.defaults()

func is_broken() -> bool:
	return document == null

func display_name() -> String:
	return manifest_name if is_broken() else document.display_name()

func is_dirty() -> bool:
	return analysis.settings() != saved_analysis or not drafts.is_empty() or (not is_broken() and history.state_id() != saved_state)

func source_text(id: String) -> String:
	if drafts.has(id): return drafts.text(id)
	return disk_texts[id] if is_broken() else NodeCodec.text(document.node(id))
