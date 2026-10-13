## 状态栏：只做状态展示，由 EditorWorkspace 推送内容。
class_name StatusBarPanel
extends PanelContainer

@onready var pos_lbl: Label = $HBox/PosLbl
@onready var terr_lbl: Label = $HBox/TerrLbl
@onready var ent_lbl: Label = $HBox/EntLbl
@onready var msg_lbl: Label = $HBox/MsgLbl
@onready var tool_lbl: Label = $HBox/ToolLbl
@onready var zoom_lbl: Label = $HBox/ZoomLbl
@onready var map_lbl: Label = $HBox/MapLbl
@onready var msg_timer: Timer = $MsgTimer
var _idle_message := "No project or map open"
var _project_name := ""


func _ready() -> void:
	msg_timer.timeout.connect(func() -> void: msg_lbl.text = _idle_message)

func set_map_active(active: bool) -> void:
	msg_timer.stop()
	_idle_message = "Ready" if active else "Project open · No map open" if not _project_name.is_empty() else "No project or map open"
	msg_lbl.text = _idle_message
	set_hover(Vector2i(-1, -1), "", "")
	if active:
		set_dirty(false)
	else:
		tool_lbl.text = "—"
		zoom_lbl.text = "—"
		map_lbl.text = "No map"
		$HBox/DirtyLbl.text = "—"
		$HBox/DirtyLbl.add_theme_color_override("font_color", EditorStyle.TEXT_DIM)

func set_project_name(project_name: String) -> void:
	_project_name = project_name


func set_hover(cell: Vector2i, terrain_name: String, entity_text: String) -> void:
	pos_lbl.text = "(%d,%d)" % [cell.x, cell.y] if cell.x >= 0 and cell.y >= 0 else "(—,—)"
	terr_lbl.text = terrain_name if terrain_name != "" else " "
	ent_lbl.text = entity_text if entity_text != "" else " "


func set_tool_name(name: String) -> void:
	tool_lbl.text = name


func set_zoom(z: float) -> void:
	zoom_lbl.text = "%d%%" % roundi(z * 100)


func set_map_size(w: int, h: int) -> void:
	map_lbl.text = "%d × %d" % [w, h]


func flash(msg: String) -> void:
	msg_lbl.text = msg
	msg_timer.start()


func set_dirty(dirty: bool) -> void:
	$HBox/DirtyLbl.text = "● Modified" if dirty else "● Ready"
	$HBox/DirtyLbl.add_theme_color_override("font_color", Color("dcc28e") if dirty else EditorStyle.GREEN)

var _context: EditorContext

func bind(context: EditorContext) -> void:
	_context = context
	context.notice.connect(flash)
	context.project_changed.connect(func() -> void: set_project_name(context.project_root.get_file()))
	context.documents_changed.connect(_refresh_document)
	context.active_document_changed.connect(_refresh_document)
	_refresh_document()

func _refresh_document() -> void:
	set_map_active(_context.active != null)
	set_dirty(_context.is_project_dirty())
	if _context.active != null and not _context.active.is_broken():
		var grid := _context.active.document.grid_size()
		set_map_size(grid.x, grid.y)
