class_name ToolbarPanel
extends PanelContainer

signal zoom_step_requested(factor: float)
signal tool_changed(tool: String)
signal grid_toggled(on: bool)
signal coords_toggled(on: bool)
signal reset_view_requested
const TOOL_BUTTON = preload("res://editor/ui/components/canvas_tool_button.tscn")
var tool_buttons: Dictionary[StringName, Button] = {}
@onready var grid_btn: Button = $HBox/GridBtn
@onready var coords_btn: Button = $HBox/CoordsBtn
@onready var zoom_btn: Button = $HBox/ZoomBtn
@onready var map_size_lbl: Label = $HBox/MapSizeLbl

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
		button.toggled.connect(func(on: bool) -> void:
			if on: tool_changed.emit(id))
		tool_buttons[id] = button
	grid_btn.toggled.connect(func(on: bool) -> void: grid_toggled.emit(on))
	coords_btn.toggled.connect(func(on: bool) -> void: coords_toggled.emit(on))
	zoom_btn.pressed.connect(func() -> void: reset_view_requested.emit())
	$HBox/ZoomOut.pressed.connect(func() -> void: zoom_step_requested.emit(1.0 / 1.15))
	$HBox/ZoomIn.pressed.connect(func() -> void: zoom_step_requested.emit(1.15))

func set_tool(tool: String) -> void:
	for id in tool_buttons:
		tool_buttons[id].set_pressed_no_signal(id == tool)

func set_map_active(active: bool) -> void:
	for button in $HBox.get_children():
		if button is BaseButton:
			button.disabled = not active
	for button in tool_buttons.values():
		button.disabled = not active
		if not active: button.set_pressed_no_signal(false)
	if not active:
		zoom_btn.text = "—"
		map_size_lbl.text = "No map"

func set_zoom_text(z: float) -> void:
	zoom_btn.text = "%d%%" % roundi(z * 100)

func set_map_size_text(w: int, h: int) -> void:
	map_size_lbl.text = "%d × %d" % [w, h]

func sync_view_toggles(grid: bool, coords: bool) -> void:
	grid_btn.set_pressed_no_signal(grid)
	coords_btn.set_pressed_no_signal(coords)

var _context: EditorContext

func bind(context: EditorContext) -> void:
	_context = context
	tool_changed.connect(func(tool: String) -> void: context.set_tool(StringName(tool)))
	context.active_document_changed.connect(_refresh)
	context.selection_changed.connect(func(_id: String) -> void: _refresh())
	context.tool_changed.connect(func(_tool: StringName) -> void: _refresh())
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active: _refresh())
	_refresh()

func _refresh() -> void:
	var node := _context.selected_node()
	set_map_active(node != null)
	var available := CanvasTools.available_for(node)
	for id in tool_buttons:
		tool_buttons[id].visible = id in available
		tool_buttons[id].disabled = not CanvasTools.is_enabled_for(id, node, null if _context.active == null else _context.active.document)
	if node == null: return
	set_tool(_context.tool)
	var size := _context.active.document.grid_size()
	set_map_size_text(size.x, size.y)
	grid_btn.set_pressed_no_signal(_context.active.document.node("grid").props.visible)
