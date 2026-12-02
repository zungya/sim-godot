## Factories and presentation live together, so a tool is registered in one place.
class_name CanvasTools extends RefCounted

static var _registry := {
	&"select": {"factory": func() -> CanvasTool: return SelectTool.new(), "targets": [], "default": false, "toolbar": true, "requires_visible": false,
		"title": "Select", "icon": "select", "tooltip": "Select tool - View the canvas"},
	&"terrain_brush": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"brush"), "targets": [&"cells"], "default": true, "toolbar": true, "requires_visible": true,
		"title": "Paint cells", "icon": "terrain_brush", "tooltip": "Paint - Left drag to add cells"},
	&"terrain_line": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"line"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Add line", "icon": "terrain_line", "tooltip": "Add line - Add a one-cell-wide line from start to end; release to confirm, Esc cancels"},
	&"terrain_rect": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"rect"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Add rectangle", "icon": "terrain_rect", "tooltip": "Add rectangle - Left drag, release to confirm; Esc cancels"},
	&"terrain_rect_outline": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"rect_outline"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Rectangle border", "icon": "terrain_rect_outline", "tooltip": "Rectangle border - Add a one-cell-wide border; release to confirm, Esc cancels"},
	&"terrain_erase": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"erase"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Erase", "icon": "terrain_erase", "tooltip": "Erase - Left drag to remove selected cells"},
	&"terrain_erase_rect": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"erase_rect"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Erase rectangle", "icon": "terrain_erase_rect", "tooltip": "Erase rectangle - Left drag, release to confirm; Esc cancels"},
	&"move": {"factory": func() -> CanvasTool: return CellMoveTool.new(), "targets": [&"cell"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Move", "icon": "move", "tooltip": "Move - Set positions or drag endpoints; release to confirm, Esc cancels"},
	&"route": {"factory": func() -> CanvasTool: return RouteTool.new(), "targets": [&"cell"], "types": [&"character"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "Route", "icon": "terrain_line", "tooltip": "Route - Click to add points, drag existing points to move; Esc cancels"},
	&"place": {"factory": func() -> CanvasTool: return PlacementTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
		"title": "Place", "icon": "", "tooltip": ""},
	&"measure": {"factory": func() -> CanvasTool: return MeasureTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
		"title": "Measure", "icon": "", "tooltip": ""},
	&"offset": {"factory": func() -> CanvasTool: return OffsetTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
		"title": "Image offset", "icon": "", "tooltip": ""},
}

static func _static_init() -> void:
	for name in ["start", "goal", "route"]:
		_registry[StringName("analysis_" + name)] = {"factory": func() -> CanvasTool: return AnalysisTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
			"title": "Analysis point", "icon": "", "tooltip": ""}

static func toolbar_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in _registry:
		if _registry[id].toolbar: result.append(id)
	return result

static func available_for(target: CellTarget) -> Array[StringName]:
	var result: Array[StringName] = []
	for id in toolbar_ids():
		if _registry[id].has("types") and (target == null or target.node_type not in _registry[id].types): continue
		if _registry[id].targets.is_empty() or (target != null and target.kind in _registry[id].targets): result.append(id)
	return result

static func is_enabled_for(id: StringName, target: CellTarget, document: SceneDocument) -> bool:
	return document != null and id in available_for(target) and (not _registry[id].requires_visible or document.is_visible(target.node_id))

static func default_for(target: CellTarget, current: StringName) -> StringName:
	var available := available_for(target)
	if current in available: return current
	for id in available:
		if _registry[id].default: return id
	return &"select"

static func create(id: StringName) -> CanvasTool:
	var tool: CanvasTool = _registry[id].factory.call()
	tool.id = id
	return tool

static func title(id: StringName) -> String:
	return UiText.t(_registry[id].title)

static func button_info(id: StringName) -> Dictionary:
	return {"icon": _registry[id].icon, "tooltip": UiText.t(_registry[id].tooltip)}
