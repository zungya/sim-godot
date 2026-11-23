## Ephemeral per-map data; never part of SceneDocument, history, view or disk snapshots.
class_name AnalysisState extends RefCounted

var _rows_dirty := true
var _rows: Array = []

var options := {"intruder": "", "use_pd": true, "use_ticks": true, "pd_weight": 1.0, "tick_weight": 0.1, "response_time": 0, "waypoints": []}
var rules: Array = []
var paths: Array = []:
	set(value):
		paths = value
		_rows_dirty = true
var custom: Dictionary = {}:
	set(value):
		custom = value
		_rows_dirty = true
var custom_error := "":
	set(value):
		custom_error = value
		_rows_dirty = true
var show_custom := false:
	set(value):
		show_custom = value
		_rows_dirty = true
var selected := 0
var stale := false
var ignored_rules: Array = []
var notice := "请选择入侵者、终点，并设置 PD 规则。"

func invalidate() -> void:
	stale = true
	notice = "地图已修改，结果已过期，请重新分析。"

func clear_results() -> void:
	paths = []
	custom = {}
	custom_error = ""
	selected = 0
	ignored_rules = []
	stale = false

func rows() -> Array:
	if not _rows_dirty: return _rows
	_rows_dirty = false
	_rows = []
	var result := _rows
	for path: Dictionary in paths:
		var row := path.duplicate()
		row.labels = path.labels.duplicate()
		result.append(row)
	if not show_custom: return result
	if not custom.is_empty():
		for row: Dictionary in result:
			if row.actions == custom.actions:
				row.labels.append("custom")
				return result
		var row := custom.duplicate()
		row["labels"] = ["custom"]
		result.append(row)
	elif not custom_error.is_empty(): result.append({"labels": ["custom"], "error": custom_error})
	return result

func selected_path() -> Dictionary:
	var entries := rows()
	if stale or selected < 0 or selected >= entries.size() or entries[selected].has("error"): return {}
	return entries[selected]
