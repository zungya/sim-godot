## Import a calibrated image or create a grid on an owned black PNG.
class_name NewMapDialog
extends AcceptDialog

signal image_selected(path: String, texture: Texture2D)
signal black_requested(columns: Variant, rows: Variant, cell_m: Variant)
@onready var image_dialog: FileDialog = $ImageDialog
@onready var import_button: Button = %Import
@onready var create_button: Button = %Create
@onready var columns: LineEdit = %Columns
@onready var rows: LineEdit = %Rows
@onready var cell_m: LineEdit = %CellSize
@onready var error_label: Label = $Margin/Form/Error

func _ready() -> void:
	get_ok_button().text = UiText.t("Cancel")
	if OS.get_name() == "macOS":
		image_dialog.add_filter("*.avif, *.heic, *.heif", UiText.t("AVIF / HEIF basemap (system decoder)"))
	confirmed.connect(hide)
	import_button.pressed.connect(func() -> void: image_dialog.popup_centered_ratio(0.75))
	create_button.pressed.connect(func() -> void: black_requested.emit(_value(columns), _value(rows), _value(cell_m)))
	image_dialog.file_selected.connect(load_basemap)

func show_form() -> void:
	error_label.text = ""
	popup_centered(Vector2i(640, 340))

func load_basemap(path: String) -> bool:
	var result := BasemapLoader.load_image(path)
	if not result.ok:
		error_label.text = UiText.core(result.error)
		return false
	var texture := ImageTexture.create_from_image(result.image)
	image_dialog.hide()
	hide()
	image_selected.emit(path, texture)
	return true

func dismiss() -> void:
	image_dialog.hide()
	hide()

func _value(field: LineEdit) -> Variant:
	var parsed := StrictJson.parse(field.text)
	return parsed.value if parsed.ok else field.text

func show_error(message: String) -> void:
	error_label.text = UiText.core(message)
