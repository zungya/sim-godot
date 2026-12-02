class_name ToolbarPanel extends PanelContainer

const TOOL_BUTTON = preload("res://editor/ui/components/canvas_tool_button.tscn")
var tool_buttons: Dictionary[StringName, Button] = {}
@onready var grid_btn: Button = $HBox/GridBtn
@onready var coords_btn: Button = $HBox/CoordsBtn
@onready var zoom_btn: Button = $HBox/ZoomBtn
@onready var map_size_lbl: Label = $HBox/MapSizeLbl
@onready var _view_buttons := {&"view.toggle_grid": grid_btn, &"view.toggle_coords": coords_btn,
	&"view.fit": zoom_btn, &"view.zoom_out": $HBox/ZoomOut, &"view.zoom_in": $HBox/ZoomIn}
var _context: EditorContext

func _ready() -> void:
	var group := ButtonGroup.new()
	group.resource_local_to_scene = true
	for id in CanvasTools.toolbar_ids():
		var button: Button = TOOL_BUTTON.instantiate()
		var info := CanvasTools.button_info(id)
		button.name = id
		button.icon = EIcons.tex(info.icon, 16)
		button.tooltip_text = info.tooltip
		button.button_group = group
		button.visible = id in CanvasTools.available_for(null)
		$HBox/Tools.add_child(button)
		button.pressed.connect(func() -> void: _context.actions.trigger(StringName("tool." + id)))
		tool_buttons[id] = button
	for id in _view_buttons:
		_view_buttons[id].pressed.connect(func() -> void: _context.actions.trigger(id))

func set_zoom_text(z: float) -> void:
	zoom_btn.text = "%d%%" % roundi(z * 100)

func bind(context: EditorContext) -> void:
	_context = context
	context.actions.state_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var node := _context.selected_node()
	var available := CanvasTools.available_for(_context.cell_target())
	if not _context.can_edit():
		available.clear()
		available.append(&"select")
	for id in tool_buttons:
		var action := StringName("tool." + id)
		tool_buttons[id].visible = id in available
		tool_buttons[id].disabled = not _context.actions.is_enabled(action)
		tool_buttons[id].set_pressed_no_signal(_context.actions.is_enabled(action) and _context.actions.is_checked(action))
	for id in _view_buttons:
		_view_buttons[id].disabled = not _context.actions.is_enabled(id)
	grid_btn.set_pressed_no_signal(_context.actions.is_checked(&"view.toggle_grid"))
	coords_btn.set_pressed_no_signal(_context.actions.is_checked(&"view.toggle_coords"))
	if node == null:
		zoom_btn.text = "—"
		map_size_lbl.text = UiText.t("No map")
	else:
		var size := _context.active.document.grid_size()
		map_size_lbl.text = "%d × %d" % [size.x, size.y]
