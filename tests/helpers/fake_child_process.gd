## Stand-in middleware process: tests write its output and decide when and how it exits.
class_name FakeChildProcess extends ChildProcess

var alive := true
var code := 0
var terminations := 0
## False keeps the process alive after terminate() so a test can observe the stopping state.
var exit_on_terminate := true
var _pending_output := PackedByteArray()
var _pending_errors := PackedByteArray()

func print_line(text: String) -> void:
	_pending_output.append_array((text + "\n").to_utf8_buffer())

func ready_line(port := 5578, panel := "http://127.0.0.1:8765/") -> void:
	print_line(JSON.stringify({"type": "ready", "host": "127.0.0.1", "port": port, "panel": panel, "source": {"kind": "godot", "port": 5577, "scene": ""}}))

func exit(exit_code: int, errors := "") -> void:
	_pending_errors.append_array(errors.to_utf8_buffer())
	code = exit_code
	alive = false

func read_output() -> PackedByteArray:
	var chunk := _pending_output
	_pending_output = PackedByteArray()
	return chunk

func read_errors() -> PackedByteArray:
	var chunk := _pending_errors
	_pending_errors = PackedByteArray()
	return chunk

func running() -> bool:
	return alive

func exit_code() -> int:
	return code

func terminate() -> void:
	terminations += 1
	if exit_on_terminate: exit(0)

func kill() -> void:
	alive = false
