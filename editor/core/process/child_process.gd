## A spawned program with non-blocking pipes; terminate() asks it to exit so wrappers such as uv forward the stop.
class_name ChildProcess extends RefCounted

var pid := 0
var _stdio: FileAccess
var _stderr: FileAccess
var _running := true
var _exit_code := -1

static func spawn(program: String, arguments: PackedStringArray) -> ChildProcess:
	var info := OS.execute_with_pipe(program, arguments, false)
	if info.is_empty(): return null
	var process := ChildProcess.new()
	process.pid = info.pid
	process._stdio = info.stdio
	process._stderr = info.stderr
	return process

## Runs to completion with a deadline; a program still running at the deadline is killed.
static func run(program: String, arguments: PackedStringArray, timeout_msec: int) -> Dictionary:
	var process := spawn(program, arguments)
	if process == null: return {"started": false, "timed_out": false, "code": -1, "output": ""}
	var output := PackedByteArray()
	var deadline := Time.get_ticks_msec() + timeout_msec
	while process.running():
		output.append_array(process.read_output())
		process.read_errors()
		if Time.get_ticks_msec() > deadline:
			process.kill()
			return {"started": true, "timed_out": true, "code": -1, "output": ""}
		OS.delay_msec(5)
	var rest := process.read_output()
	while not rest.is_empty():
		output.append_array(rest)
		rest = process.read_output()
	return {"started": true, "timed_out": false, "code": process.exit_code(), "output": output.get_string_from_utf8()}

## Bytes written to stdout since the previous read; empty when nothing is pending.
func read_output() -> PackedByteArray:
	return _stdio.get_buffer(4096)

func read_errors() -> PackedByteArray:
	return _stderr.get_buffer(4096)

func running() -> bool:
	if _running and not OS.is_process_running(pid):
		_running = false
		_exit_code = OS.get_process_exit_code(pid)
	return _running

## Valid once running() has returned false.
func exit_code() -> int:
	return _exit_code

## SIGTERM lets uv forward the stop on Unix; Windows must terminate the entire uv/Python tree.
static func stop_command(process_id: int, platform: String) -> Dictionary:
	if platform == "Windows": return {"program": "taskkill", "arguments": PackedStringArray(["/PID", str(process_id), "/T", "/F"])}
	return {"program": "kill", "arguments": PackedStringArray(["-TERM", str(process_id)])}

func terminate() -> void:
	if not _running: return
	var command := stop_command(pid, OS.get_name())
	OS.execute(command.program, command.arguments)

func kill() -> void:
	if not _running: return
	if OS.get_name() == "Windows":
		terminate()
		# taskkill is external: collect our own child's exit status through running().
		running()
		return
	OS.kill(pid)
	# OS.kill already reaps the child, so the process must not be queried again.
	_running = false
