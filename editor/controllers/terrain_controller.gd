## Coordinates terrain library, inspector and toolbar for the active workspace.
## TerrainRegion owns data validation; MapView owns rendering and input routing.
class_name TerrainController
extends Node

var _workspace: EditorWorkspace
var _library: TerrainPanel
var _view: MapView
var _inspector: InspectorPanel

func setup(workspace: EditorWorkspace) -> void:
	_workspace = workspace
	_library = workspace.viewport_workspace.terrain_panel
	_view = workspace.map_view
	_inspector = workspace.inspector
	_library.preset_selected.connect(_on_preset_selected)
	_inspector.terrain_property_changed.connect(_on_property_changed)
	_inspector.terrain_name_changed.connect(_on_name_changed)

func update_context(map_state: Dictionary) -> void:
	var item := MapLayers.find_item(_view.map, _view.scene.selected)
	var terrain_state := {}
	var terrain_id := ""
	if TerrainRegion.is_terrain(item):
		if not map_state.has("terrain_presets"): map_state.terrain_presets = {}
		terrain_state = map_state.terrain_presets
		terrain_id = str(item.id)
		terrain_state[terrain_id] = str(item.get("terrain_preset", ""))
	_workspace.viewport_workspace.set_terrain_context(terrain_state, terrain_id)
	_view.set_terrain_preset(_library.selected_preset() if not terrain_id.is_empty() else "")
	refresh_tools()
	if terrain_id.is_empty():
		_workspace.apply_tool("select")
	elif _view.interaction == "select":
		_workspace.apply_tool("terrain_brush")

func refresh_tools() -> void:
	var item := MapLayers.find_item(_view.map, _view.scene.selected)
	var active := TerrainRegion.is_terrain(item)
	_workspace.toolbar.set_terrain_context(active, active and MapLayers.is_visible(_view.map, _view.scene.selected))
	_view.refresh_hint()

func _on_preset_selected(preset: String) -> void:
	var item := MapLayers.find_item(_view.map, _view.scene.selected)
	if not TerrainRegion.is_terrain(item): return
	var conflict := TerrainRegion.occupancy_conflict(item, _view.map, item.terrain_cells, preset)
	if not conflict.is_empty():
		_library.set_selected_preset(str(item.terrain_preset))
		_view.set_terrain_preset(str(item.terrain_preset))
		_view.show_terrain_conflict(conflict)
		return
	_view.clear_terrain_notice()
	if TerrainRegion.set_preset(item, preset, _view.map):
		_workspace.mark_map_changed(false)
	_view.set_terrain_preset(preset)
	refresh_tools()

func _on_property_changed(id: String, preset: String, property: String, value: Variant) -> void:
	var item := MapLayers.find_item(_view.map, id)
	if id != _view.scene.selected or preset != str(item.get("terrain_preset", "")) or TerrainRegion.attributes(item).is_empty(): return
	if property == "collision_layer":
		var conflict := TerrainRegion.occupancy_conflict(item, _view.map, item.terrain_cells, preset, int(value) & 0xFFFFFFFF)
		if not conflict.is_empty():
			_inspector.inspect(_view.map, id)
			_view.show_terrain_conflict(conflict)
			return
	_view.clear_terrain_notice()
	if property == "visible":
		_workspace.set_layer_visibility(id, bool(value))
	elif TerrainRegion.set_attribute(item, property, value, _view.map):
		_view.scene.queue_redraw()
		_workspace.mark_map_changed(false)

func _on_name_changed(id: String, value: String) -> void:
	var item := MapLayers.find_item(_view.map, id)
	if id != _view.scene.selected or not TerrainRegion.is_terrain(item): return
	var next := value.strip_edges()
	var valid := not next.is_empty()
	for other in _view.map.get("scene_items", []):
		if other.get("id") != item.id and other.get("name") == next: valid = false
	if valid and next != str(item.name):
		item.name = next
		_workspace.mark_map_changed()
	elif not valid:
		_workspace.status_bar.flash("名称不能为空或与其他节点重复")
	# Restore rejected text even while the input retains keyboard focus.
	_inspector.terrain.name_edit.text = str(item.name)
