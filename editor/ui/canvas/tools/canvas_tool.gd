## One canvas gesture; only tools decide what a left-button edit means.
class_name CanvasTool extends RefCounted

var id: StringName
var view: MapView
var context: EditorContext
var active := false
# Empty is a valid preview when an eraser removes the entire selection.
var preview_active := false

func hint() -> String:
	return ""

func cursor() -> Control.CursorShape:
	return Control.CURSOR_ARROW

func press(_cell: Vector2i, _image_point: Vector2) -> void: pass
func drag(_cell: Vector2i, _image_point: Vector2) -> void: pass
func release(_cell: Vector2i, _image_point: Vector2) -> void: pass
func secondary(_cell: Vector2i, _image_point: Vector2) -> void: pass
func draw(_scene: MapScene) -> void: pass
func leave_canvas() -> void: pass

func cancel() -> void:
	active = false

func preview_cells() -> Dictionary:
	return {}

func preview_markers() -> Array[Dictionary]:
	return []

func preview_route() -> Array:
	return []

func selection_count() -> int:
	var target := null if context == null else context.cell_target()
	return target.cells(view.document).size() if target != null and target.kind == &"cells" else -1

func contains_image_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, Vector2(view.document.node("image").props.size)).has_point(point) and (
		not view.has_grid() or view.grid_canvas_rect().has_point(view.image_to_canvas(point)))
