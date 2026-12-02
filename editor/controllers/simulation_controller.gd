## Owns editor-run lifecycle, wall-clock advancement and retiring panel connections.
class_name SimulationController extends Node

var _context: EditorContext
var _retiring_links: Array[SimulationLink] = []

func setup(context: EditorContext) -> void:
	_context = context

## A non-empty panel_refusal refuses a run that would attach to the panel; local runs ignore it.
func start_simulation(panel_refusal := "") -> void:
	if _context.simulation != null:
		_context.simulation.paused = false
		_context.simulation_changed.emit()
		return
	_context.commit_pending_requested.emit()
	if _context.active == null or _context.active.is_broken():
		_simulation_failure(UiText.t("Please open an undamaged map first."))
		return
	var errors := _context.apply_drafts(_context.active)
	if not errors.is_empty():
		_simulation_failure(errors[0].message)
		return
	for issue in _context.diagnostics.for_scene(_context.active.uid):
		if issue.severity == &"error":
			_simulation_failure(issue.message)
			return
	var scene := SceneExport.encode(_context.active.document)
	if not panel_refusal.is_empty() and SimulationSession.uses_panel(scene):
		_simulation_failure(panel_refusal)
		return
	_context.cancel_placement()
	_context.set_tool(&"select")
	_context.active.selected_frame = -1
	_context.simulation = SimulationSession.new(scene, _context.simulation_port)
	_flush_simulation_logs()
	_context.simulation_changed.emit()
	_request_simulation_input()

func _simulation_failure(message: String) -> void:
	message = UiText.t("Cannot run: ") + UiText.core(message)
	_context.notice.emit(message)
	_context.log_message.emit(message, &"error")
	_context.output_requested.emit()

## A formatInput run that could not attach to the panel ends before it started.
func refuse_simulation(message: String) -> void:
	stop_simulation()
	_simulation_failure(message)

func pause_simulation() -> void:
	if _context.simulation == null: return
	_context.simulation.paused = true
	_context.simulation_changed.emit()

func stop_simulation() -> void:
	if _context.simulation == null: return
	var retiring := _context.simulation.stop()
	if retiring != null: _retiring_links.append(retiring)
	_context.simulation = null
	_context.simulation_changed.emit()

func submit_simulation_action(action: String) -> bool:
	if _context.simulation == null or not _context.simulation.submit(action): return false
	_context.simulation_updated.emit()
	_request_simulation_input()
	return true

func _process(delta: float) -> void:
	for link in _retiring_links.duplicate():
		link.poll()
		if link.ended(): _retiring_links.erase(link)
	if _context.simulation == null: return
	var previous := [_context.simulation.kernel, _context.simulation.kernel.time, _context.simulation.paused, _context.simulation.link_status()]
	var actor := _context.simulation.focus_actor()
	_context.simulation.advance(delta)
	_flush_simulation_logs()
	if _context.simulation.finished:
		var failure := UiText.render(_context.simulation.failure_text) if not _context.simulation.failure_text.is_empty() else ""
		var attached := _context.simulation.attached
		stop_simulation()
		if failure.is_empty(): return
		if not attached:
			_simulation_failure(failure)
			return
		# The panel link is the only way out; once it ends the run cannot continue.
		var message := UiText.t("Simulation ended: ") + UiText.core(failure)
		_context.notice.emit(message)
		_context.log_message.emit(message, &"warning")
		_context.output_requested.emit()
		return
	if previous[2] != _context.simulation.paused: _context.simulation_changed.emit()
	if previous != [_context.simulation.kernel, _context.simulation.kernel.time, _context.simulation.paused, _context.simulation.link_status()]: _context.simulation_updated.emit()
	if actor != _context.simulation.focus_actor() or previous[0] != _context.simulation.kernel: _request_simulation_input()

func _request_simulation_input() -> void:
	var actor := _context.simulation.focus_actor()
	if actor.is_empty(): return
	_context.select(actor)
	_context.simulation_input_requested.emit()

func _flush_simulation_logs() -> void:
	for entry in _context.simulation.kernel.drain_logs():
		_context.log_message.emit("[tick %s] %s" % [Simulation.format_time(entry.time), UiText.core(entry.message)], &"info")
