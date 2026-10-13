## Shared renderer for the main canvas and the standalone calibration preview.
class_name MapScene
extends Control

signal hover_changed(cell: Vector2i)
var view: MapView
var hover := Vector2i(-1, -1)
var document: SceneDocument:
	get: return view.document
var selected: String:
	get: return "" if view.context == null else view.context.selected_id()

const TERRAIN_FILL := Color(1.0, 0.9, 0.95, 0.22)
const TERRAIN_EDGE := Color(1.0, 0.48, 0.73, 0.95)
var _terrain_geometry := {}
var _preview_active := false
var _preview_geometry := {}

func clear_geometry() -> void:
	hover = Vector2i(-1, -1)
	_terrain_geometry.clear()
	clear_terrain_preview()
	queue_redraw()

func canvas_pos_to_cell(p: Vector2) -> Vector2i:
	if not view.has_grid(): return Vector2i(-1, -1)
	var point := view.canvas_to_world(p) / document.cell_px()
	return Vector2i(floori(point.x), floori(point.y))

func update_hover_at(p: Vector2) -> void:
	hover = canvas_pos_to_cell(p)
	if not TerrainRules.contains(document.grid_size(), hover): hover = Vector2i(-1, -1)
	hover_changed.emit(hover)
	queue_redraw()

func terrain_geometry(item: SceneNode) -> Dictionary:
	if not _terrain_geometry.has(item.id) or _terrain_geometry[item.id].cells != item.props.cells:
		_terrain_geometry[item.id] = {"cells": item.props.cells, "geometry": TerrainGeometry.build(item.props.cells)}
	return _terrain_geometry[item.id].geometry

func terrain_selection_cell_count() -> int:
	var item := null if view.context == null else view.context.selected_node()
	if item == null or item.type != &"terrain": return 0
	return _preview_cells.size() if _preview_active else item.props.cells.size()

var _preview_cells: Dictionary = {}

func set_terrain_preview(cells: Array[Vector2i], erase: bool) -> void:
	var item := view.context.selected_node()
	_preview_cells = item.props.cells.duplicate()
	for cell in cells:
		if erase: _preview_cells.erase(cell)
		else: _preview_cells[cell] = true
	_preview_active = true
	_preview_geometry = TerrainGeometry.build(_preview_cells)
	queue_redraw()

func clear_terrain_preview() -> void:
	_preview_active = false
	_preview_cells.clear()
	_preview_geometry.clear()
	queue_redraw()

func _draw() -> void:
	if view == null or document == null:
		return
	var texture: Texture2D = view.texture
	var image_size: Vector2 = document.node("image").props.size
	var image_offset: Vector2 = document.node("image").props.offset
	var grid_rect := view.grid_canvas_rect()
	var image_visible := document.is_visible("image")
	if view.has_grid():
		draw_rect(grid_rect, EditorStyle.GRID_BG)
	if texture != null and image_visible:
		var image_rect := Rect2(view.cam + image_offset * view.zoom, image_size * view.zoom)
		if view.has_grid():
			var visible_rect := image_rect.intersection(grid_rect)
			if visible_rect.has_area():
				var source_rect := Rect2((visible_rect.position - image_rect.position) / view.zoom, visible_rect.size / view.zoom)
				draw_texture_rect_region(texture, visible_rect, source_rect)
		else:
			draw_texture_rect(texture, image_rect, false)
	if view.has_grid():
		_draw_terrain()
	if view.has_grid() and document.is_visible("grid"):
		_draw_grid()
	if view.has_grid():
		_draw_terrain_selection()
	if view.has_grid():
		var zero := Vector2(view.grid_axis_position(0, true), view.grid_axis_position(0, false)) - MapView.ORIGIN
		draw_line(Vector2(0, zero.y), Vector2(size.x, zero.y), Color(0.65, 0.40, 0.44, 0.55))
		draw_line(Vector2(zero.x, 0), Vector2(zero.x, size.y), Color(0.40, 0.63, 0.48, 0.55))
	if view.has_measurement() and image_visible:
		var a := view.cam + (view.measure_start + image_offset) * view.zoom
		var b := view.cam + (view.measure_end + image_offset) * view.zoom
		draw_line(a, b, Color("91c7ff"), 2.0, true)
		draw_circle(a, 4.0, Color("91c7ff"))
		draw_circle(b, 4.0, Color("91c7ff"))
		var label := "%.1f px" % view.measure_start.distance_to(view.measure_end)
		draw_string(get_theme_default_font(), (a + b) * 0.5 + Vector2(8, -8), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("b8d9ff"))

func _draw_terrain() -> void:
	for id in document.children("staticEntity"):
		var item := document.node(id)
		if item.type == &"terrain" and document.is_visible(id) and not item.props.kind.is_empty():
			var geometry := _preview_geometry if id == selected and _preview_active else terrain_geometry(item)
			_draw_terrain_fill(geometry, Color(item.props.color, item.props.opacity))

func _draw_terrain_selection() -> void:
	var active := null if selected.is_empty() else document.node(selected)
	if active != null and active.type == &"terrain" and document.is_visible(selected):
		var geometry := _preview_geometry if _preview_active else terrain_geometry(active)
		_draw_terrain_fill(geometry, TERRAIN_FILL)
		var step := document.cell_px() * view.zoom
		for contour: PackedVector2Array in geometry.contours:
			var points := PackedVector2Array()
			for point in contour:
				points.append(view.cam + point * step)
			draw_polyline(points, TERRAIN_EDGE, clampf(step * 0.08, 0.55, 1.25), true)

func _draw_terrain_fill(geometry: Dictionary, color: Color) -> void:
	var step := document.cell_px() * view.zoom
	for run: Rect2i in geometry.runs:
		draw_rect(Rect2(view.cam + Vector2(run.position) * step, Vector2(run.size) * step), color)

func _draw_grid() -> void:
	var step := document.cell_px() * view.zoom
	var grid_rect := view.grid_canvas_rect()
	var extent := grid_rect.size
	var start := grid_rect.position
	var line_color := Color(0.76, 0.83, 0.93, 0.23)
	# The 10,000-cell limit bounds both loops; offscreen lines are clipped by Canvas.
	for x in range(document.grid_size().x + 1):
		var px := view.grid_axis_position(x, true) - MapView.ORIGIN.x
		draw_line(Vector2(px, start.y), Vector2(px, start.y + extent.y), line_color)
	for y in range(document.grid_size().y + 1):
		var py := view.grid_axis_position(y, false) - MapView.ORIGIN.y
		draw_line(Vector2(start.x, py), Vector2(start.x + extent.x, py), line_color)
	if hover.x >= 0:
		draw_rect(Rect2(start + Vector2(hover) * step, Vector2.ONE * step), Color(0.7, 0.82, 1, 0.08))
	if view.show_coords and step >= 42:
		var first := (Vector2.ZERO - start) / step
		var last := (size - start) / step
		for y in range(maxi(0, floori(first.y)), mini(document.grid_size().y, ceili(last.y))):
			for x in range(maxi(0, floori(first.x)), mini(document.grid_size().x, ceili(last.x))):
				draw_string(get_theme_default_font(), start + Vector2(x, y) * step + Vector2(4, 14),
					"%d,%d" % [x, y], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.82, 0.92, 0.6))

func prune_geometry() -> void:
	for id in _terrain_geometry.keys():
		if not document.has(id): _terrain_geometry.erase(id)
