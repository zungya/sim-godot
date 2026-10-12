## Shared scene hierarchy and inherited visibility for map layers and placed items.
class_name MapLayers
extends RefCounted

const PARENTS := {"map": "", "image": "map", "grid": "map", "entity": "map",
	"staticEntity": "entity", "dynamicEntity": "entity", "semantic": "map",
	"trigger": "map", "signal": "map"}
const VISUAL_LAYERS := ["staticEntity", "dynamicEntity", "semantic"]
const ITEM_LAYERS := ["staticEntity", "dynamicEntity", "semantic", "trigger", "signal"]
const NODE_TYPES := {
	"staticEntity": ["terrain", "entrance", "object"],
	"dynamicEntity": ["character", "camera", "laser"],
	"semantic": ["area", "jump"],
	"trigger": ["timer", "detection", "eventTrigger"],
	"signal": ["noticeCli"]}

static func item_key(item: Dictionary) -> String:
	return "item:" + str(item.get("id", ""))

static func find_item(m: Dictionary, key: String) -> Dictionary:
	for item in m.get("scene_items", []):
		if item is Dictionary and item.get("layer") in ITEM_LAYERS and item_key(item) == key:
			return item
	return {}

static func items(m: Dictionary, layer: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in m.get("scene_items", []):
		if item is Dictionary and not str(item.get("id", "")).is_empty() and item.get("layer") == layer:
			result.append(item)
	return result

static func add_item(m: Dictionary, layer: String, type_name: String) -> Dictionary:
	if m.is_empty() or type_name not in NODE_TYPES.get(layer, []):
		return {}
	var used_ids: Array[String] = []
	var used_names: Array[String] = []
	for item in m.get("scene_items", []):
		if item is Dictionary:
			used_ids.append(str(item.get("id", "")))
			used_names.append(str(item.get("name", "")))
	var suffix := 1
	var item_id := type_name
	while item_id in used_ids:
		suffix += 1
		item_id = "%s_%d" % [type_name, suffix]
	suffix = 1
	var item_name := type_name
	while item_name in used_names:
		suffix += 1
		item_name = "%s (%d)" % [type_name, suffix]
	var item := {"id": item_id, "name": item_name, "layer": layer, "type": type_name}
	if type_name == "terrain":
		item.terrain_preset = ""
		item.terrain_cells = {}
		item.terrain_revision = 0
		item.terrain_attributes = {}
	if not m.has("scene_items"):
		m.scene_items = []
	m.scene_items.append(item)
	return item

static func _item_layer(m: Dictionary, key: String) -> String:
	for layer in ITEM_LAYERS:
		for item in items(m, layer):
			if item_key(item) == key:
				return layer
	return ""

static func supports_visibility(m: Dictionary, key: String) -> bool:
	if m.is_empty() or key in ["trigger", "signal"]:
		return false
	return PARENTS.has(key) or _item_layer(m, key) in VISUAL_LAYERS

static func is_local_visible(m: Dictionary, key: String) -> bool:
	var attributes := TerrainRegion.attributes(find_item(m, key)) if key.begins_with("item:") else {}
	if not attributes.is_empty():
		return bool(attributes.visible)
	return bool(m.get("visibility", {}).get(key, true))

static func is_visible(m: Dictionary, key: String) -> bool:
	if not supports_visibility(m, key):
		return true
	var current := key
	while not current.is_empty():
		if not is_local_visible(m, current):
			return false
		current = str(PARENTS[current]) if PARENTS.has(current) else _item_layer(m, current)
	return true

static func set_visible(m: Dictionary, key: String, value: bool) -> bool:
	if not supports_visibility(m, key) or is_local_visible(m, key) == value:
		return false
	if not m.has("visibility"):
		m.visibility = {}
	m.visibility[key] = value
	if key.begins_with("item:"):
		TerrainRegion.set_attribute(find_item(m, key), "visible", value, m)
	return true
