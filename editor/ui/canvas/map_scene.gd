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

const VISION_FILL_ALPHA := 0.16
const VISION_EDGE_ALPHA := 0.65
const OPEN_DOOR_ALPHA := 0.2
const OPEN_DOOR_EDGE := Color(0.3, 0.9, 0.65)
const CELL_FILL := Color(1.0, 0.9, 0.95, 0.22)
const CELL_EDGE := Color(1.0, 0.48, 0.73, 0.95)
const ROUTE_COLOR := Color("ffd166")
var _vision_inputs: Array = []
var _vision_cells: Dictionary[Vector2i, bool] = {}
var _vision_geometry := {}
var _cell_geometry := {}
var _runtime_geometry := {}
var _preview_cells := {}
var _preview_geometry := {}
var _analysis_frame := {}
var _analysis_path := {}
var _analysis_time := -1

func clear_geometry() -> void:
	hover = Vector2i(-1, -1)
	_analysis_frame = {}
	_analysis_path = {}
	_analysis_time = -1
	_vision_inputs.clear()
	_vision_cells = {}
	_vision_geometry.clear()
	_cell_geometry.clear()
	_runtime_geometry.clear()
	_preview_cells.clear()
	_preview_geometry.clear()
	queue_redraw()

func canvas_pos_to_cell(p: Vector2) -> Vector2i:
	if not view.has_grid(): return Vector2i(-1, -1)
	var point := view.canvas_to_world(p) / document.cell_px()
	return Vector2i(floori(point.x), floori(point.y))

func update_hover_at(p: Vector2) -> void:
	hover = canvas_pos_to_cell(p)
	if not CellShapes.contains(document.grid_size(), hover): hover = Vector2i(-1, -1)
	hover_changed.emit(hover)
	queue_redraw()

func cell_geometry(target: CellTarget) -> Dictionary:
	var key := [target.node_id, target.property, target.frame_index]
	var cells := target.cells(document)
	if not _cell_geometry.has(key) or _cell_geometry[key].cells != cells:
		_cell_geometry[key] = {"cells": cells, "geometry": CellGeometry.build(cells)}
	return _cell_geometry[key].geometry

## Runtime cells are mutable, so cache a snapshot rather than aliasing the live set.
func runtime_cell_geometry(id: String) -> Dictionary:
	var cells := view.context.simulation.kernel.display_cells(id)
	if not _runtime_geometry.has(id) or _runtime_geometry[id].cells != cells:
		_runtime_geometry[id] = {"cells": cells.duplicate(), "geometry": CellGeometry.build(cells)}
	return _runtime_geometry[id].geometry

func _selection_geometry(target: CellTarget) -> Dictionary:
	if not view.tool.preview_active: return cell_geometry(target)
	var cells := view.tool.preview_cells()
	if _preview_geometry.is_empty() or cells != _preview_cells:
		_preview_cells = cells.duplicate()
		_preview_geometry = CellGeometry.build(cells)
	return _preview_geometry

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
		_draw_cell_sets()
	if view.has_grid() and view.show_grid:
		_draw_grid()
	if view.has_grid():
		_draw_vision()
		_draw_cell_selection()
		_draw_markers()
		_draw_route()
		_draw_analysis()
	if view.has_grid():
		var zero := Vector2(view.grid_axis_position(0, true), view.grid_axis_position(0, false)) - MapView.ORIGIN
		draw_line(Vector2(0, zero.y), Vector2(size.x, zero.y), Color(0.65, 0.40, 0.44, 0.55))
		draw_line(Vector2(zero.x, 0), Vector2(zero.x, size.y), Color(0.40, 0.63, 0.48, 0.55))
	if view.has_measurement() and image_visible:
		var image := document.node("image")
		draw_measurement(image.props.measure_start, image.props.measure_end)
	view.tool.draw(self)

func draw_measurement(start: Vector2, end: Vector2) -> void:
	var a := view.image_to_canvas(start)
	var b := view.image_to_canvas(end)
	draw_line(a, b, Color("91c7ff"), 2.0, true)
	draw_circle(a, 4.0, Color("91c7ff"))
	draw_circle(b, 4.0, Color("91c7ff"))
	draw_string(get_theme_default_font(), (a + b) * 0.5 + Vector2(8, -8), "%.1f px" % start.distance_to(end),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("b8d9ff"))

## Cached derived cells are read-only; none of these values enter model or view snapshots.
func vision_cells() -> Dictionary:
	if not analysis_snapshot().is_empty(): return {}
	if document == null or view.context == null or selected.is_empty(): return {}
	var character := document.node(selected)
	if character == null or character.type != &"character" or not document.is_visible(selected): return {}
	if view.context.simulation != null:
		var cells := view.context.simulation.kernel.vision_cells(selected)
		if cells != _vision_cells:
			_vision_inputs.clear()
			_vision_cells = cells
			_vision_geometry = CellGeometry.build(cells)
		return _vision_cells
	var blocked := CharacterVision.blocking_cells(document, character.props.collision_layer)
	var inputs: Array = [document.grid_size(), character.props.position, character.props.facing,
		character.props.vision_range, character.props.vision_angle, character.props.awareness_range,
		character.props.collision_layer, blocked]
	if inputs != _vision_inputs:
		_vision_inputs = inputs
		_vision_cells = CharacterVision.compute(document.grid_size(), character.props.position, character.props.facing, character.props.vision_range, character.props.vision_angle, character.props.awareness_range, blocked)
		_vision_geometry = CellGeometry.build(_vision_cells)
	return _vision_cells

func _draw_vision() -> void:
	var frame := analysis_snapshot()
	if not frame.is_empty():
		for id: String in frame.characters:
			if not document.is_visible(id): continue
			var geometry := CellGeometry.build(frame.characters[id].vision)
			var color: Color = document.node(id).props.color
			_draw_cell_fill(geometry, Color(color, VISION_FILL_ALPHA))
			_draw_cell_contours(geometry, Color(color, VISION_EDGE_ALPHA))
		return
	if vision_cells().is_empty(): return
	var color: Color = document.node(selected).props.color
	_draw_cell_fill(_vision_geometry, Color(color, VISION_FILL_ALPHA))
	_draw_cell_contours(_vision_geometry, Color(color, VISION_EDGE_ALPHA))

func _draw_cell_sets() -> void:
	var frame := analysis_snapshot()
	for id in document.ids():
		var item := document.node(id)
		var renderer := CellRenderers.for_node(item)
		if renderer.is_empty() or not document.is_visible(id) or not CellRenderers.fill_enabled(item, renderer): continue
		if not frame.is_empty():
			if not frame.present.has(id): continue
			if item.type == &"camera" and not frame.dynamic: continue
			var cells: Dictionary = frame.cells[id] if frame.cells.has(id) else item.props.cells
			if not _runtime_geometry.has(id) or _runtime_geometry[id].cells != cells:
				_runtime_geometry[id] = {"cells": cells, "geometry": CellGeometry.build(cells)}
			var geometry: Dictionary = _runtime_geometry[id].geometry
			if frame.open.get(id, false):
				_draw_cell_fill(geometry, Color(item.props.color, item.props.opacity * OPEN_DOOR_ALPHA))
				_draw_cell_contours(geometry, Color(OPEN_DOOR_EDGE, item.props.opacity))
			else: _draw_cell_fill(geometry, Color(item.props.color, item.props.opacity))
			continue
		if view.context != null and view.context.simulation != null:
			var kernel := view.context.simulation.kernel
			if not kernel.exists(id): continue
			var runtime_geometry := runtime_cell_geometry(id)
			if item.type == &"terrain" and kernel.is_open_terrain(id):
				_draw_cell_fill(runtime_geometry, Color(item.props.color, item.props.opacity * OPEN_DOOR_ALPHA))
				_draw_cell_contours(runtime_geometry, Color(OPEN_DOOR_EDGE, item.props.opacity))
			else: _draw_cell_fill(runtime_geometry, Color(item.props.color, item.props.opacity))
			continue
		var target := CellTarget.new(id, renderer.property)
		if NodeTypes.spec(item.type, renderer.property).kind == &"cell_frames":
			if id != selected: continue
			target = view.context.cell_target()
			if target.frame_index < 0: continue
		var geometry := _selection_geometry(target) if id == selected else cell_geometry(target)
		_draw_cell_fill(geometry, Color(item.props.color, item.props.opacity))

func _draw_cell_selection() -> void:
	if view.context != null and view.context.analysis_active: return
	var target := null if view.context == null else view.context.cell_target()
	if target == null or target.kind != &"cells" or not document.is_visible(target.node_id): return
	if CellRenderers.for_node(document.node(target.node_id)).is_empty(): return
	var geometry := _selection_geometry(target) if view.context.simulation == null else runtime_cell_geometry(target.node_id)
	_draw_cell_fill(geometry, CELL_FILL)
	_draw_cell_contours(geometry, CELL_EDGE)

func _draw_cell_contours(geometry: Dictionary, color: Color) -> void:
	var step := document.cell_px() * view.zoom
	for contour: PackedVector2Array in geometry.contours:
		var points := PackedVector2Array()
		for point in contour:
			points.append(view.cam + point * step)
		draw_polyline(points, color, clampf(step * 0.08, 0.55, 1.25), true)

func _draw_cell_fill(geometry: Dictionary, color: Color) -> void:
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
	for key in _cell_geometry.keys():
		if not document.has(key[0]): _cell_geometry.erase(key)

func route_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if document == null or selected.is_empty() or not document.is_visible(selected) or (view.context != null and view.context.analysis_active): return entries
	var node := document.node(selected)
	if node.type != &"character": return entries
	if view.context.simulation != null and not view.context.simulation.kernel.exists(selected): return entries
	var route: Array = view.tool.preview_route() if view.tool.id == &"route" and view.tool.active else node.props.route
	var step := document.cell_px() * view.zoom
	for index in route.size():
		entries.append({"cell": route[index].cell, "number": index + 1, "center": view.cam + (Vector2(route[index].cell) + Vector2(0.5, 0.5)) * step})
	return entries

func route_point_at(point: Vector2) -> int:
	var entries := route_entries()
	for index in range(entries.size() - 1, -1, -1):
		if point.distance_to(entries[index].center) <= 11: return index
	return -1

func _draw_route() -> void:
	var entries := route_entries()
	if entries.is_empty(): return
	for index in range(1, entries.size()): draw_line(entries[index - 1].center, entries[index].center, ROUTE_COLOR, 2, true)
	if entries.size() > 1 and document.node(selected).props.route_mode == "loop": draw_line(entries.back().center, entries[0].center, ROUTE_COLOR, 2, true)
	var font := get_theme_default_font()
	for entry in entries:
		draw_circle(entry.center, 10, Color("192638"))
		draw_arc(entry.center, 10, 0, TAU, 32, ROUTE_COLOR, 2, true)
		var text := str(entry.number)
		var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		draw_string(font, entry.center + Vector2(-extent.x * 0.5, 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

func visible_markers() -> Array[Dictionary]:
	var frame := analysis_snapshot()
	var result: Array[Dictionary] = []
	for id in document.ids():
		if not document.is_visible(id): continue
		if view.context != null and view.context.simulation != null and not view.context.simulation.kernel.exists(id): continue
		var markers := CellMarkers.for_node(document.node(id))
		if not frame.is_empty():
			if not frame.present.has(id): continue
			var node := document.node(id)
			if node.type == &"character":
				if id != frame.intruder and not frame.characters.has(id): continue
				var props: Dictionary = frame.characters[id] if id != frame.intruder else {"position": frame.position, "facing": frame.facing}
				for marker in markers: marker.cell = props.position; marker.facing = props.facing
			elif node.type == &"camera" and not frame.dynamic: continue
		if view.context != null and view.context.simulation != null and document.node(id).type == &"character":
			var props := view.context.simulation.kernel.properties(id)
			for marker in markers:
				marker.cell = props.position
				marker.facing = props.facing
		result.append_array(markers)
	return result

func marker_at(cell: Vector2i, node_id := "") -> Dictionary:
	var markers := visible_markers()
	markers.reverse()
	for marker in markers:
		if marker.cell == cell and (node_id.is_empty() or marker.node_id == node_id): return marker
	return {}

func marker_entries() -> Array[Dictionary]:
	var markers := visible_markers()
	for preview in view.tool.preview_markers():
		var replaced := false
		for index in markers.size():
			if markers[index].node_id == preview.node_id and markers[index].property == preview.property:
				markers[index] = preview
				replaced = true
				break
		if not replaced: markers.append(preview)
	return CellMarkerLayout.arrange(markers, view.cam, document.cell_px() * view.zoom, selected)

func marker_at_point(point: Vector2, node_id := "") -> Dictionary:
	for entry in marker_entries():
		if entry.shape != &"count" and entry.hit_rect.has_point(point) and (node_id.is_empty() or entry.node_id == node_id): return entry
	return {}

func _draw_markers() -> void:
	var entries := marker_entries()
	entries.reverse() # Higher priority types and earlier document entries draw on top.
	for entry in entries:
		var center: Vector2 = entry.center
		var radius: float = entry.radius
		if entry.shape == &"camera":
			var color: Color = entry.color
			var body := Rect2(center - Vector2(radius * 0.8, radius * 0.5), Vector2(radius * 1.1, radius))
			draw_rect(body, color)
			draw_colored_polygon(PackedVector2Array([center + Vector2(radius * 0.2, 0), center + Vector2(radius * 0.85, -radius * 0.6), center + Vector2(radius * 0.85, radius * 0.6)]), color)
			if entry.selected: draw_arc(center, radius, 0, TAU, 32, CELL_EDGE, 2, true)
			continue
		if entry.shape == &"person":
			var color: Color = entry.color
			draw_circle(center + Vector2(0, -radius * 0.55), radius * 0.22, color)
			var silhouette := PackedVector2Array([Vector2(-0.2, -0.2), Vector2(-0.6, 0.13), Vector2(-0.5, 0.3), Vector2(-0.2, 0.1), Vector2(-0.18, 0.35), Vector2(-0.4, 0.8), Vector2(-0.2, 0.88), Vector2(0, 0.5), Vector2(0.2, 0.88), Vector2(0.4, 0.8), Vector2(0.18, 0.35), Vector2(0.2, 0.1), Vector2(0.5, 0.3), Vector2(0.6, 0.13), Vector2(0.2, -0.2)])
			for index in silhouette.size(): silhouette[index] = center + silhouette[index] * radius
			draw_colored_polygon(silhouette, color)
			if entry.selected: draw_arc(center, radius, 0, TAU, 32, CELL_EDGE, 2, true)
			var direction: Vector2 = {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT}[entry.facing]
			var indicator_radius := minf(radius, document.cell_px() * view.zoom * 0.35)
			var tip := center + direction * indicator_radius * 1.3
			var base := center + direction * indicator_radius * 0.6
			var wing := direction.orthogonal() * indicator_radius * 0.45
			draw_colored_polygon(PackedVector2Array([tip, base + wing, base - wing]), color)
			draw_polyline(PackedVector2Array([tip, base + wing, base - wing, tip]), Color(0.06, 0.08, 0.12, color.a), indicator_radius * 0.14, true)
			continue
		if entry.shape == &"item":
			var color: Color = entry.color
			var corners := PackedVector2Array([center + Vector2(0, -radius * 0.85), center + Vector2(radius * 0.8, -radius * 0.4), center + Vector2(radius * 0.8, radius * 0.45), center + Vector2(0, radius * 0.9), center + Vector2(-radius * 0.8, radius * 0.45), center + Vector2(-radius * 0.8, -radius * 0.4)])
			draw_colored_polygon(corners, color)
			if entry.selected: draw_arc(center, radius, 0, TAU, 32, CELL_EDGE, 2, true)
			continue
		draw_circle(center, radius, entry.color)
		draw_arc(center, radius, 0, TAU, 32, CELL_EDGE if entry.selected else Color("91c7ff"), 2, true)
		var label: String = entry.label
		var font := get_theme_default_font()
		var font_size := clampi(roundi(radius * 1.4), 6, 12)
		var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, center + Vector2(-text_size.x * 0.5, font_size * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)

## Derived analysis geometry uses the retained canvas camera, with no model writes.
func analysis_geometry() -> Dictionary:
	if view.context == null or not view.context.analysis_active or view.context.active == null: return {}
	var state := view.context.active.analysis
	var settings: Dictionary = AnalysisRequest.parse(document, state.options, [], AnalysisRules.new()).value
	var endpoints := {}
	for key in ["start", "goal"]:
		if settings.has(key): endpoints[key] = settings[key]
	if view.tool is AnalysisTool: endpoints.merge(view.tool.preview_endpoint(), true)
	var points: Array = view.tool.preview_route() if view.tool.id == &"analysis_route" else settings.waypoints
	return {"endpoints": endpoints, "points": points, "path": state.selected_path(), "waits": state.waits(), "frame": analysis_snapshot()}

func analysis_snapshot() -> Dictionary:
	if view.context == null or not view.context.analysis_active or view.context.active == null: return {}
	var state := view.context.active.analysis
	var path := state.selected_path()
	if state.cursor_time == null or path.is_empty(): return {}
	if not is_same(path, _analysis_path) or _analysis_time != state.cursor_time:
		var settings: Dictionary = AnalysisRequest.parse(document, state.options, [], AnalysisRules.new()).value
		_analysis_frame = AnalysisPlayback.sample(document, settings.intruder, path, state.cursor_time)
		_analysis_path = path
		_analysis_time = state.cursor_time
	return _analysis_frame

func analysis_point_at(point: Vector2) -> int:
	var geometry := analysis_geometry()
	if geometry.is_empty(): return -1
	for index in range(geometry.points.size() - 1, -1, -1):
		if point.distance_to(analysis_center(geometry.points[index])) <= 11: return index
	return -1

func analysis_center(cell: Vector2i) -> Vector2:
	return view.cam + (Vector2(cell) + Vector2(0.5, 0.5)) * document.cell_px() * view.zoom

## One continuous round stroke: batch its segments, then fill round joins and caps.
## Points are already in canvas pixels, so both portions stay four pixels wide at any zoom.
func _draw_analysis_line(cells: Array, color: Color) -> void:
	if cells.size() < 2: return
	var corners: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if not corners.is_empty() and cell == corners[-1]: continue
		if corners.size() >= 2:
			var before := corners[-1] - corners[-2]
			var after := cell - corners[-1]
			if before.x * after.y == before.y * after.x and before.x * after.x + before.y * after.y > 0:
				corners[-1] = cell
				continue
		corners.append(cell)
	var points := PackedVector2Array()
	var segments := PackedVector2Array()
	for cell in corners:
		var point := analysis_center(cell)
		if not points.is_empty(): segments.append_array(PackedVector2Array([points[-1], point]))
		points.append(point)
	if segments.is_empty(): return
	draw_multiline(segments, color, 4.0, true)
	for point in points: draw_circle(point, 2.0, color, true, -1.0, true)

func _draw_analysis() -> void:
	var geometry := analysis_geometry()
	if geometry.is_empty(): return
	var path: Dictionary = geometry.path
	if not path.is_empty():
		if geometry.frame.is_empty():
			_draw_analysis_line(path.cells, Color("50e3d2"))
		else:
			var completed: Array = [path.cells[0]]
			var remaining: Array = [geometry.frame.position]
			for action: Dictionary in path.actions:
				if action.from == action.to: continue
				if action.time <= geometry.frame.time: completed.append(action.to)
				else: remaining.append(action.to)
			_draw_analysis_line(remaining, Color("53727d"))
			_draw_analysis_line(completed, Color("50e3d2"))
			draw_arc(analysis_center(geometry.frame.position), 16, 0, TAU, 32, Color("f4f3a4"), 3, true)
		var destroyed: Array = path.actions.filter(func(action: Dictionary) -> bool: return action.name == "destroy" and (geometry.frame.is_empty() or action.time <= geometry.frame.time))
		if not geometry.frame.is_empty() and geometry.frame.dynamic: destroyed = geometry.frame.destroyed
		for action: Dictionary in destroyed:
			var at := analysis_center(action.cell)
			draw_line(at - Vector2(6, 6), at + Vector2(6, 6), Color("ff795b"), 3, true)
			draw_line(at + Vector2(-6, 6), at + Vector2(6, -6), Color("ff795b"), 3, true)
		for index in path.events.size():
			var event: Dictionary = path.events[index]
			var at := analysis_center(event.cell)
			draw_arc(at, 8, 0, TAU, 24, Color("ffbf69"), 2, true)
			if event.kind in ["vision_enter", "camera_enter"]:
				draw_string(get_theme_default_font(), at + Vector2(-12, -10), UiText.t("vision") if event.kind == "vision_enter" else UiText.t("detection"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffbf69"))
			if path.cdp == index:
				draw_arc(at, 13, 0, TAU, 24, Color("e88cff"), 3, true)
				draw_string(get_theme_default_font(), at + Vector2(14, -10), "CDP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e88cff"))
	for wait: Dictionary in geometry.waits:
		var at := analysis_center(wait.cell)
		draw_arc(at, 11, 0, TAU, 24, Color("4a91ff"), 2, true)
		draw_line(at + Vector2(-3, -5), at + Vector2(-3, 5), Color("4a91ff"), 2)
		draw_line(at + Vector2(3, -5), at + Vector2(3, 5), Color("4a91ff"), 2)
		draw_string(get_theme_default_font(), at + Vector2(10, 22), UiText.t("Wait %s t") % String.num(wait.ticks, 3), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("4a91ff"))
	for key in geometry.endpoints:
		var at := analysis_center(geometry.endpoints[key])
		draw_circle(at, 7, Color("72ef91") if key == "start" else Color("ff7eae"))
		draw_string(get_theme_default_font(), at + Vector2(8, 14), "S" if key == "start" else "G", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	for index in geometry.points.size():
		var at := analysis_center(geometry.points[index])
		draw_circle(at, 10, Color("22394d"))
		draw_arc(at, 10, 0, TAU, 24, Color("a7c7ff"), 2, true)
		draw_string(get_theme_default_font(), at + Vector2(-4, 4), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
