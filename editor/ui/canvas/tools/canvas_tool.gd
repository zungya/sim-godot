## One canvas gesture; only tools decide what a left-button edit means.
class_name CanvasTool extends RefCounted

var id: StringName
var view: MapView
var context: EditorContext
var active := false
# Empty is a valid preview when an eraser removes the entire selection.
var preview_active := false

func hint() -> String:
	var item := null if context == null else context.selected_node()
	if item == null or item.type != &"terrain": return ""
	return "选择上方工具编辑地形群" if view.document.is_visible(item.id) else "当前地形群已隐藏"

func cursor() -> Control.CursorShape:
	return Control.CURSOR_ARROW

func press(_cell: Vector2i, _image_point: Vector2) -> void: pass
func drag(_cell: Vector2i, _image_point: Vector2) -> void: pass
func release(_cell: Vector2i, _image_point: Vector2) -> void: pass
func draw(_scene: MapScene) -> void: pass
func leave_canvas() -> void: pass

func cancel() -> void:
	active = false

func preview_cells() -> Dictionary:
	return {}

func selection_count() -> int:
	var item := null if context == null else context.selected_node()
	return item.props.cells.size() if item != null and item.type == &"terrain" else -1

func contains_image_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, Vector2(view.document.node("image").props.size)).has_point(point) and (
		not view.has_grid() or view.grid_canvas_rect().has_point(view.image_to_canvas(point)))
