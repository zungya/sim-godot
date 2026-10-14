## Native SVG resources for scene controls; sized cache for data-driven Tree/canvas icons.
class_name EIcons
extends RefCounted
const IDS: Array[String] = ["chevron_down", "search", "minus", "node", "select", "move", "play", "grid", "coords", "folder", "map", "help", "pause", "stop", "plus", "expand", "updown", "file_scene", "file_script", "file_cfg", "chevron_right", "dots", "eye", "eye_off", "terrain_brush", "terrain_line", "terrain_rect", "terrain_rect_outline", "terrain_erase", "terrain_erase_rect"]
static var _cache := {}

static func tex(icon_id: String, px := 16) -> Texture2D:
	var key := '%s@%d' % [icon_id, px]
	if _cache.has(key):
		return _cache[key]
	if icon_id not in IDS:
		return null
	var texture: Texture2D = load('res://editor/ui/icons/%s.svg' % icon_id)
	if texture.get_width() != px:
		var img := Image.new()
		var svg := FileAccess.get_file_as_string('res://editor/ui/icons/%s.svg' % icon_id)
		if img.load_svg_from_string(svg, float(px) / texture.get_width()) != OK:
			return null
		texture = ImageTexture.create_from_image(img)
	_cache[key] = texture
	return texture
