## A native window containing exactly the workspace's MapView packed scene.
class_name GridInitWindow
extends Window

signal map_created(map: Dictionary)
const DEFAULT_SIZE := Vector2i(1280, 840)
const MIN_SIZE := Vector2i(1100, 740)
@onready var map_view: MapView = %MapView
@onready var measure_button: Button = %MeasureButton
@onready var real_length: LineEdit = %RealLength
@onready var cell_length: LineEdit = %CellLength
@onready var preview_button: Button = %PreviewButton
@onready var offset_button: Button = %OffsetButton
@onready var create_button: Button = %CreateButton
@onready var message: Label = %Message
var _draft := {}
var _calculation := {}
var _measured_px := 0.0

func _ready() -> void:
	map_view.calibration_mode = true
	%NavigationHint.text = "预览后可拖动底图对齐网格。\n%s + 左键拖动始终移动摄像头。" % MapView.navigation_modifier_name()
	close_requested.connect(cancel)
	%CancelButton.pressed.connect(cancel)
	%FitButton.pressed.connect(map_view.reset_view)
	%ActualSizeButton.pressed.connect(func() -> void: map_view.zoom_step(1.0 / map_view.zoom))
	%ZoomOutButton.pressed.connect(func() -> void: map_view.zoom_step(1.0 / 1.15))
	%ZoomInButton.pressed.connect(func() -> void: map_view.zoom_step(1.15))
	map_view.zoom_changed.connect(func(value: float) -> void: %ZoomLabel.text = "%.0f%%" % (value * 100))
	measure_button.toggled.connect(func(on: bool) -> void:
		map_view.set_interaction("measure" if on else "select"))
	offset_button.toggled.connect(func(on: bool) -> void:
		map_view.set_interaction("offset" if on else "select"))
	map_view.interaction_changed.connect(func(mode: String) -> void:
		measure_button.set_pressed_no_signal(mode == "measure")
		offset_button.set_pressed_no_signal(mode == "offset"))
	map_view.measurement_started.connect(_on_measurement_started)
	map_view.measurement_finished.connect(_on_measurement_finished)
	real_length.text_changed.connect(func(_value: String) -> void: _recalculate())
	cell_length.text_changed.connect(func(_value: String) -> void: _recalculate())
	preview_button.pressed.connect(preview_grid)
	create_button.pressed.connect(finish)

func begin(path: String, texture: Texture2D) -> void:
	_draft = GridCalibration.make_draft(path, texture)
	_measured_px = 0
	_calculation.clear()
	map_view.setup(_draft)
	real_length.text = ""
	real_length.editable = false
	cell_length.text = "1"
	preview_button.disabled = true
	offset_button.disabled = true
	create_button.disabled = true
	%ImageTitle.text = "%s  ·  %d × %d px" % [path.get_file(), texture.get_width(), texture.get_height()]
	message.text = "点击「测量」，在底图上按住左键画一条直线。"
	message.add_theme_color_override("font_color", EditorStyle.TEXT_DIM)
	# Size follows the desktop, never the image dimensions or the form's contents.
	var desktop := DisplayServer.screen_get_usable_rect(get_parent().get_window().current_screen)
	var requested := default_size_for_screen(desktop.size)
	min_size = Vector2i(mini(MIN_SIZE.x, requested.x), mini(MIN_SIZE.y, requested.y))
	popup_centered(requested)
	map_view.reset_view.call_deferred()

static func default_size_for_screen(usable_size: Vector2i) -> Vector2i:
	if usable_size.x <= 0 or usable_size.y <= 0:
		return DEFAULT_SIZE
	# Roughly half the desktop area; keep enough room for the preview and form.
	var available := (Vector2(usable_size) - Vector2(48, 64)).max(Vector2.ONE)
	var desired := (Vector2(usable_size) * sqrt(0.5)).max(Vector2(DEFAULT_SIZE))
	return Vector2i(desired.min(available).round())

func cancel() -> void:
	map_view.setup({})
	_draft.clear()
	_calculation.clear()
	hide()

func _clear_preview() -> void:
	if _draft.is_empty():
		return
	_draft.grid_visible = false
	_draft.w = 0
	_draft.h = 0
	_draft.cell = 0.0
	offset_button.disabled = true
	offset_button.set_pressed_no_signal(false)
	create_button.disabled = true
	if map_view.interaction == "offset":
		map_view.set_interaction("select")
	map_view.refresh_grid()

func _on_measurement_started() -> void:
	_measured_px = 0
	_calculation.clear()
	_clear_preview()
	real_length.editable = false
	real_length.text = ""
	cell_length.text = "1"
	preview_button.disabled = true
	message.text = "松开鼠标完成测量；重新测量会清空之前的长度与网格预览。"

func _on_measurement_finished(length_px: float) -> void:
	_measured_px = length_px
	real_length.editable = length_px > 0
	_recalculate()
	if length_px > 0:
		real_length.grab_focus()

func _positive_number(text_value: String) -> float:
	var cleaned := text_value.strip_edges().replace(",", ".")
	if not cleaned.is_valid_float():
		return 0.0
	var value := cleaned.to_float()
	return value if is_finite(value) and value > 0 else 0.0

func _recalculate() -> void:
	if _draft.is_empty():
		return
	_clear_preview()
	_calculation = GridCalibration.calculate(_draft.image_size, _measured_px,
		_positive_number(real_length.text), _positive_number(cell_length.text))
	preview_button.disabled = not _calculation.ok
	message.add_theme_color_override("font_color", EditorStyle.TEXT_DIM if _calculation.ok else Color("e6b47c"))
	if _calculation.ok:
		message.text = "预计 %d × %d = %d 个单元格 · 每格 %s m · 点击「预览网格」查看。" % [_calculation.w, _calculation.h, _calculation.count, cell_length.text.strip_edges()]
	elif _measured_px <= 0:
		message.text = "请先在底图上测量一条直线（至少 1 个图片像素）。"
	elif _positive_number(real_length.text) <= 0:
		message.text = "测量线 %.1f px · 请输入这条线对应的真实长度（m）。" % _measured_px
	else:
		message.text = _calculation.error

func preview_grid() -> void:
	if not _calculation.get("ok", false):
		return
	for key in ["w", "h", "cell", "cell_m", "meters_per_pixel"]:
		_draft[key] = _calculation[key]
	_draft.grid_visible = true
	map_view.refresh_grid()
	map_view.reset_view()
	offset_button.disabled = false
	create_button.disabled = false
	message.text = "%d × %d = %d 个单元格 · 可点击「图片偏移」拖动底图，与固定网格对齐。" % [_draft.w, _draft.h, _calculation.count]

func finish() -> void:
	if create_button.disabled or not map_view.has_grid():
		return
	_draft.measure_start = map_view.measure_start
	_draft.measure_end = map_view.measure_end
	_draft.real_length_m = _positive_number(real_length.text)
	var result := _draft.duplicate(true)
	cancel()
	map_created.emit(result)
