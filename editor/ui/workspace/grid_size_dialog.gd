## Adjust row/column counts without changing the existing calibration.
class_name GridSizeDialog
extends ConfirmationDialog

signal size_confirmed(columns: int, rows: int)
@onready var columns_edit: LineEdit = %Columns
@onready var rows_edit: LineEdit = %Rows
@onready var summary: Label = %Summary

func _ready() -> void:
	get_ok_button().text = "应用"
	get_cancel_button().text = "取消"
	columns_edit.text_changed.connect(func(_text: String) -> void: _update_form())
	rows_edit.text_changed.connect(func(_text: String) -> void: _update_form())
	columns_edit.text_submitted.connect(func(_text: String) -> void: rows_edit.grab_focus())
	rows_edit.text_submitted.connect(func(_text: String) -> void: _apply())
	confirmed.connect(_apply)
	close_requested.connect(hide)

func begin(document: SceneDocument) -> void:
	columns_edit.text = str(document.grid_size().x)
	rows_edit.text = str(document.grid_size().y)
	%MapName.text = document.display_name()
	_update_form()
	popup_centered(Vector2i(480, 300))
	columns_edit.grab_focus()
	columns_edit.select_all()

func _positive_integer(value: String) -> int:
	var cleaned := value.strip_edges()
	if not cleaned.is_valid_int():
		return 0
	var number := cleaned.to_int()
	return number if number > 0 and number <= GridCalibration.MAX_CELLS else 0

func _update_form() -> void:
	var columns := _positive_integer(columns_edit.text)
	var rows := _positive_integer(rows_edit.text)
	var valid := columns > 0 and rows > 0 and columns * rows <= GridCalibration.MAX_CELLS
	get_ok_button().disabled = not valid
	summary.add_theme_color_override("font_color", EditorStyle.TEXT_DIM if valid else Color("e6b47c"))
	if columns == 0 or rows == 0:
		summary.text = "n、m 必须是 1 至 10,000 之间的整数。"
	elif not valid:
		summary.text = "%d × %d = %d 格，超过 10,000 上限。" % [columns, rows, columns * rows]
	else:
		summary.text = "%d × %d = %d 个单元格" % [columns, rows, columns * rows]

func _apply() -> void:
	if not visible:
		return
	_update_form()
	if get_ok_button().disabled:
		return
	var columns := _positive_integer(columns_edit.text)
	var rows := _positive_integer(rows_edit.text)
	hide()
	size_confirmed.emit(columns, rows)
