## Step one selects a basemap. Calibration belongs to the shared-canvas window.
class_name NewMapDialog
extends AcceptDialog

signal image_selected(path: String, texture: Texture2D)
@onready var image_dialog: FileDialog = $ImageDialog
@onready var error_label: Label = $Margin/Form/Error

func _ready() -> void:
	get_ok_button().text = UiText.t("Choose Basemap...")
	if OS.get_name() == "macOS":
		image_dialog.add_filter("*.avif, *.heic, *.heif", UiText.t("AVIF / HEIF basemap (system decoder)"))
	confirmed.connect(func() -> void: image_dialog.popup_centered_ratio(0.75))
	image_dialog.file_selected.connect(load_basemap)

func show_form() -> void:
	error_label.text = ""
	popup_centered(Vector2i(500, 230))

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
