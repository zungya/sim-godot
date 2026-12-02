## One append or point drag becomes one transaction on release.
class_name RouteTool extends CanvasTool

var _index := -1
var _cell := Vector2i.ZERO

func hint() -> String:
	return UiText.t("This object is hidden") if not view.document.is_visible(context.selected_id()) else UiText.t("Route - Click to add points, drag route points to move - Esc cancels")

func cursor() -> Control.CursorShape:
	return Control.CURSOR_CROSS

func press(cell: Vector2i, image_point: Vector2) -> void:
	if not context.can_edit() or not view.document.is_visible(context.selected_id()): return
	_index = view.scene.route_point_at(view.image_to_canvas(image_point))
	_cell = cell
	active = true

func drag(cell: Vector2i, _image_point: Vector2) -> void:
	if active: _cell = cell

func release(cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	if view.canvas_rect().has_point(view.image_to_canvas(image_point) + MapView.ORIGIN):
		_cell = cell
		var candidate := preview_route()
		var node_id := context.selected_id()
		context.edit(UiText.t("Add route point") if _index < 0 else UiText.t("Move route point"), func(tx: SceneTransaction) -> void: tx.set_value(node_id, "route", candidate))
	cancel()

func preview_route() -> Array:
	var candidate: Array = context.selected_node().props.route.duplicate(true)
	if _index < 0: candidate.append({"cell": _cell, "wait": 0})
	else: candidate[_index].cell = _cell
	return candidate

func cancel() -> void:
	active = false
	_index = -1
