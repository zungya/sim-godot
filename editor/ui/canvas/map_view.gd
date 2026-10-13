## Shared canvas composition, camera navigation and image calibration input.
## TerrainCanvasTool owns cell-edit gestures; MapScene and MapRuler own drawing.
class_name MapView
extends Control

signal hover_changed(cell: Vector2i)
signal zoom_changed(z: float)
signal new_map_requested
signal measurement_started
signal measurement_finished(start: Vector2, end: Vector2)
signal offset_changed(offset: Vector2)
signal interaction_changed(mode: String)

const ORIGIN := Vector2(20, 20)
const ZOOM_MIN := 0.005
const ZOOM_MAX := 16.0
const NAVIGATION_BAR_HEIGHT := 26.0
var cam := Vector2.ZERO
var zoom := 1.0
var calibration_mode := false
var interaction := "select"
var measure_start := Vector2.ZERO
var measure_end := Vector2.ZERO
var _drawing := false
var _offset_drag := false
var _panning := false
var _pan_button := MOUSE_BUTTON_NONE
var _navigation_down := false
var _centered := false
var _fit_to_view := true
var _last_canvas_size := Vector2.ZERO
var _terrain_notice := ""
var _terrain_notice_time := 0.0

@onready var top_ruler: MapRuler = $TopRuler
@onready var left_ruler: MapRuler = $LeftRuler
@onready var canvas: Control = $Canvas
@onready var scene: MapScene = $Canvas/MapScene
@onready var create_map_button: Button = $EmptyState/Content/CreateMapButton
@onready var navigation_hint: Label = $NavigationBar/Row/Hint
@onready var terrain_cell_count: Label = $NavigationBar/Row/TerrainCellCount
@onready var terrain_tool := TerrainCanvasTool.new(self)

var context: EditorContext
var document: SceneDocument
var _texture: Texture2D
var _bound_session: DocumentSession
var grid_enabled := true
var measurement_enabled := true
var show_coords := false
var texture: Texture2D:
	get: return _texture if context == null or document == null else context.basemaps.texture(document)
var show_grid: bool:
	get: return document != null and document.node("grid").props.visible

func _ready() -> void:
	clip_contents = true
	refresh_hint()
	create_map_button.pressed.connect(func() -> void: new_map_requested.emit())
	for node in [top_ruler, left_ruler, scene]:
		node.view = self
	scene.hover_changed.connect(func(c: Vector2i) -> void: hover_changed.emit(c))
	resized.connect(_on_resized)
	get_window().focus_exited.connect(func() -> void:
		_navigation_down = false
		_stop_camera_drag()
		_offset_drag = false
		terrain_tool.cancel()
		_update_cursor())
	mouse_exited.connect(func() -> void:
		scene.hover = Vector2i(-1, -1)
		terrain_tool.leave_canvas()
		hover_changed.emit(scene.hover)
		scene.queue_redraw())

func _process(dt: float) -> void:
	if not _centered and size.x > 40 and document != null:
		reset_view()
	if not _terrain_notice.is_empty():
		_terrain_notice_time -= dt
		if _terrain_notice_time <= 0: clear_terrain_notice()

func bind(editor_context: EditorContext) -> void:
	context = editor_context
	context.active_document_changed.connect(_bind_document)
	context.selection_changed.connect(func(_id: String) -> void:
		cancel_gestures()
		refresh_hint())
	context.tool_changed.connect(func(tool: StringName) -> void: set_interaction(tool))
	context.document_edited.connect(func(session: DocumentSession, edit: SceneEdit, _reverted: bool) -> void:
		if session != context.active: return
		cancel_gestures(false)
		if "image" in edit.changed_ids():
			measure_start = document.node("image").props.measure_start
			measure_end = document.node("image").props.measure_end
		if edit.before.has("grid") and (edit.before.grid.props.columns != edit.after.grid.props.columns or edit.before.grid.props.rows != edit.after.grid.props.rows):
			reset_view()
		if edit.structural: scene.prune_geometry()
		refresh_hint()
		_redraw_all())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _bind_document())
	context.project_changed.connect(func() -> void: set_project_name(context.project_root.get_file()))
	context.edit_rejected.connect(func(issues: Array[Diagnostic]) -> void:
		if issues[0].code == "TERRAIN_OVERLAP": show_notice(issues[0].message))
	_bind_document()

func _bind_document() -> void:
	if _bound_session != null: _bound_session.view = capture_view()
	_bound_session = context.active
	set_document(null if _bound_session == null else _bound_session.document)
	var broken := _bound_session != null and _bound_session.is_broken()
	var missing_image := document != null and texture == null
	$EmptyState/Content/Title.text = "场景已损坏" if broken else ("无底图" if missing_image else "Empty workspace")
	$EmptyState/Content/Hint.text = "场景已损坏，请在 Script 中修复" if broken else ("底图未加载，请查看 Validation 中的诊断。" if missing_image else ("No map open in this project." if not context.project_root.is_empty() else "No project or map open."))
	create_map_button.visible = document == null and not broken
	if _bound_session != null and not _bound_session.view.is_empty(): restore_view(_bound_session.view)

func set_document(value: SceneDocument, image_texture: Texture2D = null) -> void:
	_terrain_notice = ""
	_terrain_notice_time = 0.0
	document = value
	cancel_gestures()
	_texture = image_texture
	scene.clear_geometry()
	cam = Vector2.ZERO
	zoom = 1.0
	_centered = false
	_fit_to_view = true
	show_coords = false
	if document != null:
		measure_start = document.node("image").props.measure_start
		measure_end = document.node("image").props.measure_end
	set_interaction("select" if context == null else context.tool)
	$EmptyState.visible = document == null or texture == null
	$NavigationBar.visible = document != null
	refresh_grid()

func has_grid() -> bool:
	return document != null and grid_enabled

func has_measurement() -> bool:
	return document != null and (measurement_enabled or _drawing)

func refresh_grid() -> void:
	terrain_tool.cancel()
	top_ruler.visible = has_grid()
	left_ruler.visible = has_grid()
	_redraw_all()

func set_interaction(mode: String) -> void:
	terrain_tool.cancel()
	interaction = mode
	_offset_drag = false
	_stop_camera_drag()
	_update_cursor()
	refresh_hint()
	interaction_changed.emit(mode)
	_redraw_all()

## Cancel in-progress input when leaving the canvas without resetting the loaded view.
func cancel_gestures(clear_hover := true) -> void:
	_navigation_down = false
	_stop_camera_drag()
	_drawing = false
	_offset_drag = false
	terrain_tool.cancel()
	if clear_hover: scene.hover = Vector2i(-1, -1)
	hover_changed.emit(scene.hover)
	_update_cursor()
	_redraw_all()

func set_project_name(project_name: String) -> void:
	$EmptyState/Content/Hint.text = "No map open in this project." if not project_name.is_empty() else "No project or map open."
	create_map_button.disabled = project_name.is_empty()

func set_show_coords(value: bool) -> void:
	show_coords = value
	scene.queue_redraw()

static func navigation_modifier_name() -> String:
	return "Command" if OS.get_name() == "macOS" else "Ctrl"

func _navigation_key() -> int:
	return KEY_META if OS.get_name() == "macOS" else KEY_CTRL

func _navigation_pressed(event: InputEventWithModifiers) -> bool:
	# Some native scroll events omit modifiers; retain the platform's modifier key state.
	var modifier_pressed := event.meta_pressed if OS.get_name() == "macOS" else event.ctrl_pressed
	return modifier_pressed or _navigation_down or Input.is_key_pressed(_navigation_key())

func _stop_camera_drag() -> void:
	_panning = false
	_pan_button = MOUSE_BUTTON_NONE

func _update_cursor(navigation_active := false) -> void:
	mouse_default_cursor_shape = Control.CURSOR_MOVE if navigation_active or _navigation_down or Input.is_key_pressed(_navigation_key()) or interaction == "offset" else Control.CURSOR_CROSS if interaction == "measure" or interaction.begins_with("terrain_") else Control.CURSOR_ARROW

func refresh_hint() -> void:
	var modifier := navigation_modifier_name()
	var navigation := "%s + 左键拖动平移  ·  %s + 滚动缩放" % [modifier, modifier]
	var item := null if context == null else context.selected_node()
	var hint := ""
	if item != null and item.type == &"terrain":
		if not document.is_visible(item.id): hint = "当前地形群已隐藏"
		elif interaction.begins_with("terrain_"):
			hint = ToolbarPanel.TOOL_NAMES[interaction]
			if not interaction.begins_with("terrain_erase") and item.props.kind.is_empty(): hint += "（未加载地形）"
		else: hint = "选择上方工具编辑地形群"
	navigation_hint.text = (navigation if hint.is_empty() else hint + "  ·  " + navigation) if _terrain_notice.is_empty() else _terrain_notice
	navigation_hint.tooltip_text = _terrain_notice
	if _terrain_notice.is_empty(): navigation_hint.remove_theme_color_override("font_color")
	else: navigation_hint.add_theme_color_override("font_color", Color("edbe82"))
	refresh_terrain_count()

func show_notice(message: String) -> void:
	_terrain_notice = message
	_terrain_notice_time = 6.0
	refresh_hint()

func show_terrain_conflict(conflict: Dictionary) -> void:
	var cell: Vector2i = conflict.cell
	_terrain_notice = "已拒绝：<%d, %d> 的 Layer %d 已被「%s」占用" % [cell.x, cell.y, conflict.layer, conflict.other_name]
	_terrain_notice_time = 6.0
	refresh_hint()

func clear_terrain_notice() -> void:
	_terrain_notice = ""
	_terrain_notice_time = 0.0
	refresh_hint()

func refresh_terrain_count() -> void:
	var item := null if context == null else context.selected_node()
	terrain_cell_count.visible = item != null and item.type == &"terrain"
	terrain_cell_count.text = "已选 %d 格" % scene.terrain_selection_cell_count() if terrain_cell_count.visible else ""

func canvas_rect() -> Rect2:
	return Rect2(ORIGIN, _canvas_size())

func _canvas_size() -> Vector2:
	return (size - ORIGIN - Vector2(0, NAVIGATION_BAR_HEIGHT)).max(Vector2.ONE)

func reset_view() -> void:
	if document == null:
		return
	var image_rect := Rect2(document.node("image").props.offset, Vector2(document.node("image").props.size))
	var bounds := image_rect
	if has_grid():
		bounds = Rect2(Vector2.ZERO, Vector2(document.grid_size()) * document.cell_px())
	var available := (_canvas_size() - Vector2(80, 72)).max(Vector2.ONE)
	zoom = clampf(minf(available.x / bounds.size.x, available.y / bounds.size.y), ZOOM_MIN, ZOOM_MAX)
	cam = (_canvas_size() - bounds.size * zoom) * 0.5 - bounds.position * zoom
	_last_canvas_size = _canvas_size()
	_centered = true
	_fit_to_view = true
	zoom_changed.emit(zoom)
	_redraw_all()

func zoom_step(factor: float) -> void:
	_zoom_at(_canvas_size() * 0.5, factor)

func capture_view() -> Dictionary:
	return {"cam": cam, "zoom": zoom, "fit": _fit_to_view, "canvas_size": _canvas_size(), "show_coords": show_coords}

func restore_view(state: Dictionary) -> void:
	set_show_coords(state.show_coords)
	if state.fit: reset_view()
	else:
		zoom = state.zoom
		cam = state.cam + (_canvas_size() - state.canvas_size) * 0.5
		_last_canvas_size = _canvas_size()
		_centered = true
		_fit_to_view = false
		zoom_changed.emit(zoom)
		_redraw_all()

func _on_resized() -> void:
	var new_size := _canvas_size()
	if _centered:
		if _fit_to_view:
			reset_view.call_deferred()
		else:
			cam += (new_size - _last_canvas_size) * 0.5
	_last_canvas_size = new_size
	_redraw_all()

func _redraw_all() -> void:
	queue_redraw()
	for node in [top_ruler, left_ruler, scene]:
		node.queue_redraw()

func screen_to_canvas(p: Vector2) -> Vector2:
	return p - ORIGIN

func canvas_to_world(p: Vector2) -> Vector2:
	return (p - cam) / zoom

func grid_canvas_rect() -> Rect2:
	return Rect2(cam, Vector2(document.grid_size()) * document.cell_px() * zoom) if has_grid() else Rect2()

func grid_axis_position(index: int, horizontal: bool) -> float:
	var axis := 0 if horizontal else 1
	return ORIGIN[axis] + cam[axis] + index * document.cell_px() * zoom

func _image_point(position_in_view: Vector2) -> Vector2:
	var world := canvas_to_world(screen_to_canvas(position_in_view))
	return world - document.node("image").props.offset

func _clamp_image(point: Vector2) -> Vector2:
	return point.clamp(Vector2.ZERO, Vector2(document.node("image").props.size))

func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if ev is InputEventKey and (ev.keycode == _navigation_key() or ev.physical_keycode == _navigation_key()):
		_navigation_down = ev.pressed
		if ev.pressed:
			terrain_tool.cancel()
		if not ev.pressed:
			_stop_camera_drag()
		_update_cursor()
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE and terrain_tool.active:
		terrain_tool.cancel()
		get_viewport().set_input_as_handled()
	# Complete a drag even when its release lands outside the canvas.
	if ev is InputEventMouseButton and not ev.pressed:
		if ev.button_index == _pan_button:
			_stop_camera_drag()
		if ev.button_index == MOUSE_BUTTON_LEFT:
			terrain_tool.finish(get_global_transform().affine_inverse() * ev.position)
			if _drawing:
				var local_position: Vector2 = get_global_transform().affine_inverse() * ev.position
				measure_end = _clamp_image(_image_point(local_position))
				_finish_measurement()
			_offset_drag = false

func _gui_input(ev: InputEvent) -> void:
	if document == null:
		return
	if ev is InputEventMouseButton:
		var navigation_active := _navigation_pressed(ev)
		_update_cursor(navigation_active)
		if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if ev.pressed and navigation_active:
				terrain_tool.cancel()
				var direction := 1.0 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
				_zoom_at(screen_to_canvas(ev.position), pow(1.15, direction * clampf(ev.factor, 0.01, 8.0)))
				accept_event()
			return
		if ev.pressed and navigation_active and ev.button_index == MOUSE_BUTTON_LEFT and Rect2(ORIGIN, _canvas_size()).has_point(ev.position):
			terrain_tool.cancel()
			_panning = true
			_pan_button = ev.button_index
			_offset_drag = false
			accept_event()
			return
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if not ev.pressed:
				terrain_tool.finish(ev.position)
				if _drawing:
					measure_end = _clamp_image(_image_point(ev.position))
					_finish_measurement()
				_offset_drag = false
			elif Rect2(ORIGIN, _canvas_size()).has_point(ev.position):
				var image_point := _image_point(ev.position)
				var on_image := Rect2(Vector2.ZERO, Vector2(document.node("image").props.size)).has_point(image_point)
				if has_grid():
					on_image = on_image and grid_canvas_rect().has_point(screen_to_canvas(ev.position))
				if calibration_mode and interaction == "measure" and on_image:
					measurement_started.emit()
					measure_start = image_point
					measure_end = image_point
					_drawing = true
				elif calibration_mode and interaction == "offset" and has_grid() and on_image:
					_offset_drag = true
				elif not calibration_mode:
					if terrain_tool.selected_item() != null:
						terrain_tool.begin(ev.position)
					else:
						context.select("grid")
		accept_event()
	elif ev is InputEventMouseMotion:
		var navigation_active := _navigation_pressed(ev)
		_update_cursor(navigation_active)
		if navigation_active:
			terrain_tool.cancel()
		if not navigation_active:
			_stop_camera_drag()
		if _panning:
			_fit_to_view = false
			cam += ev.relative
		elif _drawing:
			measure_end = _clamp_image(_image_point(ev.position))
		elif _offset_drag:
			offset_changed.emit(document.node("image").props.offset + ev.relative / zoom)
			_fit_to_view = false
		elif terrain_tool.active:
			terrain_tool.update(ev.position)
		scene.update_hover_at(screen_to_canvas(ev.position))
		_redraw_all()
		accept_event()
	elif ev is InputEventPanGesture:
		# Trackpads and phased macOS scrolling arrive as gestures, not wheel buttons.
		if _navigation_pressed(ev) and not is_zero_approx(ev.delta.y):
			terrain_tool.cancel()
			_zoom_at(screen_to_canvas(ev.position), pow(1.15, clampf(-ev.delta.y, -8.0, 8.0)))
			accept_event()

func _finish_measurement() -> void:
	_drawing = false
	set_interaction("select")
	measurement_finished.emit(measure_start, measure_end)
	_redraw_all()

func _zoom_at(canvas_pos: Vector2, factor: float) -> void:
	if document == null:
		return
	_fit_to_view = false
	var world := canvas_to_world(canvas_pos)
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	cam = canvas_pos - world * zoom
	zoom_changed.emit(zoom)
	_redraw_all()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), EditorStyle.VIEWPORT_BG)
