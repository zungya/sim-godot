## Shared renderer for the main canvas and the standalone calibration preview.
class_name MapScene
extends Control

signal hover_changed(cell: Vector2i, terrain_name: String, entity_text: String)
signal selection_changed(id: String)

var view: MapView
var map: Dictionary = {}
var show_grid := true
var show_coords := false
var selected := ""
var hover := Vector2i(-1, -1)
const TERRAIN_FILL := Color(1.0, 0.9, 0.95, 0.22)
const TERRAIN_EDGE := Color(1.0, 0.48, 0.73, 0.95)
var _terrain_geometry := {}
var _preview_active := false
var _preview_geometry := {}

func setup(m: Dictionary) -> void:
	map = m
	selected = ""
	hover = Vector2i(-1, -1)
	_terrain_geometry.clear()
	clear_terrain_preview()
	show_grid = MapLayers.is_local_visible(m, "grid")
	show_coords = false
	queue_redraw()

func canvas_pos_to_cell(p: Vector2) -> Vector2i:
	if not view.has_grid():
		return Vector2i(-1, -1)
	var point := view.canvas_to_world(p) / float(map.cell)
	return Vector2i(floori(point.x), floori(point.y))

func update_hover_at(p: Vector2) -> void:
	hover = canvas_pos_to_cell(p)
	if hover.x < 0 or hover.y < 0 or hover.x >= int(map.get("w", 0)) or hover.y >= int(map.get("h", 0)):
		hover = Vector2i(-1, -1)
	hover_changed.emit(hover, "", "")
	queue_redraw()

func set_selection(id: String) -> void:
	if selected != id:
		clear_terrain_preview()
	selected = id if not map.is_empty() else ""
	queue_redraw()

func terrain_geometry(item: Dictionary) -> Dictionary:
	var id := str(item.id)
	var revision := int(item.get("terrain_revision", 0))
	var dimensions := Vector2i(map.w, map.h)
	var cached: Dictionary = _terrain_geometry.get(id, {})
	if cached.get("revision", -1) != revision or cached.get("dimensions") != dimensions:
		cached = {"revision": revision, "dimensions": dimensions,
			"geometry": TerrainGeometry.build(TerrainRegion.visible_cells(item, map))}
		_terrain_geometry[id] = cached
	return cached.geometry

func terrain_selection_cell_count() -> int:
	var item := MapLayers.find_item(map, selected)
	if not TerrainRegion.is_terrain(item) or view == null or not view.has_grid():
		return 0
	var geometry := _preview_geometry if _preview_active else terrain_geometry(item)
	var count := 0
	for run: Rect2i in geometry.runs:
		count += run.get_area()
	return count

func set_terrain_preview(cells: Array[Vector2i], erase: bool) -> void:
	var item := MapLayers.find_item(map, selected)
	var preview := TerrainRegion.visible_cells(item, map)
	for cell in cells:
		if erase: preview.erase(cell)
		else: preview[cell] = true
	_preview_active = true
	_preview_geometry = TerrainGeometry.build(preview)
	queue_redraw()

func clear_terrain_preview() -> void:
	_preview_active = false
	_preview_geometry = {}
	queue_redraw()

func set_show_grid(value: bool) -> void:
	show_grid = value
	MapLayers.set_visible(map, "grid", value)
	queue_redraw()

func set_layer_visibility(id: String, value: bool) -> bool:
	if not MapLayers.set_visible(map, id, value):
		return false
	if id == "grid":
		show_grid = value
	queue_redraw()
	return true

func set_show_coords(value: bool) -> void:
	show_coords = value
	queue_redraw()

func _draw() -> void:
	if view == null or map.is_empty():
		return
	var texture: Texture2D = map.get("image_texture")
	var image_size: Vector2 = map.get("image_size", Vector2.ZERO)
	var image_offset: Vector2 = map.get("image_offset", Vector2.ZERO)
	var grid_rect := view.grid_canvas_rect()
	var image_visible := MapLayers.is_visible(map, "image")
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
	if view.has_grid() and show_grid and MapLayers.is_visible(map, "grid"):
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
	var active := MapLayers.find_item(map, selected)
	for item in MapLayers.items(map, "staticEntity"):
		if TerrainRegion.is_terrain(item) and item != active and MapLayers.is_visible(map, MapLayers.item_key(item)):
			_draw_terrain_kind(item, terrain_geometry(item))
	if TerrainRegion.is_terrain(active) and MapLayers.is_visible(map, selected):
		_draw_terrain_kind(active, _preview_geometry if _preview_active else terrain_geometry(active))

func _draw_terrain_kind(item: Dictionary, geometry: Dictionary) -> void:
	var color := TerrainRegion.render_color(item)
	if color.a > 0:
		_draw_terrain_fill(geometry, color)

func _draw_terrain_selection() -> void:
	var active := MapLayers.find_item(map, selected)
	if TerrainRegion.is_terrain(active) and MapLayers.is_visible(map, selected):
		var geometry := _preview_geometry if _preview_active else terrain_geometry(active)
		_draw_terrain_fill(geometry, TERRAIN_FILL)
		var step := float(map.cell) * view.zoom
		for contour: PackedVector2Array in geometry.contours:
			var points := PackedVector2Array()
			for point in contour:
				points.append(view.cam + point * step)
			draw_polyline(points, TERRAIN_EDGE, clampf(step * 0.08, 0.55, 1.25), true)

func _draw_terrain_fill(geometry: Dictionary, color: Color) -> void:
	var step := float(map.cell) * view.zoom
	for run: Rect2i in geometry.runs:
		draw_rect(Rect2(view.cam + Vector2(run.position) * step, Vector2(run.size) * step), color)

func _draw_grid() -> void:
	var step := float(map.cell) * view.zoom
	var grid_rect := view.grid_canvas_rect()
	var extent := grid_rect.size
	var start := grid_rect.position
	var line_color := Color(0.76, 0.83, 0.93, 0.23)
	# The 10,000-cell limit bounds both loops; offscreen lines are clipped by Canvas.
	for x in range(int(map.w) + 1):
		var px := view.grid_axis_position(x, true) - MapView.ORIGIN.x
		draw_line(Vector2(px, start.y), Vector2(px, start.y + extent.y), line_color)
	for y in range(int(map.h) + 1):
		var py := view.grid_axis_position(y, false) - MapView.ORIGIN.y
		draw_line(Vector2(start.x, py), Vector2(start.x + extent.x, py), line_color)
	if hover.x >= 0:
		draw_rect(Rect2(start + Vector2(hover) * step, Vector2.ONE * step), Color(0.7, 0.82, 1, 0.08))
	if show_coords and step >= 42:
		var first := (Vector2.ZERO - start) / step
		var last := (size - start) / step
		for y in range(maxi(0, floori(first.y)), mini(map.h, ceili(last.y))):
			for x in range(maxi(0, floori(first.x)), mini(map.w, ceili(last.x))):
				draw_string(get_theme_default_font(), start + Vector2(x, y) * step + Vector2(4, 14),
					"%d,%d" % [x, y], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.82, 0.92, 0.6))
