## Terrain gestures: stage additions, reject conflicts atomically, commit or cancel.
## MapView routes input; this tool never handles camera or calibration input.
class_name TerrainCanvasTool
extends RefCounted

var active := false
var _view: MapView
var _start := Vector2i.ZERO
var _last := Vector2i(-1, -1)
var _pending := {}

func _init(view: MapView) -> void:
	_view = view

func selected_item() -> Dictionary:
	var item := MapLayers.find_item(_view.map, _view.scene.selected)
	return item if not _view.calibration_mode and _view.has_grid() and TerrainRegion.is_terrain(item) else {}

func can_edit() -> bool:
	return not selected_item().is_empty() and MapLayers.is_visible(_view.map, _view.scene.selected) and _view.interaction in ["terrain_brush", "terrain_line", "terrain_rect", "terrain_rect_outline", "terrain_erase", "terrain_erase_rect"]

func begin(point: Vector2) -> void:
	var cell := _cell_at(point)
	if not can_edit() or not TerrainRegion.contains(_view.map, cell): return
	_view.clear_terrain_notice()
	_pending.clear()
	active = true
	_start = cell
	_last = cell
	update(point)

func update(point: Vector2) -> void:
	if not active or not can_edit():
		cancel()
		return
	var map := _view.map
	var cell := _cell_at(point).clamp(Vector2i.ZERO, Vector2i(map.w - 1, map.h - 1))
	var item := selected_item()
	var erase := _view.interaction in ["terrain_erase", "terrain_erase_rect"]
	var anchored := _view.interaction in ["terrain_line", "terrain_rect", "terrain_rect_outline", "terrain_erase_rect"]
	var cells: Array[Vector2i]
	match _view.interaction:
		"terrain_line": cells = TerrainRegion.line_cells(_start, cell)
		"terrain_rect", "terrain_erase_rect": cells = TerrainRegion.rectangle_cells(_start, cell, map)
		"terrain_rect_outline": cells = TerrainRegion.rectangle_outline_cells(_start, cell, map)
		_: cells = TerrainRegion.line_cells(_last if _last.x >= 0 else cell, cell)
	if _view.interaction == "terrain_erase":
		if TerrainRegion.apply_cells(item, map, cells, true):
			_view.map_changed.emit()
			_view.scene.queue_redraw()
	else:
		if anchored: _pending.clear()
		for candidate in cells: _pending[candidate] = true
		if not erase and _reject_conflict(): return
		# Preview is shared with the renderer; the model stays unchanged until release.
		_view.scene.set_terrain_preview(_pending_cells(), erase)
	_last = cell
	_view.refresh_terrain_count()

func finish(point: Vector2) -> void:
	if not active: return
	if _view.canvas_rect().has_point(point): update(point)
	if active and can_edit() and _view.interaction != "terrain_erase":
		var erase := _view.interaction == "terrain_erase_rect"
		if not erase and _reject_conflict(): return
		if TerrainRegion.apply_cells(selected_item(), _view.map, _pending_cells(), erase):
			_view.map_changed.emit()
	cancel()

func cancel() -> void:
	active = false
	_last = Vector2i(-1, -1)
	_pending.clear()
	if is_instance_valid(_view.scene):
		_view.scene.clear_terrain_preview()
		_view.refresh_terrain_count()

func leave_canvas() -> void:
	# Re-entering the canvas starts a new brush segment instead of bridging the gap.
	_last = Vector2i(-1, -1)

func _cell_at(point: Vector2) -> Vector2i:
	return _view.scene.canvas_pos_to_cell(_view.screen_to_canvas(point))

func _pending_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(_pending.keys())
	return cells

func _reject_conflict() -> bool:
	var item := selected_item()
	var conflict := TerrainRegion.occupancy_conflict(item, _view.map, _pending, str(item.terrain_preset))
	if conflict.is_empty(): return false
	cancel()
	_view.show_terrain_conflict(conflict)
	return true
