## Authored menus bind action identity; window presets remain presentation commands.
class_name MenuBarPanel extends PanelContainer

signal window_mode_requested(mode: int)
signal window_size_requested(size: Vector2i)
const WINDOW_PRESETS := [Vector2i(1280, 720), Vector2i(1440, 900), Vector2i(1024, 768), Vector2i(1680, 720)]
@onready var file_menu: PopupMenu = $HBox/Menus/Scene
@onready var project_menu: PopupMenu = $HBox/Menus/Project
@onready var edit_menu: PopupMenu = $HBox/Menus/Edit
@onready var view_menu: PopupMenu = $HBox/Menus/View
@onready var run_menu: PopupMenu = $HBox/Menus/Run
@onready var help_menu: PopupMenu = $HBox/Menus/Help
@onready var edit_tab: Button = $HBox/WorkspaceBox/EditTab
@onready var script_tab: Button = $HBox/WorkspaceBox/ScriptTab
@onready var analyse_tab: Button = $HBox/WorkspaceBox/AnalyseTab
@onready var _window_menu: PopupMenu = $HBox/Menus/View/WindowMode
@onready var _size_menu: PopupMenu = $HBox/Menus/View/WindowSize
@onready var run_button: Button = $HBox/RunBtn
@onready var pause_button: Button = $HBox/PauseBtn
@onready var stop_button: Button = $HBox/StopBtn
@onready var gateway_button: Button = $HBox/GatewayBtn
var _actions: EditorActions
var _entries: Array[Dictionary] = []

func _ready() -> void:
	$HBox/Menus.set_process_shortcut_input(false)
	view_menu.set_item_submenu_node(view_menu.get_item_index(4), _window_menu)
	view_menu.set_item_submenu_node(view_menu.get_item_index(5), _size_menu)
	view_menu.about_to_popup.connect(func() -> void: set_window_mode(get_window().mode))
	_window_menu.id_pressed.connect(func(mode: int) -> void: window_mode_requested.emit(mode))
	_size_menu.id_pressed.connect(func(index: int) -> void: window_size_requested.emit(WINDOW_PRESETS[index]))
	for popup: PopupMenu in [project_menu, file_menu, edit_menu, view_menu, run_menu, help_menu]:
		if not popup.has_meta(&"actions"): continue
		var bindings: Dictionary = popup.get_meta(&"actions")
		for item in bindings:
			var index := popup.get_item_index(item)
			popup.set_item_metadata(index, bindings[item])
			_entries.append({"popup": popup, "index": index, "id": bindings[item]})
		popup.id_pressed.connect(func(item: int) -> void:
			var id: Variant = popup.get_item_metadata(popup.get_item_index(item))
			if id != null: _actions.trigger(id))
	for entry in _buttons() + _mode_buttons():
		entry[0].pressed.connect(func() -> void: _actions.trigger(entry[1]))
	set_window_mode(get_window().mode)

func bind(actions: EditorActions) -> void:
	_actions = actions
	actions.state_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	for entry in _buttons():
		entry[0].disabled = not _actions.is_enabled(entry[1])
		entry[0].tooltip_text = _actions.title(entry[1])
	for entry in _entries:
		var popup: PopupMenu = entry.popup
		# Application registers later than Workspace.
		var registered := _actions.has(entry.id)
		popup.set_item_disabled(entry.index, not registered or not _actions.is_enabled(entry.id))
		if not registered: continue
		popup.set_item_text(entry.index, _actions.title(entry.id))
		popup.set_item_shortcut(entry.index, _actions.shortcut_for(entry.id))
		if popup.is_item_checkable(entry.index): popup.set_item_checked(entry.index, _actions.is_checked(entry.id))
	for entry in _mode_buttons():
		entry[0].set_pressed_no_signal(_actions.is_checked(entry[1]))
		entry[0].disabled = not _actions.is_enabled(entry[1])

func _mode_buttons() -> Array:
	return [[edit_tab, &"mode.canvas"], [script_tab, &"mode.script"], [analyse_tab, &"mode.analyse"]]

func _buttons() -> Array:
	return [[run_button, &"simulation.run"], [pause_button, &"simulation.pause"], [stop_button, &"simulation.stop"], [gateway_button, &"gateway.open"]]

func set_window_mode(mode: int) -> void:
	var fullscreen := mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	for index in _window_menu.item_count:
		_window_menu.set_item_checked(index, _window_menu.get_item_id(index) == (Window.MODE_FULLSCREEN if fullscreen else mode))
