## Caller-owned per-map cache. Frozen node identity captures edits, order and intruder changes.
class_name AnalysisTimelineCache extends RefCounted
var _entries := {}

func lookup(document: SceneDocument, intruder: String, horizon: int) -> AnalysisTimeline:
	if not _entries.has(document.uid): return null
	var entry: Dictionary = _entries[document.uid]
	if entry.intruder != intruder or entry.timeline.horizon < horizon or entry.ids != document.ids(): return null
	for id in entry.ids:
		if entry.nodes[id] != document.node(id): return null
	return entry.timeline

func store(document: SceneDocument, intruder: String, timeline: AnalysisTimeline) -> void:
	var nodes := {}
	for id in document.ids(): nodes[id] = document.node(id)
	_entries[document.uid] = {"intruder": intruder, "timeline": timeline, "ids": document.ids(), "nodes": nodes}

func clear() -> void:
	_entries.clear()
