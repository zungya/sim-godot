## Inputs persist with the project; results, cache and progress remain ephemeral.
class_name AnalysisState extends RefCounted

var _rows_dirty := true
var _rows: Array = []
var _had_results := false

var options := AnalysisSettings.options(AnalysisSettings.defaults())
var rules: Array = []
var paths: Array = []:
	set(value):
		paths = value
		if not value.is_empty(): _had_results = true
		cursor_time = null
		breakpoint_entry = -1
		_rows_dirty = true
var custom: Dictionary = {}:
	set(value):
		custom = value
		if not value.is_empty(): _had_results = true
		cursor_time = null
		breakpoint_entry = -1
		_rows_dirty = true
var custom_error := "":
	set(value):
		custom_error = value
		cursor_time = null
		breakpoint_entry = -1
		_rows_dirty = true
var show_custom := false:
	set(value):
		show_custom = value
		_rows_dirty = true
var cache := AnalysisTimelineCache.new()
var running := false
var phase := ""
var progress := 0.0
var auto_time_limit := 0
var outcome := {}
var cursor_time: Variant = null
var breakpoint_entry := -1
var show_steps := false
var selected := 0:
	set(value):
		if selected != value:
			cursor_time = null
			breakpoint_entry = -1
		selected = value
var stale := false
var ignored_rules: Array = []
var notice := UiText.t("Select an intruder and goal, then set PD rules.")

func invalidate() -> void:
	cursor_time = null
	breakpoint_entry = -1
	cache.clear()
	auto_time_limit = 0
	ignored_rules = []
	stale = _had_results
	notice = UiText.t("Map changed; results are stale. Please analyse again.") if _had_results else UiText.t("Map changed. Please start an analysis.")

func clear_results() -> void:
	cursor_time = null
	breakpoint_entry = -1
	paths = []
	custom = {}
	custom_error = ""
	selected = 0
	ignored_rules = []
	outcome = {}
	stale = false

func rows() -> Array:
	if not _rows_dirty: return _rows
	_rows_dirty = false
	_rows = []
	var result := _rows
	for path: Dictionary in paths:
		var row := path.duplicate()
		row.labels = path.labels.duplicate()
		if path.has("verification"): row.verification = path.verification.duplicate(true)
		result.append(row)
	if not show_custom: return result
	if not custom.is_empty():
		for row: Dictionary in result:
			if row.actions == custom.actions:
				row.labels.append("custom")
				if custom.has("verification"):
					if not row.has("verification"): row.verification = {}
					row.verification.custom = custom.verification.custom
				return result
		var row := custom.duplicate()
		row["labels"] = ["custom"]
		result.append(row)
	elif not custom_error.is_empty(): result.append({"labels": ["custom"], "error": custom_error})
	return result

func selected_path() -> Dictionary:
	var entries := rows()
	if running or stale or selected < 0 or selected >= entries.size() or entries[selected].has("error"): return {}
	return entries[selected]

func waits() -> Array:
	var path := selected_path()
	if path.is_empty(): return []
	var totals := {}
	var previous := 0
	for action: Dictionary in path.actions:
		if action.name == "wait": totals[action.to] = totals.get(action.to, 0) + action.time - previous
		previous = action.time
	var result: Array = []
	for cell: Vector2i in totals: result.append({"cell": cell, "ticks": totals[cell] / 60.0})
	return result

func settings() -> Dictionary:
	return AnalysisSettings.pack(options, rules)

func load_settings(value: Dictionary) -> void:
	options = AnalysisSettings.options(value)
	rules = value.rules.duplicate(true)
