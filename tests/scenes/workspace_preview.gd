## Development entry: reuse the application and open the example map immediately.
class_name WorkspacePreview
extends Control

@export_file("*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp") var image_path := "res://tests/fixtures/workspace/example.png"
@export var measure_start := Vector2(110, 330)
@export var measure_end := Vector2(110, 514)
@export var real_length_m := 150.0
@export var cell_length_m := 20.0
@export var image_offset := Vector2.ZERO
@onready var application: EditorApplication = $Application
var startup_error := ""

func _ready() -> void:
	var loaded := BasemapLoader.load_image(image_path)
	if not loaded.ok:
		_fail(loaded.error)
		return
	var image: Image = loaded.image
	var bounds := Rect2(Vector2.ZERO, Vector2(image.get_size()))
	if not measure_start.is_finite() or not measure_end.is_finite() or not bounds.has_point(measure_start) or not bounds.has_point(measure_end):
		_fail("测试测量线的端点必须位于底图内。")
		return
	var calculated := GridCalibration.calculate(bounds.size, measure_start.distance_to(measure_end), real_length_m, cell_length_m)
	if not calculated.ok:
		_fail(calculated.error)
		return
	var folder := ProjectSettings.globalize_path(image_path).get_base_dir()
	if not application.project_manager.open_project(folder):
		_fail("无法打开测试底图所在目录。")
		return
	if FileAccess.file_exists(folder.path_join(ProjectStore.MANIFEST)):
		application.workspace.viewport_workspace.output_panel.log_message("Development preview · restored saved project")
		get_window().title = "sim-front — Workspace Preview"
		return
	var draft := GridCalibration.make_draft(image_path, ImageTexture.create_from_image(image))
	for key in ["w", "h", "cell", "cell_m", "meters_per_pixel"]:
		draft[key] = calculated[key]
	draft.grid_visible = true
	draft.measure_start = measure_start
	draft.measure_end = measure_end
	draft.real_length_m = real_length_m
	draft.image_offset = image_offset
	application.workspace.set_map(draft)
	application.workspace.map_view.reset_view.call_deferred()
	application.workspace.viewport_workspace.output_panel.log_message("Development preview · %s · %d × %d · %s m / cell" % [draft.name, draft.w, draft.h, str(draft.cell_m)])
	get_window().title = "sim-front — Workspace Preview"

func _fail(message: String) -> void:
	startup_error = message
	$StartupError.dialog_text = message
	$StartupError.popup_centered()
