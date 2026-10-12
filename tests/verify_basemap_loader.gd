## Decode real file contents, unusual PNG variants and mislabeled AVIF, read-only.
extends SceneTree

const PALETTE_PNG := "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABAQMAAADO7O3JAAAABlBMVEX/AAAA/wDSh+9xAAAAAnRSTlMA/1uRIrUAAAAKSURBVHicY3AAAABCAEEpN/TvAAAAAElFTkSuQmCC"
const GRAY16_PNG := "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABEAAAAACB2fwVAAAADUlEQVR4nGNgYPj/HwADAgH/5ncLrgAAAABJRU5ErkJggg=="
var checks := 0
var failures: Array[String] = []

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _verify_image(path: String, bytes: PackedByteArray, format: String, dimensions: Vector2i) -> Dictionary:
	_write(path, bytes)
	var result := BasemapLoader.load_image(path)
	_check(result.ok, "Decode " + format + " regardless of suffix: " + path.get_file())
	if result.ok:
		var image: Image = result.image
		_check(image.get_size() == dimensions and result.source_format == format, "Dimensions and content format survive " + format + " decoding")
	_check(FileAccess.get_file_as_bytes(path) == bytes, "Source stays byte-for-byte unchanged: " + path.get_file())
	return result

func _init() -> void:
	var folder := ProjectSettings.globalize_path("user://basemap_check_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_absolute(folder)
	var source := Image.create(37, 23, false, Image.FORMAT_RGBA8)
	source.fill(Color(0.2, 0.4, 0.6, 0.5))
	_verify_image(folder.path_join("standard.png"), source.save_png_to_buffer(), "png", source.get_size())
	var renamed := _verify_image(folder.path_join("png-content.jpg"), source.save_png_to_buffer(), "png", source.get_size())
	_check(renamed.ok and absf(renamed.image.get_pixel(10, 10).a - 0.5) < 0.01, "PNG alpha survives decoding with an incorrect extension")
	_verify_image(folder.path_join("jpeg-content.png"), source.save_jpg_to_buffer(), "jpeg", source.get_size())
	_verify_image(folder.path_join("webp-content.png"), source.save_webp_to_buffer(), "webp", source.get_size())
	var palette := _verify_image(folder.path_join("indexed.png"), Marshalls.base64_to_raw(PALETTE_PNG), "png", Vector2i(2, 1))
	_check(palette.ok and palette.image.get_pixel(0, 0).a == 0 and palette.image.get_pixel(1, 0).a == 1, "Indexed PNG palette transparency survives")
	var gray := _verify_image(folder.path_join("grayscale-16bit.png"), Marshalls.base64_to_raw(GRAY16_PNG), "png", Vector2i(2, 1))
	_check(gray.ok and gray.image.get_pixel(0, 0).r == 0 and gray.image.get_pixel(1, 0).r == 1, "16-bit grayscale PNG decodes its black/white values")
	_check(not BasemapLoader.load_image(folder.path_join("missing.png")).ok, "Missing file returns a useful error")
	var empty_path := folder.path_join("empty.png")
	_write(empty_path, PackedByteArray())
	_check(not BasemapLoader.load_image(empty_path).ok, "Empty file returns an error")
	var invalid_path := folder.path_join("invalid.png")
	_write(invalid_path, "not an image".to_utf8_buffer())
	_check(not BasemapLoader.load_image(invalid_path).ok, "Non-image bytes cannot create a map")
	if OS.get_name() == "macOS":
		var avif := folder.path_join("真实底图 with spaces.avif")
		var output: Array = []
		var code := OS.execute("/usr/bin/sips", PackedStringArray(["-s", "format", "avif", folder.path_join("standard.png"), "--out", avif]), output, true)
		_check(code == 0 and FileAccess.file_exists(avif), "System produces an AVIF compatibility fixture")
		if code == 0 and FileAccess.file_exists(avif):
			var avif_bytes := FileAccess.get_file_as_bytes(avif)
			var result := _verify_image(folder.path_join("AVIF 改名 with spaces.png"), avif_bytes, "avif", source.get_size())
			_check(result.ok and result.system_decoder, "Mislabeled AVIF is decoded through macOS without modifying it")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			var path := argument.trim_prefix("--image=")
			var before := FileAccess.get_file_as_bytes(path)
			var result := BasemapLoader.load_image(path)
			_check(result.ok, "Caller-supplied image decodes")
			_check(FileAccess.get_file_as_bytes(path) == before, "Caller-supplied image remains byte-for-byte unchanged")
			if result.ok:
				print("Caller image: ", result.source_format, " · ", result.image.get_size(), " · system decoder: ", result.system_decoder)
	var temporary_files: Array[String] = []
	for file in DirAccess.get_files_at("user://"):
		if file.begins_with("basemap_decode_%d_" % OS.get_process_id()):
			temporary_files.append(file)
	_check(temporary_files.is_empty(), "System decoder cleans up converted temporary files")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Basemap loader verification: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
