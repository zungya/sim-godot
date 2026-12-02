## Cell-set presentation is registered per node type; tools only use target kinds.
class_name CellRenderers extends RefCounted

static var _registry := {
	&"area": {"property": "cells", "requires": "",
		"idle_hint": "Use the tools above to edit selected cells", "hidden_hint": "This object is hidden", "unloaded_hint": "", "edit_label": "Edit area cells"},
	&"camera": {"property": "detection_action", "requires": "",
		"idle_hint": "Select an animation frame to edit detection cells", "hidden_hint": "This object is hidden", "unloaded_hint": "", "edit_label": "Edit detection frame cells"},
	&"terrain": {"property": "cells", "requires": "kind",
		"idle_hint": "Use the tools above to edit terrain cells", "hidden_hint": "This terrain is hidden", "unloaded_hint": "(no terrain loaded)", "edit_label": "Paint terrain"},
	&"detection": {"property": "cells", "requires": "",
		"idle_hint": "Use the tools above to edit selected cells", "hidden_hint": "This object is hidden", "unloaded_hint": "", "edit_label": "Edit detection cells"},
}

static func for_node(node: SceneNode) -> Dictionary:
	return _registry[node.type] if node != null and _registry.has(node.type) else {}

static func fill_enabled(node: SceneNode, renderer: Dictionary) -> bool:
	return renderer.requires.is_empty() or node.props[renderer.requires] != ""

static func edit_label(node: SceneNode) -> String:
	var renderer := for_node(node)
	return UiText.t("Edit cells") if renderer.is_empty() else UiText.t(renderer.edit_label)

static func hint(node: SceneNode, visible: bool, editing := "", erasing := false) -> String:
	var renderer := for_node(node)
	if renderer.is_empty(): return editing
	if not visible: return UiText.t(renderer.hidden_hint)
	if editing.is_empty(): return UiText.t(renderer.idle_hint)
	return editing + (UiText.t(renderer.unloaded_hint) if not erasing and not fill_enabled(node, renderer) else "")
