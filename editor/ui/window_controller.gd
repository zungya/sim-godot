## Native window modes, scaling and restore bounds; independent of workspace layout.
class_name EditorWindowController
extends Node

signal mode_changed(mode: int)
@export var enabled := true

var _windowed_rect := Rect2i()
var _fullscreen_return_mode := Window.MODE_WINDOWED
var _display_transition_active := false
var _display_requested_mode := Window.MODE_WINDOWED
var _pending_window_rect := Rect2i()

const DESIGN_SIZE := Vector2i(1440, 900)
const MIN_WINDOW_SIZE := Vector2i(960, 600)

func _ready() -> void:
	if not enabled:
		set_process_input(false)
		return
	var win := get_window()
	win.title = "sim-front — Grid Map Editor"
	win.min_size = MIN_WINDOW_SIZE
	win.unresizable = false
	win.content_scale_size = DESIGN_SIZE
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_windowed_rect = Rect2i(win.position, win.size if win.mode == Window.MODE_WINDOWED else DESIGN_SIZE)
	_display_requested_mode = win.mode
	win.size_changed.connect(_sync_window_menu)

func toggle_fullscreen() -> void:
	var mode := _display_requested_mode if _display_transition_active else get_window().mode
	if mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		set_window_mode(_fullscreen_return_mode)
	else:
		set_window_mode(Window.MODE_FULLSCREEN)


func set_window_mode(mode: int) -> void:
	_display_requested_mode = mode
	if _display_transition_active:
		return
	var win := get_window()
	var previous := win.mode
	if mode == previous:
		if mode == Window.MODE_WINDOWED and _pending_window_rect.has_area():
			_restore_window_rect()
		_sync_window_menu()
		return
	_display_transition_active = true
	if previous == Window.MODE_WINDOWED:
		_windowed_rect = Rect2i(win.position, win.size)
	if mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		_fullscreen_return_mode = previous if previous == Window.MODE_MAXIMIZED else Window.MODE_WINDOWED
	win.mode = mode
	# macOS reports its requested mode before the native Space animation finishes.
	# Serialize mode changes and restore bounds after that animation has completed.
	var native_animation := OS.get_name() == "macOS" and DisplayServer.get_name() != "headless" and (
		previous in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] or
		mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN])
	if native_animation:
		await get_tree().create_timer(0.8).timeout
	else:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless" and win.mode != mode:
		win.mode = mode
		await get_tree().create_timer(0.8 if native_animation else 0.1).timeout
	if mode == Window.MODE_WINDOWED:
		_restore_window_rect()
	_sync_window_menu()
	_display_transition_active = false
	if _display_requested_mode != mode:
		set_window_mode(_display_requested_mode)


func _restore_window_rect() -> void:
	if _pending_window_rect.has_area():
		_windowed_rect = _pending_window_rect
		_pending_window_rect = Rect2i()
	if _windowed_rect.size == Vector2i.ZERO:
		return
	var win := get_window()
	win.size = _windowed_rect.size
	win.position = _windowed_rect.position


func set_window_size(requested: Vector2i) -> void:
	var win := get_window()
	var desired := requested
	var area := DisplayServer.screen_get_usable_rect(win.current_screen)
	if area.has_area():
		var available := (Vector2(area.size) - Vector2(48, 64)).max(Vector2.ONE)
		var factor := minf(1.0, minf(available.x / requested.x, available.y / requested.y))
		desired = Vector2i((Vector2(requested) * factor).round())
	# Very wide presets may need a smaller physical minimum to fit the monitor.
	win.min_size = Vector2i(mini(MIN_WINDOW_SIZE.x, desired.x), mini(MIN_WINDOW_SIZE.y, desired.y))
	var position := win.position
	if area.has_area():
		position = area.position + (area.size - desired) / 2
	_pending_window_rect = Rect2i(position, desired)
	_fullscreen_return_mode = Window.MODE_WINDOWED
	set_window_mode(Window.MODE_WINDOWED)


func _sync_window_menu() -> void:
	mode_changed.emit(get_window().mode)


func _input(ev: InputEvent) -> void:
	# Display shortcuts also work while a property text field is focused.
	if not ev is InputEventKey or not ev.pressed or ev.echo:
		return
	if ev.keycode == KEY_F11:
		toggle_fullscreen()
	elif ev.keycode == KEY_F10:
		var mode := _display_requested_mode if _display_transition_active else get_window().mode
		set_window_mode(Window.MODE_WINDOWED if mode == Window.MODE_MAXIMIZED else Window.MODE_MAXIMIZED)
	else:
		return
	get_viewport().set_input_as_handled()

