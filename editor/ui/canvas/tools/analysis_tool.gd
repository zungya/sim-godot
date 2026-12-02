## Canvas intent only: temporary coordinates are committed on release, never to SceneTransaction.
class_name AnalysisTool extends CanvasTool
var _cell := Vector2i.ZERO
var _index := -1

func hint() -> String:
	return UiText.t("Analyse - Click to set points, drag route points, right-click to remove them - Esc cancels")

func cursor() -> Control.CursorShape:
	return Control.CURSOR_CROSS

func press(cell: Vector2i, image_point: Vector2) -> void:
	if not context.analysis_active or context.active.analysis.running: return
	if id == &"analysis_route" and not context.active.drafts.is_empty():
		# Let the controller report its authoritative refusal without starting a preview.
		context.analysis_point_requested.emit("route", cell, -1)
		return
	_index = view.scene.analysis_point_at(view.image_to_canvas(image_point)) if id == &"analysis_route" else -1
	_cell = cell
	active = true

func drag(cell: Vector2i, _image_point: Vector2) -> void:
	if active: _cell = cell

func release(cell: Vector2i, image_point: Vector2) -> void:
	if not active: return
	if view.canvas_rect().has_point(view.image_to_canvas(image_point) + MapView.ORIGIN):
		_cell = cell
		context.analysis_point_requested.emit(String(id).trim_prefix("analysis_"), cell, _index)
	cancel()

func secondary(_cell: Vector2i, image_point: Vector2) -> void:
	if active or id != &"analysis_route" or not context.analysis_active or context.active.analysis.running: return
	var index := view.scene.analysis_point_at(view.image_to_canvas(image_point))
	if index >= 0: context.analysis_remove_requested.emit(index)

func preview_route() -> Array:
	var points: Array = context.active.analysis.options.waypoints.duplicate()
	if active:
		if _index < 0: points.append(_cell)
		else: points[_index] = _cell
	return points

func preview_endpoint() -> Dictionary:
	return {String(id).trim_prefix("analysis_"): _cell} if active and id != &"analysis_route" else {}

func cancel() -> void:
	active = false
	_index = -1
