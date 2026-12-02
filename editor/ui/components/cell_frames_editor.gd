## Address-only editor: frame values always come from the current document.
class_name CellFramesEditor extends VBoxContainer

const ROW := preload("res://editor/ui/components/cell_frame_row.tscn")
var _context: EditorContext
var _step_index := -1
var _step_direction := 0
var _step_session: DocumentSession

func _ready() -> void:
	$Repeat.timeout.connect(_step_tick)
	get_window().focus_exited.connect(_finish_step)
	tree_exiting.connect(_finish_step)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): _finish_step())
	$Add.pressed.connect(func() -> void: _context.add_frame())

func bind(context: EditorContext, id: String) -> void:
	_context = context
	var frames: Array = context.active.document.node(id).props.detection_action
	var locked := not context.can_edit()
	if locked: _finish_step()
	if $Rows.get_child_count() != frames.size():
		clear_binding()
		for index in frames.size():
			var row := ROW.instantiate()
			$Rows.add_child(row)
			row.get_node("Select").pressed.connect(func() -> void:
				_context.select_frame(-1 if _context.active.selected_frame == index else index))
			var ticks: LineEdit = row.get_node("Controls/Ticks")
			ticks.text_submitted.connect(func(_text: String) -> void: _submit_ticks(index))
			ticks.focus_exited.connect(func() -> void: _submit_ticks(index))
			for direction in [-1, 1]:
				var button: Button = row.get_node("Controls/TickDown" if direction == -1 else "Controls/TickUp")
				button.button_down.connect(func() -> void:
					_step_session = _context.active
					_step_index = index
					_step_direction = direction
					_step_tick()
					if _step_index >= 0: $Repeat.start())
				button.button_up.connect(_finish_step)
			row.get_node("Controls/Up").pressed.connect(func() -> void: _context.move_frame(index, index - 1))
			row.get_node("Controls/Down").pressed.connect(func() -> void: _context.move_frame(index, index + 1))
			row.get_node("Controls/Delete").pressed.connect(func() -> void: _context.remove_frame(index))
	for index in frames.size():
		var row := $Rows.get_child(index)
		row.get_node("Select").disabled = locked
		row.get_node("Controls/Ticks").editable = not locked
		row.get_node("Select").text = UiText.t("Frame %d - %d cells") % [index + 1, frames[index].cells.size()]
		row.get_node("Select").set_pressed_no_signal(context.active.selected_frame == index)
		row.get_node("Controls/Ticks").text = str(frames[index].ticks)
		row.get_node("Controls/TickDown").disabled = locked or frames[index].ticks == 1
		row.get_node("Controls/TickUp").disabled = locked or frames[index].ticks == 2147483647
		row.get_node("Controls/Up").disabled = locked or index == 0
		row.get_node("Controls/Down").disabled = locked or index == frames.size() - 1
		row.get_node("Controls/Delete").disabled = locked or frames.size() == 1
	$Add.disabled = locked or frames.size() == 100

func clear_binding() -> void:
	_finish_step()
	for row in $Rows.get_children():
		# Disconnect before removing a focused input so focus exit cannot edit a stale row.
		for control in [row.get_node("Select"), row.get_node("Controls/Ticks"), row.get_node("Controls/TickDown"), row.get_node("Controls/TickUp"), row.get_node("Controls/Up"), row.get_node("Controls/Down"), row.get_node("Controls/Delete")]:
			for signal_name in ["pressed", "button_down", "button_up", "text_submitted", "focus_exited"]:
				if not control.has_signal(signal_name): continue
				for connection in control.get_signal_connection_list(signal_name):
					if connection.callable.is_custom(): control.disconnect(signal_name, connection.callable)
		$Rows.remove_child(row)
		row.queue_free()

func commit() -> void:
	for index in $Rows.get_child_count():
		if $Rows.get_child(index).get_node("Controls/Ticks").has_focus(): _submit_ticks(index)

func _submit_ticks(index: int) -> void:
	var control: LineEdit = $Rows.get_child(index).get_node("Controls/Ticks")
	var current: int = _context.selected_node().props.detection_action[index].ticks
	if control.text == str(current): return
	var parsed := StrictJson.parse(control.text)
	if not parsed.ok:
		_context.reject_form(_context.selected_id(), "detection_action[%d].ticks" % index, "PROPERTY_TYPE", UiText.t("Duration / tick must be an integer"))
	else: _context.set_frame_ticks(index, parsed.value)
	_context.active.history.seal()

func _step_tick() -> void:
	var ticks: int = _context.selected_node().props.detection_action[_step_index].ticks + _step_direction
	if ticks < 1 or ticks > 2147483647:
		_finish_step()
		return
	_context.set_frame_ticks(_step_index, ticks)

func _finish_step() -> void:
	$Repeat.stop()
	if _step_index < 0: return
	_step_index = -1
	_step_session.history.seal()
	_step_session = null
