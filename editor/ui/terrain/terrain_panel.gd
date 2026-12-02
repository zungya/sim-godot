## Kind selection is a scene edit; cards only display the selected terrain.
class_name TerrainPanel extends VBoxContainer

@onready var cards := {"ground_preset": %GroundPreset, "floor_preset": %FloorPreset, "wall_preset": %WallPreset, "entrance_preset": %EntrancePreset}
var _context: EditorContext

func _ready() -> void:
	for id in cards:
		cards[id].preset_color = TerrainPresets.KINDS[id].color
		cards[id].pressed.connect(func() -> void:
			_context.edit(UiText.t("Change terrain kind"), SceneOps.set_terrain_kind.bind(_context.selected_id(), id if cards[id].button_pressed else "")))

func bind(context: EditorContext) -> void:
	_context = context
	context.selection_changed.connect(func(_id: String) -> void: _refresh())
	context.active_document_changed.connect(_refresh)
	context.simulation_changed.connect(_refresh)
	context.analysis_mode_changed.connect(_refresh)
	context.document_replaced.connect(func(session: DocumentSession) -> void:
		if session == context.active: _refresh())
	context.document_edited.connect(func(session: DocumentSession, edit: SceneEdit, _reverted: bool) -> void:
		if session == context.active and context.selected_id() in edit.changed_ids(): _refresh())
	context.edit_rejected.connect(func(_issues: Array[Diagnostic]) -> void: _refresh())
	_refresh()

func _refresh() -> void:
	var node := _context.selected_node()
	var active := node != null and node.type == &"terrain"
	for id in cards:
		cards[id].disabled = not active or not _context.can_edit()
		cards[id].set_pressed_no_signal(active and node.props.kind == id)
	%SelectionLabel.text = node.props.kind if active and not node.props.kind.is_empty() else UiText.t("Not selected")
