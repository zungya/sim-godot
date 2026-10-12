## The library selects the one kind applied to the selected terrain group.
class_name TerrainPanel
extends VBoxContainer

signal preset_selected(preset_id: String)
@onready var cards := {"ground_preset": %GroundPreset, "floor_preset": %FloorPreset,
	"wall_preset": %WallPreset}
var selection_state := {}
var node_id := ""

func _ready() -> void:
	for id in cards:
		cards[id].preset_color = TerrainPresets.KINDS[id].color
		cards[id].pressed.connect(_on_preset_pressed.bind(id))
	_sync_selection()

func set_context(state: Dictionary, id: String) -> void:
	selection_state = state
	node_id = id
	_sync_selection()

func selected_preset() -> String:
	var selected := str(selection_state.get(node_id, ""))
	return selected if selected in cards else ""

func set_selected_preset(id: String) -> void:
	if not node_id.is_empty():
		selection_state[node_id] = id if cards.has(id) else ""
	_sync_selection()

func _on_preset_pressed(id: String) -> void:
	if node_id.is_empty():
		return
	var selected: String = id if cards[id].button_pressed else ""
	# Empty selection unloads the kind; the group's coordinate selection is retained.
	selection_state[node_id] = selected
	_sync_selection()
	preset_selected.emit(selected)

func _sync_selection() -> void:
	var selected := selected_preset()
	for id in cards:
		cards[id].set_pressed_no_signal(id == selected)
	%SelectionLabel.text = selected if not selected.is_empty() else "未选择"
