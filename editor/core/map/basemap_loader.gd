## External basemaps are decoded by their contents, independent of their suffix.
class_name BasemapLoader
extends RefCounted

static func load_image(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Cannot open the basemap file; check that it exists and is readable."}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.is_empty():
		return {"ok": false, "error": "The basemap file is empty; choose another image."}
	var source := Image.new()
	var source_format := _detect_format(bytes)
	var error := ERR_FILE_UNRECOGNIZED
	match source_format:
		"png": error = source.load_png_from_buffer(bytes)
		"jpeg": error = source.load_jpg_from_buffer(bytes)
		"webp": error = source.load_webp_from_buffer(bytes)
		"bmp": error = source.load_bmp_from_buffer(bytes)
	# ImageIO also handles AVIF/HEIF and some exports unsupported by Godot.
	# Conversion is confined to a temporary file; the selected file is read-only.
	var used_system_decoder := false
	if error != OK or source.is_empty():
		source = _load_with_system_decoder(path)
		used_system_decoder = not source.is_empty()
	if source.is_empty():
		return {"ok": false, "error": "Cannot decode the basemap; export it as PNG or choose a JPEG / WebP / BMP image."}
	if source.get_format() not in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]:
		source.convert(Image.FORMAT_RGBA8)
	return {"ok": true, "image": source, "source_format": source_format, "system_decoder": used_system_decoder}

static func _detect_format(bytes: PackedByteArray) -> String:
	if bytes.size() >= 8 and bytes.slice(0, 8) == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]):
		return "png"
	if bytes.size() >= 3 and bytes[0] == 255 and bytes[1] == 216 and bytes[2] == 255:
		return "jpeg"
	if bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		return "webp"
	if bytes.size() >= 2 and bytes[0] == 66 and bytes[1] == 77:
		return "bmp"
	if bytes.size() >= 16 and bytes.slice(4, 8).get_string_from_ascii() == "ftyp":
		var brand := bytes.slice(8, 12).get_string_from_ascii()
		if brand in ["avif", "avis"]:
			return "avif"
		if brand in ["heic", "heix", "hevc", "hevx", "mif1", "msf1"]:
			return "heif"
	return ""

static func _load_with_system_decoder(path: String) -> Image:
	var source := Image.new()
	if OS.get_name() != "macOS" or not FileAccess.file_exists("/usr/bin/sips"):
		return source
	var temporary := ProjectSettings.globalize_path("user://basemap_decode_%d_%d.png" % [OS.get_process_id(), Time.get_ticks_usec()])
	var output: Array = []
	var exit_code := OS.execute("/usr/bin/sips", PackedStringArray([
		"--setProperty", "format", "png", ProjectSettings.globalize_path(path), "--out", temporary
	]), output, true)
	if exit_code == 0 and FileAccess.file_exists(temporary):
		if source.load_png_from_buffer(FileAccess.get_file_as_bytes(temporary)) != OK:
			source = Image.new()
	if FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return source
