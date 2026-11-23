## Factories and presentation live together, so a tool is registered in one place.
class_name CanvasTools extends RefCounted

static var _registry := {
	&"select": {"factory": func() -> CanvasTool: return SelectTool.new(), "targets": [], "default": false, "toolbar": true, "requires_visible": false,
		"title": "Select", "icon": "select", "tooltip": "选择工具 · 查看画布"},
	&"terrain_brush": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"brush"), "targets": [&"cells"], "default": true, "toolbar": true, "requires_visible": true,
		"title": "涂选", "icon": "terrain_brush", "tooltip": "涂选 · 左键拖动添加单元格"},
	&"terrain_line": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"line"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "直线添加", "icon": "terrain_line", "tooltip": "直线添加 · 从起点到终点添加一格宽的直线；松开确认，Esc 取消"},
	&"terrain_rect": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"rect"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "矩形添加", "icon": "terrain_rect", "tooltip": "矩形添加 · 左键框选，松开确认；Esc 取消"},
	&"terrain_rect_outline": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"rect_outline"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "矩形边缘", "icon": "terrain_rect_outline", "tooltip": "矩形边缘 · 只添加一格宽的四条边；松开确认，Esc 取消"},
	&"terrain_erase": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"erase"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "擦除", "icon": "terrain_erase", "tooltip": "擦除 · 左键拖动移除当前选区的单元格"},
	&"terrain_erase_rect": {"factory": func() -> CanvasTool: return CellPaintTool.new(&"erase_rect"), "targets": [&"cells"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "矩形擦除", "icon": "terrain_erase_rect", "tooltip": "矩形擦除 · 左键框选，松开确认；Esc 取消"},
	&"move": {"factory": func() -> CanvasTool: return CellMoveTool.new(), "targets": [&"cell"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "移动", "icon": "move", "tooltip": "移动 · 设置对象位置或拖动端点，松开确认；Esc 取消"},
	&"route": {"factory": func() -> CanvasTool: return RouteTool.new(), "targets": [&"cell"], "types": [&"character"], "default": false, "toolbar": true, "requires_visible": true,
		"title": "路线", "icon": "terrain_line", "tooltip": "路线 · 点击添加路线点，拖动已有点移动；Esc 取消"},
	&"place": {"factory": func() -> CanvasTool: return PlacementTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
		"title": "放置", "icon": "", "tooltip": ""},
	&"measure": {"factory": func() -> CanvasTool: return MeasureTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
		"title": "测量", "icon": "", "tooltip": ""},
	&"offset": {"factory": func() -> CanvasTool: return OffsetTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
		"title": "图片偏移", "icon": "", "tooltip": ""},
}

static func _static_init() -> void:
	for name in ["start", "goal", "route"]:
		_registry[StringName("analysis_" + name)] = {"factory": func() -> CanvasTool: return AnalysisTool.new(), "targets": [], "default": false, "toolbar": false, "requires_visible": false,
			"title": "分析选点", "icon": "", "tooltip": ""}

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
	return _registry[id].title

static func button_info(id: StringName) -> Dictionary:
	return {"icon": _registry[id].icon, "tooltip": _registry[id].tooltip}
