## Platform selection is tested on the host; no Windows commands are executed here.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _run() -> void:
	check(RuntimePaths.pysim_directory() == ProjectSettings.globalize_path("res://pysim"), "Editor runs use the source pysim directory")
	check(RuntimePaths.pysim_path(true, "Windows", "C:/Godot/Godot.exe", "D:/Source Folder/sim-front/") == "D:/Source Folder/sim-front/pysim", "Editor resource root wins over the executable location")
	check(RuntimePaths.pysim_path(false, "Windows", "C:/Program Folder/sim-front/sim-front.exe", "res://") == "C:/Program Folder/sim-front/pysim", "Windows export uses the executable's sibling directory, including spaces")
	check(RuntimePaths.pysim_path(false, "macOS", "/Applications/Sim Front/sim-front.app/Contents/MacOS/sim-front", "res://") == "/Applications/Sim Front/pysim", "macOS export uses the app bundle's sibling directory")
	var windows := ChildProcess.stop_command(1234, "Windows")
	check(windows.program == "taskkill" and windows.arguments == PackedStringArray(["/PID", "1234", "/T", "/F"]), "Windows stop kills the entire uv/Python process tree")
	for platform in ["macOS", "Linux"]:
		var command := ChildProcess.stop_command(1234, platform)
		check(command.program == "kill" and command.arguments == PackedStringArray(["-TERM", "1234"]), platform + " retains SIGTERM forwarding")
	var folder := temp_dir("portability")
	var documents := folder.path_join("Documents")
	DirAccess.make_dir_absolute(documents)
	check(RuntimePaths.first_directory(PackedStringArray([documents, folder])) == documents, "Existing Documents is preferred")
	check(RuntimePaths.first_directory(PackedStringArray(["", folder.path_join("missing"), folder])) == folder, "An absent Documents/HOME still has a usable profile fallback")
	check(DirAccess.dir_exists_absolute(RuntimePaths.user_directory()), "The actual default directory exists")
	var translation: Translation = load("res://editor/i18n/zh_CN.po")
	for pair in [["Windows", "C:/Users/<name>/.local/bin/uv.exe"], ["macOS", "/opt/homebrew/bin/uv"], ["Linux", "/usr/local/bin/uv"]]:
		var hint := LocalSettings.uv_hint(pair[0])
		check(hint.contains(pair[1]) and not translation.get_message(hint).is_empty(), "uv hint and Chinese catalog cover " + pair[0])
	finish("Portability")
