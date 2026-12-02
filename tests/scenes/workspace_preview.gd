## Development entry: reuse the application and open the example map immediately.
class_name WorkspacePreview
extends Control

@export_file("*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp") var image_path := "res://tests/fixtures/workspace/example.png"
@export_dir var project_root := "user://workspace_preview_v10"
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
		_fail(UiText.t("Preview measurement endpoints must be inside the basemap."))
		return
	var calculated := GridCalibration.calculate(bounds.size, measure_start.distance_to(measure_end), real_length_m, cell_length_m)
	if not calculated.ok:
		_fail(calculated.error)
		return
	var folder := ProjectSettings.globalize_path(project_root)
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not application.project_manager.open_project(folder):
		_fail(UiText.t("Cannot open the preview project directory."))
		return
	var workspace := application.workspace
	if workspace.context.documents.is_empty():
		var draft := SceneDocument.create(image_path.get_file().get_basename(), NodeTypes.spec(&"Basemap", "path").default,
			image.get_size(), measure_start, measure_end, real_length_m, cell_length_m, calculated.w, calculated.h)
		var tx := SceneTransaction.new(draft, "Basemap offset")
		tx.set_value("image", "offset", image_offset)
		var errors := tx.validate()
		if not errors.is_empty():
			_fail(errors[0].message)
			return
		var change := tx.commit()
		if change != null: change.apply(draft)
		if not workspace.project_controller.create_map(draft, ProjectSettings.globalize_path(image_path)):
			_fail(UiText.t("Cannot create the preview map."))
			return
	get_window().title = "sim-front — Workspace Preview"

func _fail(message: String) -> void:
	startup_error = message
	$StartupError.dialog_text = UiText.core(message)
	$StartupError.popup_centered()
