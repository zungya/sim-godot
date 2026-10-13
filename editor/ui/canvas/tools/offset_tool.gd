## Return alignment results without holding or editing the calibration document.
class_name OffsetTool extends CanvasTool

signal changed(offset: Vector2)
var _grab := Vector2.ZERO

func cursor() -> Control.CursorShape:
	return Control.CURSOR_MOVE

func press(_cell: Vector2i, image_point: Vector2) -> void:
	if not view.has_grid() or not contains_image_point(image_point): return
	_grab = image_point
	active = true

func drag(_cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	view.preserve_camera()
	changed.emit(view.document.node("image").props.offset + image_point - _grab)

func release(_cell: Vector2i, _image_point: Vector2) -> void:
	active = false
