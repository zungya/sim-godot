## The calibration window owns the draft; the tool only returns image-pixel endpoints.
class_name MeasureTool extends CanvasTool

signal started
signal canceled
signal finished(start: Vector2, end: Vector2)
var _start := Vector2.ZERO
var _end := Vector2.ZERO

func cursor() -> Control.CursorShape:
	return Control.CURSOR_CROSS

func press(_cell: Vector2i, image_point: Vector2) -> void:
	if not contains_image_point(image_point): return
	started.emit()
	_start = image_point
	_end = image_point
	active = true
	view.scene.queue_redraw()

func drag(_cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	_end = image_point.clamp(Vector2.ZERO, Vector2(view.document.node("image").props.size))
	view.scene.queue_redraw()

func release(cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	drag(cell, image_point)
	active = false
	finished.emit(_start, _end)
	view.scene.queue_redraw()

func cancel() -> void:
	if not active: return
	active = false
	canceled.emit()
	view.scene.queue_redraw()

func draw(scene: MapScene) -> void:
	if active: scene.draw_measurement(_start, _end)
