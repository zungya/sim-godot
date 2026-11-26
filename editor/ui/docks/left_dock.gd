## Owns the Scene/FileSystem split; resizing preserves its user-adjusted ratio.
@tool
class_name LeftDock
extends VSplitContainer

@export_range(0.1, 0.9) var scene_ratio := 0.61
@onready var scene_dock: DockTabs = %SceneDock
@onready var filesystem_dock: DockTabs = %FileSystemDock
@onready var tree_panel: SceneTreePanel = %SceneTreePanel
@onready var timeline_panel: AnalysisTimelinePanel = %AnalysisTimelinePanel
@onready var filesystem_panel: FileSystemPanel = %FileSystemPanel
@onready var resource_hint: Label = %ResourceHint
var _layout_pending := false

func _ready() -> void:
	resized.connect(_queue_layout)
	dragged.connect(func(offset: int) -> void:
		scene_ratio = clampf(0.5 + float(offset) / _available_height(), 0.1, 0.9))
	_queue_layout()

func show_resource(path: String) -> void:
	var kind := "Folder" if DirAccess.dir_exists_absolute(path) else path.get_extension().to_upper()
	resource_hint.text = "%s\n\nResource type: %s" % [path, kind]

func _available_height() -> float:
	return maxf(size.y - get_theme_constant("separation"), 1.0)

func _queue_layout() -> void:
	if not _layout_pending:
		_layout_pending = true
		_apply_ratio.call_deferred()

func _apply_ratio() -> void:
	_layout_pending = false
	split_offset = roundi(_available_height() * (scene_ratio - 0.5))
