## Shared verification output and ownership of disposable project folders.
class_name VerifySuite extends SceneTree

## A script error aborts the running test coroutine, so finish() is never reached.
class ErrorWatch extends Logger:
	var _mutex := Mutex.new()
	var _error := ""
	var error: String:
		get:
			_mutex.lock()
			var value := _error
			_mutex.unlock()
			return value
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		if error_type != ERROR_TYPE_WARNING and _error.is_empty():
			_error = "%s:%d %s" % [file.get_file(), line, code if rationale.is_empty() else rationale]
		_mutex.unlock()

const STALL_SECONDS := 20
var checks := 0
var failures: Array[String] = []
var _temp_dirs: Array[String] = []
var _watch := _install_watch()
var _progress_msec := Time.get_ticks_msec()
var _stopped := false

func check(ok: bool, message: String) -> void:
	if _stopped: return
	_progress_msec = Time.get_ticks_msec()
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
		_abort("assertion failed: " + message)

func frames(count := 8) -> void:
	_progress_msec = Time.get_ticks_msec()
	for index in count:
		await process_frame

func temp_dir(prefix: String) -> String:
	var folder := ProjectSettings.globalize_path("user://%s_%d_%d_%d" % [prefix, OS.get_process_id(), Time.get_ticks_usec(), _temp_dirs.size()])
	var error := DirAccess.make_dir_recursive_absolute(folder)
	assert(error == OK, "Cannot create verification directory: " + folder)
	_temp_dirs.append(folder)
	return folder

func finish(title: String, suffix := "") -> void:
	_stopped = true
	_cleanup()
	print(title, " verification: ", checks, " checks, ", failures.size(), " failures", suffix)
	quit(0 if failures.is_empty() else 1)

## Stop at once instead of idling until the runner's time limit.
func _process(_delta: float) -> bool:
	if _stopped: return false
	if not _watch.error.is_empty(): _abort("error at " + _watch.error)
	elif Time.get_ticks_msec() - _progress_msec > STALL_SECONDS * 1000: _abort("no check or frame wait for %d s" % STALL_SECONDS)
	return false

func _abort(reason: String) -> void:
	_stopped = true
	print("Suite aborted after ", checks, " checks: ", reason)
	quit(1)

func _install_watch() -> ErrorWatch:
	var watch := ErrorWatch.new()
	OS.add_logger(watch)
	return watch

func _finalize() -> void:
	_cleanup()

func _cleanup() -> void:
	for folder in _temp_dirs:
		_remove_tree(folder)
	_temp_dirs.clear()

func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	for file in directory.get_files():
		_remove_path(path.path_join(file))
	for child in directory.get_directories():
		if directory.is_link(child):
			_remove_path(path.path_join(child))
		else:
			_remove_tree(path.path_join(child))
	_remove_path(path)

func _remove_path(path: String) -> void:
	var error := DirAccess.remove_absolute(path)
	if error != OK:
		var message := "Cannot remove verification path: " + path
		failures.append(message)
		push_error(message)
