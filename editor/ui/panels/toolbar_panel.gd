class_name ToolbarPanel
extends PanelContainer

signal zoom_step_requested(factor: float)
signal tool_changed(tool: String)
signal grid_toggled(on: bool)
signal coords_toggled(on: bool)
signal reset_view_requested
const TOOL_ORDER := ["select", "terrain_brush", "terrain_line", "terrain_rect", "terrain_rect_outline", "terrain_erase", "terrain_erase_rect"]
const TOOL_NAMES := {"select": "Select", "terrain_brush": "涂选", "terrain_line": "直线添加", "terrain_rect": "矩形添加", "terrain_rect_outline": "矩形边缘", "terrain_erase": "擦除", "terrain_erase_rect": "矩形擦除"}
@onready var tool_buttons := {"select": $HBox/SelectBtn, "terrain_brush": $HBox/TerrainBrush, "terrain_line": $HBox/TerrainLine,
	"terrain_rect": $HBox/TerrainRect, "terrain_rect_outline": $HBox/TerrainRectOutline, "terrain_erase": $HBox/TerrainErase, "terrain_erase_rect": $HBox/TerrainEraseRect}
@onready var grid_btn: Button = $HBox/GridBtn
@onready var coords_btn: Button = $HBox/CoordsBtn
@onready var zoom_btn: Button = $HBox/ZoomBtn
@onready var map_size_lbl: Label = $HBox/MapSizeLbl

func _ready() -> void:
	for tool in tool_buttons:
		tool_buttons[tool].toggled.connect(func(on: bool) -> void:
			if on: tool_changed.emit(tool))
	grid_btn.toggled.connect(func(on: bool) -> void: grid_toggled.emit(on))
	coords_btn.toggled.connect(func(on: bool) -> void: coords_toggled.emit(on))
	zoom_btn.pressed.connect(func() -> void: reset_view_requested.emit())
	$HBox/ZoomOut.pressed.connect(func() -> void: zoom_step_requested.emit(1.0 / 1.15))
	$HBox/ZoomIn.pressed.connect(func() -> void: zoom_step_requested.emit(1.15))

func set_tool(tool: String) -> void:
	for id in tool_buttons:
		tool_buttons[id].set_pressed_no_signal(id == tool)

func set_terrain_context(active: bool, visible_group: bool) -> void:
	for id in tool_buttons:
		if id == "select": continue
		tool_buttons[id].visible = active
		tool_buttons[id].disabled = not visible_group

func set_map_active(active: bool) -> void:
	for button in $HBox.get_children():
		if button is BaseButton:
			button.disabled = not active
	if not active:
		$HBox/SelectBtn.set_pressed_no_signal(false)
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
	if node == null:
		set_terrain_context(false, false)
		return
	set_tool(_context.tool)
	set_terrain_context(node.type == &"terrain", _context.active.document.is_visible(node.id))
	var size := _context.active.document.grid_size()
	set_map_size_text(size.x, size.y)
	grid_btn.set_pressed_no_signal(_context.active.document.node("grid").props.visible)

static func available_for(node: SceneNode) -> PackedStringArray:
	return PackedStringArray(TOOL_ORDER if node != null and node.type == &"terrain" else ["select"])

static func default_for(node: SceneNode, current: StringName) -> StringName:
	if String(current) in available_for(node): return current
	return &"terrain_brush" if node != null and node.type == &"terrain" else &"select"
