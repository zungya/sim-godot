## Print the authored scene hierarchy without running the application.
## godot --headless --path . -s res://tools/dump_tree.gd
extends SceneTree

func _init() -> void:
	var path := str(ProjectSettings.get_setting("application/run/main_scene"))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			path = argument.trim_prefix("--scene=")
	if not ResourceLoader.exists(path):
		push_error("Scene not found: " + path)
		quit(1)
		return
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("Not a packed scene: " + path)
		quit(1)
		return
	var instance := scene.instantiate()
	_dump(instance, 0)
	instance.free()
	quit()

func _dump(node: Node, depth: int) -> void:
	var scene := " · " + node.scene_file_path if not node.scene_file_path.is_empty() else ""
	print("  ".repeat(depth), node.name, " (", node.get_class(), ")", scene)
	for child in node.get_children():
		_dump(child, depth + 1)
