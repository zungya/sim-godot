## Starts, watches and stops this editor's monitoring middleware: at most one uv process, Godot source
## on the editor's external port. Tests replace spawn and open_url instead of starting a real browser.
## The node always processes, so a stop requested by closing the project completes on the manager page.
class_name GatewayController extends Node

signal state_changed
signal settings_requested(category: StringName)

enum State { IDLE, STARTING, READY, STOPPING }
const HOST := "127.0.0.1"
const EXIT_WAIT_MSEC := 3000
const ERROR_LIMIT := 8192
## Middleware defaults; the real launch check points them at free ports.
var listen_port := 5578
var panel_port := 8765
var spawn: Callable = ChildProcess.spawn
var open_url: Callable = OS.shell_open
var state := State.IDLE
## From the ready line: the port external programs connect to and the panel address.
var external_port := 0
var panel_url := ""
var _godot_port := 0
var _context: EditorContext
var _child: ChildProcess
var _output := PackedByteArray()
var _errors := PackedByteArray()

func setup(context: EditorContext) -> void:
	_context = context
	context.settings_changed.connect(_setting_changed)

func can_open() -> bool:
	return state == State.IDLE or state == State.READY

func is_active() -> bool:
	return state == State.STARTING or state == State.READY

## Shown in Output and on the run page while ready: external programs must use the middleware port to be recorded.
func notice() -> String:
	return "监控面板已启动：外部程序连 %s:%d，面板 %s" % [HOST, external_port, panel_url] if state == State.READY else ""

func arguments() -> PackedStringArray:
	return PackedStringArray(["run", "--project", ProjectSettings.globalize_path("res://pysim"), "python", "-m", "pysim.gateway",
		"--godot", str(_context.simulation_port), "--listen", str(listen_port), "--panel", str(panel_port)])

## Starts the middleware when idle and opens its page once ready; when already ready, only opens the page.
func open_panel() -> void:
	if not can_open(): return
	if state == State.READY:
		_open_browser()
		return
	var uv: String = _context.settings.value(&"run", &"uv_path")
	var issue: String = "未设置 uv 路径" if uv.is_empty() else LocalSettings.spec(&"run", &"uv_path").check_program(uv).message
	if not issue.is_empty():
		_fail("无法启动监控面板：%s。请在设置的「运行」分类中选择 uv 可执行文件。" % issue.trim_suffix("。"))
		settings_requested.emit(&"run")
		return
	var pysim := ProjectSettings.globalize_path("res://pysim")
	if not DirAccess.dir_exists_absolute(pysim):
		_fail("无法启动监控面板：找不到 pysim 目录 " + pysim)
		return
	var command := arguments()
	_child = spawn.call(uv, command)
	if _child == null:
		_fail("无法启动监控面板：无法创建 uv 进程。")
		return
	_output.clear()
	_errors.clear()
	_godot_port = _context.simulation_port
	state = State.STARTING
	_context.log_message.emit("正在启动监控面板中间件：%s %s" % [uv, " ".join(command)], &"info")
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
	if _child == null: return
	# Pipes are drained every frame so the middleware never blocks on a full buffer.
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
		_fail("监控面板启动失败：无法识别中间件的就绪信息：" + line)
		_child.terminate()
		state = State.STOPPING
		state_changed.emit()
		return
	external_port = parsed.value.port
	panel_url = parsed.value.panel
	state = State.READY
	_context.log_message.emit(notice(), &"info")
	state_changed.emit()
	_open_browser()

func _is_ready(value: Variant) -> bool:
	if not value is Dictionary: return false
	var fields: Dictionary = value
	return typeof(fields.get("type")) == TYPE_STRING and fields.type == "ready" and typeof(fields.get("port")) == TYPE_INT \
		and typeof(fields.get("panel")) == TYPE_STRING and String(fields.panel).begins_with("http://%s:" % HOST)

func _exited() -> void:
	var previous := state
	var errors := _errors.get_string_from_utf8().strip_edges()
	var reason := "%s（退出码 %d）" % [errors if not errors.is_empty() else "中间件没有输出原因", _child.exit_code()]
	_child = null
	state = State.IDLE
	panel_url = ""
	match previous:
		State.STOPPING: _context.log_message.emit("监控面板已停止。", &"info")
		State.STARTING: _fail("监控面板启动失败：" + reason)
		State.READY: _fail("监控面板中间件意外退出：" + reason)
	state_changed.emit()

func _open_browser() -> void:
	var result: int = open_url.call(panel_url)
	if result != OK: _fail("无法打开浏览器（%s），请手动访问 %s" % [error_string(result), panel_url])

func _fail(message: String) -> void:
	_context.notice.emit(message)
	_context.log_message.emit(message, &"error")
	_context.output_requested.emit()

func _setting_changed(category: StringName, key: StringName) -> void:
	if is_active() and category == &"run" and key == &"external_port":
		_context.log_message.emit("外部端口已改为 %d；运行中的监控面板仍转发到 %s:%d，停止后重新启动监控面板即可改用新端口。" % [_context.simulation_port, HOST, _godot_port], &"warning")
