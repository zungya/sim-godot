## Retained time-chain view; all selections are ephemeral and never edit analysis inputs.
class_name AnalysisTimelinePanel extends VBoxContainer

signal seek_requested(time: int, index: int)
signal steps_requested(enabled: bool)

var context: EditorContext
var entries: Array = []
var _rendering := false
@onready var tree: Tree = $Entries
@onready var summary: Label = $Summary
@onready var explanation: Label = $Explanation
@onready var previous: Button = $Navigation/Previous
@onready var next: Button = $Navigation/Next
@onready var tick: Label = $Tick
@onready var slider: HSlider = $Slider
@onready var every_step: CheckBox = $EveryStep

func _ready() -> void:
	tree.item_selected.connect(func() -> void:
		if not _rendering:
			var index: int = tree.get_selected().get_metadata(0)
			seek(entries[index].time, index))
	previous.pressed.connect(func() -> void: move(-1))
	next.pressed.connect(func() -> void: move(1))
	slider.value_changed.connect(func(value: float) -> void:
		if not _rendering: seek(roundi(value * 60)))
	every_step.toggled.connect(func(value: bool) -> void:
		if _rendering: return
		steps_requested.emit(value)
		refresh())

func bind(value: EditorContext) -> void:
	context = value
	context.analysis_changed.connect(refresh)
	context.analysis_progress_changed.connect(refresh)
	context.active_document_changed.connect(refresh)
	context.analysis_breakpoint_changed.connect(refresh_cursor)
	refresh()

func refresh() -> void:
	_rendering = true
	entries = []
	tree.clear()
	summary.text = UiText.t("Timeline")
	var path: Dictionary = {} if context.active == null else context.active.analysis.selected_path()
	var reason := UiText.t("Please select a successful analysis route.")
	if context.active != null:
		var state := context.active.analysis
		every_step.set_pressed_no_signal(state.show_steps)
		if state.running: reason = UiText.t("Analysis in progress. Breakpoints will be available when it finishes.")
		elif state.stale: reason = UiText.t("Results are stale. Please analyse again.")
		if not path.is_empty():
			entries = AnalysisPlayback.entries(context.active.document, path, state.rules, state.show_steps)
			var labels := PackedStringArray()
			for label: String in path.labels: labels.append(UiText.t(AnalysisPanel.LABELS[label]))
			summary.text = "%s\n%s tick · PD %s · PI %s\nCDP %s · %s" % [" / ".join(labels), path.ticks, path.pd, path.pi,
				"—" if path.cdp == null else "tick %s" % path.events[path.cdp].tick, UiText.t("Kernel review passed") if path.has("trace") else UiText.t("Static route")]
			if path.has("trace"):
				var info: Dictionary = path.verification.values()[0]
				summary.text += UiText.t(" - %s - %d repair rounds") % [UiText.t("consistent with preplay") if info.consistent else UiText.t("deviation from preplay"), info.corrections]
			var root := tree.create_item()
			for index in entries.size():
				var entry: Dictionary = entries[index]
				var item := tree.create_item(root)
				item.set_text(0, "tick %s · %s" % [entry.time / 60.0, UiText.render(entry.label)])
				item.set_metadata(0, index)
				item.set_autowrap_mode(0, TextServer.AUTOWRAP_ARBITRARY)
				item.set_custom_minimum_height(42)
				item.set_tooltip_text(0, item.get_text(0))
			slider.max_value = maxf(path.ticks, slider.step)
	explanation.text = reason
	explanation.visible = path.is_empty()
	tree.visible = not path.is_empty()
	every_step.disabled = path.is_empty()
	slider.editable = not path.is_empty()
	previous.disabled = path.is_empty()
	next.disabled = path.is_empty()
	_rendering = false
	refresh_cursor()

func seek(time: int, index := -1) -> void:
	seek_requested.emit(time, index)

func move(direction: int) -> void:
	if entries.is_empty(): return
	var state := context.active.analysis
	var index := state.breakpoint_entry
	if index >= 0: index += direction
	elif state.cursor_time == null: index = 0 if direction > 0 else entries.size() - 1
	else:
		index = -1
		for candidate in entries.size():
			if direction > 0 and entries[candidate].time > state.cursor_time: index = candidate; break
			if direction < 0 and entries[candidate].time < state.cursor_time: index = candidate
	if index >= 0 and index < entries.size(): seek(entries[index].time, index)

func refresh_cursor() -> void:
	_rendering = true
	var state: AnalysisState = null if context.active == null else context.active.analysis
	var ready := state != null and not state.selected_path().is_empty() and state.cursor_time != null
	tick.text = "tick %s" % String.num(state.cursor_time / 60.0, 3) if ready else UiText.t("Select a time to set a breakpoint")
	slider.set_value_no_signal(state.cursor_time / 60.0 if ready else 0)
	tree.deselect_all()
	if ready and state.breakpoint_entry >= 0 and state.breakpoint_entry < entries.size():
		var item := tree.get_root().get_children()[state.breakpoint_entry]
		item.select(0)
		tree.scroll_to_item(item)
	_rendering = false
