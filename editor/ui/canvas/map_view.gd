## Camera navigation, coordinate conversion and the current canvas tool host.
class_name MapView
extends Control

signal hover_changed(cell: Vector2i)
signal zoom_changed(z: float)
signal new_map_requested
signal tool_changed(id: StringName)

const ORIGIN := Vector2(20, 20)
const ZOOM_MIN := 0.005
const ZOOM_MAX := 16.0
const NAVIGATION_BAR_HEIGHT := 26.0
var cam := Vector2.ZERO
var zoom := 1.0
var tool := CanvasTools.create(&"select")
var _panning := false
var _pan_button := MOUSE_BUTTON_NONE
var _navigation_down := false
var _centered := false
var _fit_to_view := true
var _last_canvas_size := Vector2.ZERO
var _notice := ""
var _notice_time := 0.0

@onready var top_ruler: MapRuler = $TopRuler
@onready var left_ruler: MapRuler = $LeftRuler
@onready var canvas: Control = $Canvas
@onready var scene: MapScene = $Canvas/MapScene
@onready var create_map_button: Button = $EmptyState/Content/CreateMapButton
@onready var navigation_hint: Label = $NavigationBar/Row/Hint
@onready var selection_count_label: Label = $NavigationBar/Row/SelectionCellCount

var context: EditorContext
var document: SceneDocument
var _texture: Texture2D
var _bound_session: DocumentSession
var grid_enabled := true
var measurement_enabled := true
var show_coords := false
var analysis_grid: Variant = null
var texture: Texture2D:
	get: return _texture if context == null or document == null else context.basemaps.texture(document)
var show_grid: bool:
	get: return document != null and (analysis_grid if context != null and context.analysis_active and analysis_grid != null else document.node("grid").props.visible)

func _ready() -> void:
	clip_contents = true
	refresh_hint()
	create_map_button.pressed.connect(func() -> void: new_map_requested.emit())
	for node in [top_ruler, left_ruler, scene]:
		node.view = self
	scene.hover_changed.connect(func(c: Vector2i) -> void: hover_changed.emit(c))
	resized.connect(_on_resized)
	get_window().focus_exited.connect(cancel_gestures)
	mouse_exited.connect(func() -> void:
		scene.hover = Vector2i(-1, -1)
		tool.leave_canvas()
		hover_changed.emit(scene.hover)
		scene.queue_redraw())

func _process(dt: float) -> void:
	if not _centered and size.x > 40 and document != null:
		reset_view()
	if not _notice.is_empty():
		_notice_time -= dt
		if _notice_time <= 0: clear_notice()

func bind(editor_context: EditorContext) -> void:
	context = editor_context
	context.active_document_changed.connect(_bind_document)
	context.simulation_changed.connect(func() -> void:
		cancel_gestures()
		_redraw_all())
	context.simulation_updated.connect(_redraw_all)
	context.selection_changed.connect(func(_id: String) -> void:
		cancel_gestures()
		refresh_hint())
	context.frame_selection_changed.connect(func() -> void:
		cancel_gestures()
		refresh_hint()
		_redraw_all())
	context.tool_changed.connect(func(id: StringName) -> void: set_tool(CanvasTools.create(id)))
	context.placement_changed.connect(func() -> void:
		set_tool(CanvasTools.create(&"place" if context.placement != null else context.tool)))
	context.document_edited.connect(func(session: DocumentSession, edit: SceneEdit, _reverted: bool) -> void:
		if session != context.active: return
		cancel_gestures(false)
		if edit.before.has("grid") and (edit.before.grid.props.columns != edit.after.grid.props.columns or edit.before.grid.props.rows != edit.after.grid.props.rows):
			reset_view()
		if edit.structural: scene.prune_geometry()
		refresh_hint()
		_redraw_all())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _bind_document())
	context.project_changed.connect(func() -> void: set_project_name(context.project_root.get_file()))
	context.analysis_mode_changed.connect(refresh_hint)
	context.analysis_breakpoint_changed.connect(_redraw_all)
	context.analysis_changed.connect(func() -> void:
		if context.active != null and context.active.analysis.running: cancel_gestures()
		_redraw_all())
	context.edit_rejected.connect(func(issues: Array[Diagnostic]) -> void:
		show_notice(UiText.render(issues[0].text)))
	_bind_document()

func _bind_document() -> void:
	if _bound_session != null: _bound_session.view = capture_view()
	_bound_session = context.active
	set_document(null if _bound_session == null else _bound_session.document)
	var broken := _bound_session != null and _bound_session.is_broken()
	var missing_image := document != null and texture == null
	$EmptyState/Content/Title.text = UiText.t("Damaged scene") if broken else (UiText.t("No basemap") if missing_image else UiText.t("Empty workspace"))
	$EmptyState/Content/Hint.text = UiText.t("The scene is damaged. Repair it in Script") if broken else (UiText.t("Basemap is not loaded. See diagnostics in Validation.") if missing_image else (UiText.t("No map open in this project.") if not context.project_root.is_empty() else UiText.t("No project or map open.")))
	create_map_button.visible = document == null and not broken
	if _bound_session != null and not _bound_session.view.is_empty(): restore_view(_bound_session.view)

func set_document(value: SceneDocument, image_texture: Texture2D = null) -> void:
	analysis_grid = null
	_notice = ""
	_notice_time = 0.0
	document = value
	cancel_gestures()
	_texture = image_texture
	scene.clear_geometry()
	cam = Vector2.ZERO
	zoom = 1.0
	_centered = false
	_fit_to_view = true
	show_coords = false
	set_tool(CanvasTools.create(&"select" if context == null else context.tool))
	$EmptyState.visible = document == null or texture == null
	$NavigationBar.visible = document != null
	refresh_grid()

func has_grid() -> bool:
	return document != null and grid_enabled

func has_measurement() -> bool:
	return document != null and measurement_enabled

func refresh_grid() -> void:
	tool.cancel()
	top_ruler.visible = has_grid()
	left_ruler.visible = has_grid()
	_redraw_all()

func set_tool(value: CanvasTool) -> void:
	if context != null and context.simulation != null and value.id != &"select": return
	tool.cancel()
	tool = value
	tool.view = self
	tool.context = context
	_stop_camera_drag()
	_update_cursor()
	refresh_hint()
	tool_changed.emit(tool.id)
	_redraw_all()

## Cancel in-progress input when leaving the canvas without resetting the loaded view.
func cancel_gestures(clear_hover := true) -> void:
	_navigation_down = false
	_stop_camera_drag()
	tool.cancel()
	if clear_hover: scene.hover = Vector2i(-1, -1)
	hover_changed.emit(scene.hover)
	_update_cursor()
	_redraw_all()

func set_project_name(project_name: String) -> void:
	$EmptyState/Content/Hint.text = UiText.t("No map open in this project.") if not project_name.is_empty() else UiText.t("No project or map open.")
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
	mouse_default_cursor_shape = Control.CURSOR_MOVE if navigation_active or _navigation_down or Input.is_key_pressed(_navigation_key()) else tool.cursor()

func refresh_hint() -> void:
	var modifier := navigation_modifier_name()
	var navigation := UiText.t("%s + left drag to pan  |  %s + scroll to zoom") % [modifier, modifier]
	var hint := tool.hint()
	var target := null if context == null else context.cell_target()
	if context != null and context.analysis_active:
		if not tool is AnalysisTool: hint = UiText.t("Analyse is read-only - Use the analysis point / route tools")
	elif hint.is_empty() and target != null:
		hint = CellRenderers.hint(context.selected_node(), document.is_visible(target.node_id))
	navigation_hint.text = (navigation if hint.is_empty() else hint + "  ·  " + navigation) if _notice.is_empty() else _notice
	navigation_hint.tooltip_text = _notice
	if _notice.is_empty(): navigation_hint.remove_theme_color_override("font_color")
	else: navigation_hint.add_theme_color_override("font_color", Color("edbe82"))
	var count := tool.selection_count()
	selection_count_label.visible = count >= 0
	selection_count_label.text = UiText.t("%d cells selected") % count if count >= 0 else ""

func show_notice(message: String) -> void:
	_notice = UiText.core(message)
	_notice_time = 6.0
	refresh_hint()

func clear_notice() -> void:
	_notice = ""
	_notice_time = 0.0
	refresh_hint()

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

func image_point(position_in_view: Vector2) -> Vector2:
	var world := canvas_to_world(screen_to_canvas(position_in_view))
	return world - document.node("image").props.offset

func image_to_canvas(point: Vector2) -> Vector2:
	return cam + (point + document.node("image").props.offset) * zoom

func preserve_camera() -> void:
	_fit_to_view = false

func _analysis_navigation_only() -> bool:
	return context != null and context.analysis_active and not tool is AnalysisTool

func _route_release(position_in_view: Vector2) -> void:
	if _analysis_navigation_only(): return
	tool.release(scene.canvas_pos_to_cell(screen_to_canvas(position_in_view)), image_point(position_in_view))
	refresh_hint()
	_redraw_all()

func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if ev is InputEventKey and (ev.keycode == _navigation_key() or ev.physical_keycode == _navigation_key()):
		_navigation_down = ev.pressed
		if ev.pressed: tool.cancel()
		else: _stop_camera_drag()
		_update_cursor()
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE and (tool.active or String(tool.id).begins_with("analysis_") or (context != null and context.placement != null)):
		if context != null:
			context.cancel_placement()
			if not tool.active and String(tool.id).begins_with("analysis_"): context.set_tool(&"select")
		tool.cancel()
		refresh_hint()
		_redraw_all()
		get_viewport().set_input_as_handled()
	# Input runs before GUI routing, completing inside and outside releases exactly once.
	if ev is InputEventMouseButton and not ev.pressed:
		if ev.button_index == _pan_button: _stop_camera_drag()
		if ev.button_index == MOUSE_BUTTON_LEFT and document != null and tool.active:
			_route_release(get_global_transform_with_canvas().affine_inverse() * ev.position)

func _gui_input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or document == null: return
	if ev is InputEventMouseButton:
		var navigation_active := _navigation_pressed(ev)
		_update_cursor(navigation_active)
		if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if ev.pressed and navigation_active:
				tool.cancel()
				var direction := 1.0 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
				_zoom_at(screen_to_canvas(ev.position), pow(1.15, direction * clampf(ev.factor, 0.01, 8.0)))
				accept_event()
			return
		if ev.pressed and navigation_active and ev.button_index == MOUSE_BUTTON_LEFT and canvas_rect().has_point(ev.position):
			tool.cancel()
			_panning = true
			_pan_button = ev.button_index
			accept_event()
			return
		if ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed and canvas_rect().has_point(ev.position):
			if _analysis_navigation_only(): return
			tool.secondary(scene.canvas_pos_to_cell(screen_to_canvas(ev.position)), image_point(ev.position))
			_redraw_all()
			return
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed and canvas_rect().has_point(ev.position):
				if _analysis_navigation_only(): return
				tool.press(scene.canvas_pos_to_cell(screen_to_canvas(ev.position)), image_point(ev.position))
			refresh_hint()
			_redraw_all()
			accept_event()
	elif ev is InputEventMouseMotion:
		var navigation_active := _navigation_pressed(ev)
		_update_cursor(navigation_active)
		if navigation_active: tool.cancel()
		else: _stop_camera_drag()
		if _panning:
			_fit_to_view = false
			cam += ev.relative
		elif tool.active:
			tool.drag(scene.canvas_pos_to_cell(screen_to_canvas(ev.position)), image_point(ev.position))
		scene.update_hover_at(screen_to_canvas(ev.position))
		refresh_hint()
		_redraw_all()
		accept_event()
	elif ev is InputEventPanGesture:
		if _navigation_pressed(ev) and not is_zero_approx(ev.delta.y):
			tool.cancel()
			_zoom_at(screen_to_canvas(ev.position), pow(1.15, clampf(-ev.delta.y, -8.0, 8.0)))
			accept_event()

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
