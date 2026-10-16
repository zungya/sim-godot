## One append or point drag becomes one transaction on release.
class_name RouteTool extends CanvasTool

var _index := -1
var _cell := Vector2i.ZERO

func hint() -> String:
	return "当前对象已隐藏" if not view.document.is_visible(context.selected_id()) else "路线 · 点击添加，拖动路线点移动 · Esc 取消"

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
		context.edit("添加路线点" if _index < 0 else "移动路线点", func(tx: SceneTransaction) -> void: tx.set_value(node_id, "route", candidate))
	cancel()

func preview_route() -> Array:
	var candidate: Array = context.selected_node().props.route.duplicate(true)
	if _index < 0: candidate.append({"cell": _cell, "wait": 0})
	else: candidate[_index].cell = _cell
	return candidate

func cancel() -> void:
	active = false
	_index = -1
