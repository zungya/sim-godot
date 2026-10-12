## Shared verification output and ownership of disposable project folders.
class_name VerifySuite extends SceneTree

var checks := 0
var failures: Array[String] = []
var _temp_dirs: Array[String] = []

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func frames(count := 8) -> void:
	for index in count:
		await process_frame

func temp_dir(prefix: String) -> String:
	var folder := ProjectSettings.globalize_path("user://%s_%d_%d_%d" % [prefix, OS.get_process_id(), Time.get_ticks_usec(), _temp_dirs.size()])
	var error := DirAccess.make_dir_recursive_absolute(folder)
	assert(error == OK, "Cannot create verification directory: " + folder)
	_temp_dirs.append(folder)
	return folder

func finish(title: String, suffix := "") -> void:
	_cleanup()
	print(title, " verification: ", checks, " checks, ", failures.size(), " failures", suffix)
	quit(0 if failures.is_empty() else 1)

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
