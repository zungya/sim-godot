class_name AnalysisPanel extends VBoxContainer
signal option_requested(field: String, value: Variant)
signal rule_requested(index: int, row: Dictionary)
signal rule_type_requested(index: int, node_type: String)
signal run_requested
signal tool_requested(field: String)
signal load_route_requested
signal clear_route_requested
signal row_requested(index: int)

const RULE_ROW := preload("res://editor/ui/panels/analysis_rule_row.tscn")
const SHORT_LABELS := {"selected": "选", "fastest": "快", "stealthiest": "隐", "weakest": "脆", "custom": "自"}
const COLUMN_WIDTHS := [40, 42, 42, 28, 44, 44, 32]
const LABELS := {"selected": "按勾选", "fastest": "最快", "stealthiest": "最隐蔽", "weakest": "最脆弱", "custom": "自定义"}
var context: EditorContext
var registry := AnalysisRules.new()
var _rendering := false
var _session: DocumentSession
@onready var actor: OptionButton = %Actor
@onready var rules_box: VBoxContainer = %Rules
@onready var results: Tree = %Results
@onready var events: RichTextLabel = %Events
@onready var run_button: Button = %Run

func _ready() -> void:
	results.add_theme_font_size_override("font_size", 12)
	results.add_theme_font_size_override("title_button_font_size", 12)
	for index in 7:
		results.set_column_title(index, ["路径", "tick", "步", "破", "PD", "PI", "CDP"][index])
		results.set_column_expand(index, false)
		results.set_column_custom_minimum_width(index, COLUMN_WIDTHS[index])
	actor.item_selected.connect(func(index: int) -> void: option_requested.emit("intruder", actor.get_item_metadata(index)))
	for entry in [["StartTool", "start"], ["GoalTool", "goal"], ["RouteTool", "route"]]:
		get_node("%" + entry[0]).pressed.connect(func() -> void: tool_requested.emit(entry[1]))
	%UsePD.toggled.connect(func(value: bool) -> void:
		if not _rendering: option_requested.emit("use_pd", value))
	%UseTicks.toggled.connect(func(value: bool) -> void:
		if not _rendering: option_requested.emit("use_ticks", value))
	for entry in [["PDWeight", "pd_weight"], ["TickWeight", "tick_weight"], ["Response", "response_time"]]:
		var field: LineEdit = get_node("%" + entry[0])
		field.text_submitted.connect(func(_text: String) -> void: _number(field, entry[1]))
		field.focus_exited.connect(func() -> void: _number(field, entry[1]))
	%AddRule.pressed.connect(func() -> void:
		var row := registry.new_rule(context.active.document, context.active.analysis.rules)
		if not row.is_empty(): rule_requested.emit(-1, row))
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
	context.active_document_changed.connect(refresh)
	context.commit_pending_requested.connect(commit_pending)
	context.document_edited.connect(func(_session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void: refresh())
	context.documents_changed.connect(refresh)
	refresh()

func _number(field: LineEdit, key: String) -> void:
	if _rendering or _session == null or field.text == str(_session.analysis.options[key]): return
	var parsed := StrictJson.parse(field.text)
	option_requested.emit(key, parsed.value if parsed.ok else null)

func commit_pending() -> void:
	if _session == null or _session.is_broken(): return
	for entry in [["PDWeight", "pd_weight"], ["TickWeight", "tick_weight"], ["Response", "response_time"]]:
		_number(get_node("%" + entry[0]), entry[1])
	for row: AnalysisRuleRow in rules_box.get_children(): row.commit()
	# Normalize rejected/accepted text while the original map is still active.
	refresh()

func refresh() -> void:
	if _session != context.active:
		for field in [%PDWeight, %TickWeight, %Response]:
			field.set_block_signals(true)
			field.release_focus()
		for row: AnalysisRuleRow in rules_box.get_children(): row.clear_binding()
		_session = context.active
	if context.active == null or context.active.is_broken(): return
	_rendering = true
	var state := context.active.analysis
	var doc := context.active.document
	var parsed := AnalysisRequest.parse(doc, state.options, [], registry)
	actor.clear()
	actor.add_item("请选择…")
	actor.set_item_metadata(0, "")
	for id in doc.ids():
		if doc.node(id).type != &"character": continue
		actor.add_item(doc.node(id).props.name + " · " + id)
		actor.set_item_metadata(actor.item_count - 1, id)
		if parsed.value.intruder == id: actor.select(actor.item_count - 1)
	%Status.text = state.notice
	%Endpoints.text = "起点：%s  终点：%s" % [str(parsed.value.start) if parsed.value.has("start") else "未选", str(state.options.goal) if state.options.has("goal") else "未选"]
	%UsePD.button_pressed = state.options.use_pd
	%UseTicks.button_pressed = state.options.use_ticks
	for entry in [["PDWeight", "pd_weight"], ["TickWeight", "tick_weight"], ["Response", "response_time"]]:
		get_node("%" + entry[0]).text = str(state.options[entry[1]])
		get_node("%" + entry[0]).set_block_signals(false)
	run_button.disabled = not (state.options.use_pd or state.options.use_ticks) or not context.can_edit()
	var errors := registry.validate(doc, state.rules)
	%AddRule.disabled = registry.new_rule(doc, state.rules).is_empty()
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
			if issue.field == "rules[%d]" % index or issue.field.begins_with("rules[%d]." % index): error = issue.message
		row.present(doc, registry, state.rules[index], error)
	results.clear()
	var root := results.create_item()
	var rows := state.rows()
	for index in rows.size():
		var path: Dictionary = rows[index]
		var item := results.create_item(root)
		item.set_metadata(0, index)
		item.set_text(0, "".join(path.labels.map(func(label: String) -> String: return SHORT_LABELS[label])))
		item.set_autowrap_mode(0, TextServer.AUTOWRAP_ARBITRARY)
		var full_labels := " / ".join(path.labels.map(func(label: String) -> String: return LABELS[label]))
		item.set_tooltip_text(0, full_labels)
		if path.has("error"):
			item.set_text(1, "失败")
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
	events.text = "选中一条路径查看事件明细。"
	if not rows.is_empty() and state.selected < rows.size():
		var path: Dictionary = rows[state.selected]
		if path.has("error"): events.text = path.error
		else:
			var lines := PackedStringArray(["事件明细 · 来源 / 规则 / 时刻 / pd / 剩余 / 及时"])
			for index in path.events.size():
				var event: Dictionary = path.events[index]
				var node_name: String = doc.node(event.source).props.name if doc.has(event.source) else event.source
				lines.append("%d. %s · %s%s\nt=%s  pd=%s  剩余=%s  %s" % [index + 1, node_name, registry.find(state.rules[event.rule].type).label, " · CDP" if path.cdp == index else "", event.tick, event.pd, event.remaining_ticks, "及时" if event.timely else "不及时"])
			events.text = "\n".join(lines)
	for ignored: Dictionary in state.ignored_rules:
		events.text += "\n忽略规则 %d · %s：与入侵者同阵营的检测区。" % [ignored.rule + 1, ignored.source]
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
