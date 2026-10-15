## Cell-set presentation is registered per node type; tools only use target kinds.
class_name CellRenderers extends RefCounted

static var _registry := {
	&"area": {"property": "cells", "requires": "",
		"idle_hint": "选择上方工具编辑选区", "hidden_hint": "当前对象已隐藏", "unloaded_hint": "", "edit_label": "编辑区域选区"},
	&"camera": {"property": "detection_action", "requires": "",
		"idle_hint": "选择动画帧后编辑检测选区", "hidden_hint": "当前对象已隐藏", "unloaded_hint": "", "edit_label": "编辑检测帧选区"},
	&"terrain": {"property": "cells", "requires": "kind",
		"idle_hint": "选择上方工具编辑地形群", "hidden_hint": "当前地形群已隐藏", "unloaded_hint": "（未加载地形）", "edit_label": "绘制地形"},
	&"detection": {"property": "cells", "requires": "",
		"idle_hint": "选择上方工具编辑选区", "hidden_hint": "当前对象已隐藏", "unloaded_hint": "", "edit_label": "编辑检测选区"},
}

static func for_node(node: SceneNode) -> Dictionary:
	return _registry[node.type] if node != null and _registry.has(node.type) else {}

static func fill_enabled(node: SceneNode, renderer: Dictionary) -> bool:
	return renderer.requires.is_empty() or node.props[renderer.requires] != ""

static func edit_label(node: SceneNode) -> String:
	var renderer := for_node(node)
	return "编辑选区" if renderer.is_empty() else renderer.edit_label

static func hint(node: SceneNode, visible: bool, editing := "", erasing := false) -> String:
	var renderer := for_node(node)
	if renderer.is_empty(): return editing
	if not visible: return renderer.hidden_hint
	if editing.is_empty(): return renderer.idle_hint
	return editing + (renderer.unloaded_hint if not erasing and not fill_enabled(node, renderer) else "")
