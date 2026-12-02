## A native window containing exactly the workspace's MapView packed scene.
class_name GridInitWindow
extends Window

signal map_created(draft: SceneDocument, source_path: String)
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
var measure_tool := CanvasTools.create(&"measure") as MeasureTool
var offset_tool := CanvasTools.create(&"offset") as OffsetTool
var _draft: SceneDocument
var _source_path := ""
var _calculation := {}
var _measured_px := 0.0

func _ready() -> void:
	%NavigationHint.text = UiText.t("After previewing, drag the basemap to align it with the grid.\n%s + left drag always pans the camera.") % MapView.navigation_modifier_name()
	close_requested.connect(cancel)
	%CancelButton.pressed.connect(cancel)
	%FitButton.pressed.connect(map_view.reset_view)
	%ActualSizeButton.pressed.connect(func() -> void: map_view.zoom_step(1.0 / map_view.zoom))
	%ZoomOutButton.pressed.connect(func() -> void: map_view.zoom_step(1.0 / 1.15))
	%ZoomInButton.pressed.connect(func() -> void: map_view.zoom_step(1.15))
	map_view.zoom_changed.connect(func(value: float) -> void: %ZoomLabel.text = "%.0f%%" % (value * 100))
	measure_button.toggled.connect(func(on: bool) -> void:
		map_view.set_tool(measure_tool if on else CanvasTools.create(&"select")))
	offset_button.toggled.connect(func(on: bool) -> void:
		map_view.set_tool(offset_tool if on else CanvasTools.create(&"select")))
	map_view.tool_changed.connect(func(mode: StringName) -> void:
		measure_button.set_pressed_no_signal(mode == "measure")
		offset_button.set_pressed_no_signal(mode == "offset"))
	measure_tool.started.connect(_on_measurement_started)
	measure_tool.canceled.connect(_recalculate)
	measure_tool.finished.connect(_on_measurement_finished)
	offset_tool.changed.connect(func(offset: Vector2) -> void: _edit_draft(func(tx: SceneTransaction) -> void: tx.set_value("image", "offset", offset)))
	real_length.text_changed.connect(func(_value: String) -> void: _recalculate())
	cell_length.text_changed.connect(func(_value: String) -> void: _recalculate())
	preview_button.pressed.connect(preview_grid)
	create_button.pressed.connect(finish)

func begin(path: String, texture: Texture2D) -> void:
	_source_path = path
	_draft = SceneDocument.create(path.get_file().get_basename(), NodeTypes.spec(&"Basemap", "path").default,
		Vector2i(texture.get_width(), texture.get_height()), Vector2.ZERO, Vector2(texture.get_width(), 0), 1.0, 1.0, 1, 1)
	map_view.grid_enabled = false
	map_view.measurement_enabled = false
	_measured_px = 0
	_calculation.clear()
	map_view.set_document(_draft, texture)
	real_length.text = ""
	real_length.editable = false
	cell_length.text = "1"
	preview_button.disabled = true
	offset_button.disabled = true
	create_button.disabled = true
	%ImageTitle.text = "%s  ·  %d × %d px" % [path.get_file(), texture.get_width(), texture.get_height()]
	message.text = UiText.t("Click Measure and draw a straight line on the basemap with the left mouse button.")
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
	map_view.set_document(null)
	_draft = null
	_calculation.clear()
	hide()

func _clear_preview() -> void:
	map_view.grid_enabled = false
	offset_button.disabled = true
	offset_button.set_pressed_no_signal(false)
	create_button.disabled = true
	if map_view.tool.id == &"offset": map_view.set_tool(CanvasTools.create(&"select"))
	map_view.refresh_grid()

func _on_measurement_started() -> void:
	_measured_px = 0
	_calculation.clear()
	map_view.measurement_enabled = false
	_clear_preview()
	real_length.editable = false
	real_length.text = ""
	cell_length.text = "1"
	preview_button.disabled = true
	message.text = UiText.t("Release to finish measuring; measuring again clears the previous length and grid preview.")

func _on_measurement_finished(start: Vector2, end: Vector2) -> void:
	map_view.set_tool(CanvasTools.create(&"select"))
	_measured_px = start.distance_to(end)
	if _measured_px >= 1.0:
		_edit_draft(func(tx: SceneTransaction) -> void:
			tx.set_value("image", "measure_start", start)
			tx.set_value("image", "measure_end", end))
		map_view.measurement_enabled = true
	else: _measured_px = 0.0
	real_length.editable = _measured_px > 0
	_recalculate()
	if real_length.editable: real_length.grab_focus()

func _positive_number(text_value: String) -> float:
	var cleaned := text_value.strip_edges().replace(",", ".")
	if not cleaned.is_valid_float():
		return 0.0
	var value := cleaned.to_float()
	return value if is_finite(value) and value > 0 else 0.0

func _recalculate() -> void:
	if _draft == null:
		return
	_clear_preview()
	_calculation = GridCalibration.calculate(Vector2(_draft.node("image").props.size), _measured_px,
		_positive_number(real_length.text), _positive_number(cell_length.text))
	preview_button.disabled = not _calculation.ok
	message.add_theme_color_override("font_color", EditorStyle.TEXT_DIM if _calculation.ok else Color("e6b47c"))
	if _calculation.ok:
		message.text = UiText.t("Expected %d x %d = %d cells - %s m per cell - Click Preview Grid.") % [_calculation.w, _calculation.h, _calculation.count, cell_length.text.strip_edges()]
	elif _measured_px <= 0:
		message.text = UiText.t("Measure a straight line on the basemap first (at least one image pixel).")
	elif _positive_number(real_length.text) <= 0:
		message.text = UiText.t("Measurement %.1f px - Enter its real-world length (m).") % _measured_px
	else:
		message.text = _calculation.error

func preview_grid() -> void:
	_edit_draft(func(tx: SceneTransaction) -> void:
		tx.set_value("image", "real_length_m", _positive_number(real_length.text))
		tx.set_value("grid", "cell_m", _positive_number(cell_length.text))
		SceneOps.resize_grid(tx, _calculation.w, _calculation.h))
	map_view.grid_enabled = true
	map_view.refresh_grid()
	map_view.reset_view()
	offset_button.disabled = false
	create_button.disabled = false
	message.text = UiText.t("%d x %d = %d cells - Use Image Offset to drag the basemap into alignment with the fixed grid.") % [_calculation.w, _calculation.h, _calculation.count]

func finish() -> void:
	var result := _draft
	var source := _source_path
	cancel()
	map_created.emit(result, source)

func _edit_draft(build: Callable) -> void:
	var tx := SceneTransaction.new(_draft, UiText.t("Calibrate basemap"))
	build.call(tx)
	var errors := tx.validate()
	if not errors.is_empty():
		message.text = UiText.render(errors[0].text)
		return
	var change := tx.commit()
	if change != null: change.apply(_draft)
	map_view.scene.queue_redraw()
