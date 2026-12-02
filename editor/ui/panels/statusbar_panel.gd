## Context drives document status; Workspace forwards canvas hover and zoom.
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
var _idle_message := UiText.t("No project or map open")
var _project_name := ""


func _ready() -> void:
	msg_timer.timeout.connect(_refresh_simulation)

func set_map_active(active: bool) -> void:
	msg_timer.stop()
	_idle_message = UiText.t("Ready") if active else UiText.t("Project open · No map open") if not _project_name.is_empty() else UiText.t("No project or map open")
	msg_lbl.text = _idle_message
	set_hover(Vector2i(-1, -1))
	if active:
		set_dirty(false)
	else:
		tool_lbl.text = "—"
		zoom_lbl.text = "—"
		map_lbl.text = UiText.t("No map")
		$HBox/DirtyLbl.text = "—"
		$HBox/DirtyLbl.add_theme_color_override("font_color", EditorStyle.TEXT_DIM)

func set_project_name(project_name: String) -> void:
	_project_name = project_name


func set_hover(cell: Vector2i) -> void:
	pos_lbl.text = "(%d,%d)" % [cell.x, cell.y] if cell.x >= 0 and cell.y >= 0 else "(—,—)"
	terr_lbl.text = " "
	ent_lbl.text = " "


func set_tool_name(name: String) -> void:
	tool_lbl.text = name


func set_zoom(z: float) -> void:
	zoom_lbl.text = "%d%%" % roundi(z * 100)


func set_map_size(w: int, h: int) -> void:
	map_lbl.text = "%d × %d" % [w, h]


func flash(msg: String) -> void:
	msg_lbl.text = UiText.core(msg)
	msg_timer.start()


func set_dirty(dirty: bool) -> void:
	$HBox/DirtyLbl.text = UiText.t("● Modified") if dirty else UiText.t("● Ready")
	$HBox/DirtyLbl.add_theme_color_override("font_color", Color("dcc28e") if dirty else EditorStyle.GREEN)

var _context: EditorContext
var _has_document := false

func bind(context: EditorContext) -> void:
	_context = context
	context.notice.connect(flash)
	context.simulation_changed.connect(_refresh_simulation)
	context.simulation_updated.connect(_refresh_simulation)
	context.tool_changed.connect(func(tool: StringName) -> void: set_tool_name(CanvasTools.title(tool)))
	context.project_changed.connect(_refresh_project)
	context.documents_changed.connect(_refresh_document)
	context.active_document_changed.connect(_refresh_document)
	_refresh_document()

func _refresh_document() -> void:
	var active := _context.active != null
	if active != _has_document:
		_has_document = active
		set_map_active(active)
	set_dirty(_context.is_project_dirty())
	if _context.active != null and not _context.active.is_broken():
		var grid := _context.active.document.grid_size()
		set_map_size(grid.x, grid.y)

func _refresh_project() -> void:
	set_project_name(_context.project_root.get_file())
	_has_document = _context.active != null
	set_map_active(_has_document)
	_refresh_document()

func _refresh_simulation() -> void:
	msg_timer.stop()
	msg_lbl.text = _idle_message if _context.simulation == null else _context.simulation.status()
