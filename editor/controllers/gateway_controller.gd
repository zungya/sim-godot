## Starts, watches and stops this editor's monitoring panel (at most one uv process, given the editor's
## simulation port), and drives the formatInput run: attach to the panel, start it when nothing listens,
## then attach again. Tests replace spawn and open_url instead of starting a real browser.
## The node always processes, so a stop requested by closing the project completes on the manager page.
class_name GatewayController extends Node

signal state_changed
signal settings_requested(category: StringName)

enum State { IDLE, STARTING, READY, STOPPING }
const HOST := "127.0.0.1"
const EXIT_WAIT_MSEC := 3000
const ERROR_LIMIT := 8192
## Normal launches pass the simulation port and language; tests select free ports for every listener.
var listen_port := 0
var panel_port := 0
## Tests isolate the panel settings file as well as the listening ports.
var config_path := ""
var spawn: Callable = ChildProcess.spawn
var open_url: Callable = OS.shell_open
var state := State.IDLE
## From the ready line: the panel address and the simulation port the panel listens on.
var panel_url := ""
var _sim_port := 0
## The current formatInput run asked for the panel to start, and later retried once it was ready.
var _run_started_panel := false
var _run_retried := false
var _start_simulation: Callable
var _refuse_simulation: Callable
var _context: EditorContext
var _child: ChildProcess
var _output := PackedByteArray()
var _errors := PackedByteArray()

func setup(context: EditorContext, start_run: Callable, refuse_run: Callable) -> void:
	_context = context
	_start_simulation = start_run
	_refuse_simulation = refuse_run
	context.settings_changed.connect(_setting_changed)

func can_open() -> bool:
	return state == State.IDLE or state == State.READY

func is_active() -> bool:
	return state == State.STARTING or state == State.READY

## The run page shows where the panel is; the external program port is managed and shown by the panel itself.
func notice() -> String:
	return UiText.t("Panel %s - See the panel for the external program port") % panel_url if state == State.READY else ""

func arguments() -> PackedStringArray:
	var result := PackedStringArray(["run", "--project", ProjectSettings.globalize_path("res://pysim"), "python", "-m", "pysim.gateway", "--sim-port", str(_context.simulation_port)])
	if listen_port > 0: result.append_array(["--listen", str(listen_port)])
	if panel_port > 0: result.append_array(["--panel", str(panel_port)])
	if not config_path.is_empty(): result.append_array(["--config", config_path])
	result.append_array(["--language", EditorLocale.current])
	return result

## Run: a formatInput scene first tries the panel's simulation port; _process starts the panel when refused.
## The editor's panel on an older simulation port refuses only runs that would attach to the panel.
func run_simulation() -> void:
	if _context.simulation == null:
		_run_started_panel = false
		_run_retried = false
	var stale := is_active() and _sim_port != _context.simulation_port
	_start_simulation.call(UiText.t("The editor's monitoring panel is still waiting on simulation port %d. Stop it before using the new simulation port %d.") % [_sim_port, _context.simulation_port] if stale else "")

## Starts the middleware when idle and opens its page once ready; when already ready, only opens the page.
func open_panel() -> void:
	if not can_open(): return
	if state == State.READY:
		_open_browser()
		return
	var uv: String = _context.settings.value(&"run", &"uv_path")
	var issue: String = UiText.t("uv path is not set") if uv.is_empty() else LocalSettings.spec(&"run", &"uv_path").check_program(uv).message
	if not issue.is_empty():
		_fail(UiText.t("Cannot start monitoring panel: %s. Select the uv executable in Settings > Run.") % issue.trim_suffix("."))
		settings_requested.emit(&"run")
		return
	var pysim := ProjectSettings.globalize_path("res://pysim")
	if not DirAccess.dir_exists_absolute(pysim):
		_fail(UiText.t("Cannot start monitoring panel: pysim directory not found: ") + pysim)
		return
	var command := arguments()
	_child = spawn.call(uv, command)
	if _child == null:
		_fail(UiText.t("Cannot start monitoring panel: cannot create the uv process."))
		return
	_output.clear()
	_errors.clear()
	_sim_port = _context.simulation_port
	state = State.STARTING
	_context.log_message.emit(UiText.t("Starting monitoring panel: %s %s") % [uv, " ".join(command)], &"info")
	state_changed.emit()

func stop() -> void:
	if not is_active(): return
	_child.terminate()
	state = State.STOPPING
	state_changed.emit()

## Editor exit: asks the middleware to stop and waits briefly so it does not outlive the editor.
func _exit_tree() -> void:
	if _child == null: return
	if state != State.STOPPING: _child.terminate()
	var deadline := Time.get_ticks_msec() + EXIT_WAIT_MSEC
	while _child.running() and Time.get_ticks_msec() < deadline: OS.delay_msec(10)
	_child = null
	state = State.IDLE

func _process(_delta: float) -> void:
	if _child != null: _poll_child()
	_drive_run()

## A refused formatInput run starts the editor's panel once, then attaches again when it is ready.
func _drive_run() -> void:
	var session := _context.simulation
	if session == null or session.link == null or session.link.state != SimulationLink.State.REFUSED: return
	match state:
		State.IDLE:
			if not _run_started_panel:
				_run_started_panel = true
				open_panel()
			if state == State.IDLE: _refuse_simulation.call(UiText.t("Monitoring panel did not start; cannot attach to %s:%d.") % [HOST, _context.simulation_port])
		State.READY:
			if _run_retried:
				_refuse_simulation.call(UiText.render(SimulationSession.link_failure(session.link.state, session.attached, session.link.port)))
				return
			_run_retried = true
			session.link.connect_to_panel()
		State.STOPPING:
			_refuse_simulation.call(UiText.t("Monitoring panel is stopping; cannot attach."))

func _poll_child() -> void:
	# Pipes are drained every frame so the panel never blocks on a full buffer.
	var output := _child.read_output()
	_errors.append_array(_child.read_errors())
	if _errors.size() > ERROR_LIMIT:
		var cut := _errors.find(10, _errors.size() - ERROR_LIMIT)
		_errors = _errors.slice(cut + 1) if cut >= 0 else PackedByteArray()
	if state == State.STARTING:
		_output.append_array(output)
		if _output.has(10): _accept_ready()
	if not _child.running(): _exited()

func _accept_ready() -> void:
	var line := _output.slice(0, _output.find(10)).get_string_from_utf8()
	var parsed := StrictJson.parse(line)
	if not parsed.ok or not _is_ready(parsed.value):
		_fail(UiText.t("Monitoring panel failed to start: unrecognized ready message: ") + line)
		_child.terminate()
		state = State.STOPPING
		state_changed.emit()
		return
	panel_url = parsed.value.panel
	state = State.READY
	_context.log_message.emit(UiText.t("Monitoring panel started: panel %s, simulation endpoint %s:%d; see the panel for the external program port.") % [panel_url, HOST, _sim_port], &"info")
	state_changed.emit()
	_open_browser()

func _is_ready(value: Variant) -> bool:
	if not value is Dictionary: return false
	var fields: Dictionary = value
	return typeof(fields.get("type")) == TYPE_STRING and fields.type == "ready" and typeof(fields.get("sim_port")) == TYPE_INT and fields.sim_port == _sim_port \
		and typeof(fields.get("port")) == TYPE_INT and typeof(fields.get("panel")) == TYPE_STRING and String(fields.panel).begins_with("http://%s:" % HOST)

func _exited() -> void:
	var previous := state
	var errors := _errors.get_string_from_utf8().strip_edges()
	var reason := UiText.t("%s (exit code %d)") % [errors if not errors.is_empty() else UiText.t("The panel provided no reason"), _child.exit_code()]
	_child = null
	state = State.IDLE
	panel_url = ""
	match previous:
		State.STOPPING: _context.log_message.emit(UiText.t("Monitoring panel stopped."), &"info")
		State.STARTING: _fail(UiText.t("Monitoring panel failed to start: ") + reason)
		State.READY: _fail(UiText.t("Monitoring panel exited unexpectedly: ") + reason)
	state_changed.emit()

func _open_browser() -> void:
	var result: int = open_url.call(panel_url)
	if result != OK: _fail(UiText.t("Cannot open browser (%s). Visit %s manually.") % [error_string(result), panel_url])

func _fail(message: String) -> void:
	_context.notice.emit(message)
	_context.log_message.emit(message, &"error")
	_context.output_requested.emit()

func _setting_changed(category: StringName, key: StringName) -> void:
	if is_active() and category == &"run" and key == &"sim_port":
		_context.log_message.emit(UiText.t("Simulation port changed to %d; the editor's panel is still waiting at %s:%d. Stop the panel before using the new port.") % [_context.simulation_port, HOST, _sim_port], &"warning")
