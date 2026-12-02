class_name AnalysisPanel extends VBoxContainer
signal option_requested(field: String, value: Variant)
signal rule_requested(index: int, row: Dictionary)
signal rule_type_requested(index: int, node_type: String)
signal run_requested
signal cancel_requested
signal tool_requested(field: String)
signal load_route_requested
signal clear_route_requested
signal row_requested(index: int)

const RULE_ROW := preload("res://editor/ui/panels/analysis_rule_row.tscn")
const SHORT_LABELS := {"selected": "Bal", "fastest": "Fast", "stealthiest": "Stl", "weakest": "Weak", "custom": "Cust"}
const COLUMN_WIDTHS := [40, 42, 42, 28, 44, 44, 32]
const LABELS := {"selected": "Balanced", "fastest": "Fastest", "stealthiest": "Stealthiest", "weakest": "Weakest", "custom": "Custom"}
var context: EditorContext
var registry := AnalysisRules.new()
var _rendering := false
var _shown := {}
var _session: DocumentSession
@onready var actor: OptionButton = %Actor
@onready var rules_box: VBoxContainer = %Rules
@onready var results: Tree = %Results
@onready var events: RichTextLabel = %Events
@onready var run_button: Button = %Run

func _ready() -> void:
	results.theme_type_variation = &"AnalysisResults"
	%RouteTool.text = UiText.t("Route", "analysis")
	%StrengthHelp.pressed.connect(func() -> void: %StrengthPopup.popup_centered(Vector2i(540, 260)))
	for index in 7:
		results.set_column_title(index, [UiText.t("Route", "analysis"), "tick", UiText.t("Steps"), UiText.t("Brk"), "PD", "PI", "CDP"][index])
		results.set_column_expand(index, false)
		results.set_column_custom_minimum_width(index, COLUMN_WIDTHS[index])
	actor.item_selected.connect(func(index: int) -> void: option_requested.emit("intruder", actor.get_item_metadata(index)))
	for entry in [["StartTool", "start"], ["GoalTool", "goal"], ["RouteTool", "route"]]:
		get_node("%" + entry[0]).pressed.connect(func() -> void: tool_requested.emit(entry[1]))
	%RiskCost.text_changed.connect(func(_text: String) -> void: _refresh_conversion())
	for entry in [["RiskCost", "risk_cost"], ["Response", "response_time"], ["TimeLimit", "time_limit"]]:
		var field: LineEdit = get_node("%" + entry[0])
		field.text_submitted.connect(func(_text: String) -> void: _number(field, entry[1]))
		field.focus_exited.connect(func() -> void: _number(field, entry[1]))
	%AddRule.pressed.connect(func() -> void:
		var row := registry.new_rule(context.active.document, context.active.analysis.rules, "", -1, true)
		if not row.is_empty(): rule_requested.emit(-1, row))
	for level in ["low", "medium", "high"]:
		%Strength.add_item({"low": UiText.t("Low", "analysis_strength"), "medium": UiText.t("Medium", "analysis_strength"), "high": UiText.t("High", "analysis_strength")}[level])
		%Strength.set_item_metadata(%Strength.item_count - 1, level)
	%Strength.item_selected.connect(func(index: int) -> void: option_requested.emit("strength", %Strength.get_item_metadata(index)))
	%Cancel.pressed.connect(cancel_requested.emit)
	run_button.pressed.connect(run_requested.emit)
	results.item_selected.connect(func() -> void:
		if not _rendering: row_requested.emit(results.get_selected().get_metadata(0)))
	%LoadRoute.pressed.connect(load_route_requested.emit)
	%ClearRoute.pressed.connect(clear_route_requested.emit)
	%RemovePoint.pressed.connect(func() -> void:
		var indices: PackedInt32Array = %Points.get_selected_items()
		if not indices.is_empty(): context.analysis_remove_requested.emit(indices[0]))

func bind(value: EditorContext) -> void:
	context = value
	context.analysis_changed.connect(refresh, CONNECT_DEFERRED)
	context.analysis_progress_changed.connect(refresh_progress)
	context.active_document_changed.connect(refresh)
	context.commit_pending_requested.connect(commit_pending)
	context.document_edited.connect(func(_session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void: refresh())
	context.documents_changed.connect(refresh)
	refresh()

func _number(field: LineEdit, key: String) -> void:
	if _rendering or _session == null or _session.analysis.running or field.text == _shown[key]: return
	if key == "time_limit" and field.text.strip_edges().is_empty(): option_requested.emit(key, null)
	else:
		var parsed := StrictJson.parse(field.text)
		option_requested.emit(key, parsed.value if parsed.ok and not (key == "time_limit" and parsed.value == null) else field.text)
	_show_number(field, key)

func _show_number(field: LineEdit, key: String) -> void:
	_shown[key] = _number_text(_session.analysis.options[key])
	field.text = _shown[key]

func commit_pending() -> void:
	if _session == null or _session.is_broken() or _session.analysis.running: return
	var pending := false
	for entry in [["RiskCost", "risk_cost"], ["Response", "response_time"], ["TimeLimit", "time_limit"]]:
		var field: LineEdit = get_node("%" + entry[0])
		pending = pending or field.text != _shown[entry[1]]
		_number(field, entry[1])
	for row: AnalysisRuleRow in rules_box.get_children(): pending = row.commit() or pending
	# Normalize changed/rejected text on its original map; an unchanged form needs no rebuild.
	if pending: refresh()

func refresh() -> void:
	if _session != context.active:
		for field in [%RiskCost, %Response, %TimeLimit]:
			field.set_block_signals(true)
			field.release_focus()
		for row: AnalysisRuleRow in rules_box.get_children(): row.clear_binding()
		_shown.clear()
		_session = context.active
	if context.active == null or context.active.is_broken(): return
	_rendering = true
	var state := context.active.analysis
	var doc := context.active.document
	var parsed := AnalysisRequest.parse(doc, state.options, [], registry)
	actor.clear()
	actor.add_item(UiText.t("Select..."))
	actor.set_item_metadata(0, "")
	for id in doc.ids():
		if doc.node(id).type != &"character": continue
		actor.add_item(doc.node(id).props.name + " · " + id)
		actor.set_item_metadata(actor.item_count - 1, id)
		if parsed.value.intruder == id: actor.select(actor.item_count - 1)
	refresh_progress()
	%Endpoints.text = UiText.t("Start: %s  Goal: %s") % [str(parsed.value.start) if parsed.value.has("start") else UiText.t("Not selected"), str(state.options.goal) if state.options.has("goal") else UiText.t("Not selected")]
	for entry in [["RiskCost", "risk_cost"], ["Response", "response_time"], ["TimeLimit", "time_limit"]]:
		var field: LineEdit = get_node("%" + entry[0])
		if not _shown.has(entry[1]) or field.text == _shown[entry[1]]: _show_number(field, entry[1])
		get_node("%" + entry[0]).set_block_signals(false)
	_refresh_conversion()
	var locked := state.running or context.simulation != null
	for index in %Strength.item_count:
		if %Strength.get_item_metadata(index) == state.options.strength: %Strength.select(index)
	for button: BaseButton in [actor, %Strength, %StartTool, %GoalTool, %RouteTool, %LoadRoute, %ClearRoute, %RemovePoint]: button.disabled = locked
	for field: LineEdit in [%RiskCost, %Response, %TimeLimit]: field.editable = not locked
	%Points.mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP
	%Points.focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
	results.visible = not state.running
	events.visible = not state.running
	run_button.disabled = locked
	var errors := registry.validate(doc, state.rules)
	%AddRule.disabled = locked or registry.new_rule(doc, state.rules, "", -1, true).is_empty()
	# Rows are retained while editing; their controls never own a scene-data copy.
	while rules_box.get_child_count() > state.rules.size():
		var row := rules_box.get_child(-1)
		row.clear_binding()
		rules_box.remove_child(row)
		row.queue_free()
	for index in state.rules.size():
		var row: AnalysisRuleRow
		if index >= rules_box.get_child_count():
			row = RULE_ROW.instantiate()
			rules_box.add_child(row)
			row.submitted.connect(func(value: Dictionary) -> void: rule_requested.emit(row.get_index(), value))
			row.type_requested.connect(func(type: String) -> void: rule_type_requested.emit(row.get_index(), type))
			row.removed.connect(func() -> void: rule_requested.emit(row.get_index(), {}))
		else: row = rules_box.get_child(index)
		var error := ""
		for issue in errors:
			if issue.field == "rules[%d]" % index or issue.field.begins_with("rules[%d]." % index): error = UiText.render(issue.text)
		for ignored: Dictionary in state.ignored_rules:
			if ignored.rule == index: error += ("\n" if not error.is_empty() else "") + _ignored_text(doc, ignored)
		row.present(doc, registry, state.rules[index], error, locked)
	results.modulate = Color(0.60, 0.60, 0.60) if state.stale else Color.WHITE
	results.set_column_title(0, UiText.t("Stale") if state.stale else UiText.t("Route", "analysis"))
	%ResultsHeading.text = UiText.t("Analysis results - Stale") if state.stale else UiText.t("Analysis results")
	%ResultsHeading.modulate = results.modulate
	results.clear()
	var root := results.create_item()
	var rows := state.rows()
	for index in rows.size():
		var path: Dictionary = rows[index]
		var item := results.create_item(root)
		item.set_metadata(0, index)
		item.set_text(0, "".join(path.labels.map(func(label: String) -> String: return UiText.t(SHORT_LABELS[label]))))
		item.set_autowrap_mode(0, TextServer.AUTOWRAP_ARBITRARY)
		var full_labels := " / ".join(path.labels.map(func(label: String) -> String: return UiText.t(LABELS[label])))
		item.set_tooltip_text(0, full_labels)
		if path.has("error"):
			item.set_text(1, UiText.t("Failed"))
			item.set_tooltip_text(0, full_labels + "\n" + path.error)
		else:
			var values := [path.ticks, path.steps, path.destructions, path.pd, path.pi, path.cdp + 1 if path.cdp != null else null]
			for column in 6:
				var text := "—"
				if values[column] != null:
					var value: float = values[column]
					text = str(roundi(value)) if column < 2 and value >= 1000 and value <= 99999 else _compact(value)
				item.set_text(column + 1, text)
				item.set_tooltip_text(column + 1, "—" if values[column] == null else str(values[column]))
		if index == state.selected: item.select(0)
	events.text = UiText.t("Select a route to view event details.")
	if not rows.is_empty() and state.selected < rows.size():
		var path: Dictionary = rows[state.selected]
		if path.has("error"): events.text = path.error
		else:
			var lines := PackedStringArray()
			for label: String in path.get("verification", {}):
				var info: Dictionary = path.verification[label]
				lines.append(UiText.t("%s: kernel review passed - %s - %d repair rounds") % [UiText.t(LABELS[label]), UiText.t("consistent with preplay") if info.consistent else UiText.t("deviation from preplay"), info.corrections])
			lines.append(UiText.t("Event details - Source / Rule / Time / pd / Remaining / Timely"))
			for index in path.events.size():
				var event: Dictionary = path.events[index]
				var node_name: String = doc.node(event.source).props.name if doc.has(event.source) else event.source
				lines.append(UiText.t("%d. %s - %s%s\nt=%s  pd=%s  remaining=%s  %s") % [index + 1, node_name, registry.find(state.rules[event.rule].type).label, " · CDP" if path.cdp == index else "", event.tick, event.pd, event.remaining_ticks, UiText.t("timely") if event.timely else UiText.t("late")])
			events.text = "\n".join(lines)
	for ignored: Dictionary in state.ignored_rules:
		events.text += UiText.t("\nRule %d - %s") % [ignored.rule + 1, _ignored_text(doc, ignored)]
	for warning: Dictionary in state.outcome.get("warning_texts", []): events.text += "\n" + UiText.render(warning)
	for failure: Dictionary in state.outcome.get("failures", []):
		events.text += UiText.t("\nRejected candidate - %s: %s") % [LABELS.get(failure.get("mode", ""), UiText.t("Route", "analysis")), UiText.render(failure.text)]
	%Points.clear()
	for index in state.options.waypoints.size(): %Points.add_item("%d. %s" % [index + 1, state.options.waypoints[index]])
	_rendering = false

func _compact(value: float) -> String:
	if value == 0: return "0"
	if value >= 0.01 and value < 1000:
		var text := String.num(value, 3 if value < 10 else 1).trim_suffix(".0")
		return text.substr(1) if text.begins_with("0.") else text
	var exponent := floori(log(value) / log(10.0))
	var mantissa := roundi(value / pow(10.0, exponent))
	if mantissa == 10:
		mantissa = 1
		exponent += 1
	return str(mantissa) + "e" + str(exponent)

func _number_text(value: Variant) -> String:
	return "" if value == null else str(value)

func _ignored_text(doc: SceneDocument, ignored: Dictionary) -> String:
	var source: String = doc.node(ignored.source).props.name if doc.has(ignored.source) else UiText.t("Deleted object")
	return "\"%s\": %s" % [source, UiText.t("Does not apply to the intruder itself.") if ignored.reason == "intruder" else UiText.t("Same faction as the intruder; inactive.")]

func refresh_progress() -> void:
	if context.active == null or context.active.is_broken(): return
	var state := context.active.analysis
	%RunState.visible = state.running
	%Cancel.disabled = not state.running
	%Progress.value = state.progress * 100
	%Status.text = "%s · %d%%" % [state.phase, roundi(state.progress * 100)] if state.running else state.notice
	%TimeHint.text = UiText.t("Automatic limit: %d tick (twice the static fastest time).") % state.auto_time_limit if state.auto_time_limit > 0 else UiText.t("Automatic limit: calculated when dynamic analysis starts.")
	if not state.running and not state.outcome.is_empty() and not state.outcome.get("dynamic", false): %TimeHint.text = UiText.t("No active dynamic rules; time limit and strength do not affect static analysis.")

func _refresh_conversion() -> void:
	var parsed := StrictJson.parse(%RiskCost.text)
	if not parsed.ok or (not parsed.value is int and not parsed.value is float) or not is_finite(float(parsed.value)) or parsed.value <= 0 or parsed.value > 100000:
		%RiskHint.text = UiText.t("Risk cost must be greater than 0 and at most 100000.")
		return
	var examples := PackedStringArray()
	for pd in [0.4, 0.64, 0.87]:
		var ticks: float = -log(1.0 - pd) * parsed.value
		var text := String.num(ticks, 2) if ticks >= 0.01 else String.num_scientific(ticks)
		examples.append("PD %s ≈ %s tick" % [pd, text])
	%RiskHint.text = " · ".join(examples)

func route_summary(paths: Array) -> String:
	var count := 0
	var groups := PackedStringArray()
	for path: Dictionary in paths:
		var labels := PackedStringArray()
		for label: String in path.labels:
			if label != "custom": labels.append(UiText.t(LABELS[label]))
		count += labels.size()
		if labels.size() > 1: groups.append(UiText.t("%s are identical") % UiText.t(", ", "analysis_summary").join(labels))
	var text := UiText.t("%d categories produced %d routes") % [count, paths.size()]
	return text + (UiText.t(": ", "analysis_summary") + UiText.t("; ", "analysis_summary").join(groups) if not groups.is_empty() else UiText.t("; all routes differ")) + UiText.t(".", "analysis_summary")
