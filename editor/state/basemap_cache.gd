class_name BasemapCache extends RefCounted

var _textures: Dictionary = {}

func texture(path: String) -> Texture2D:
	return _textures[path] if _textures.has(path) else null

func load(root: String, doc: SceneDocument) -> Diagnostic:
	var node := doc.node("image")
	var relative: String = node.props.path
	_textures.erase(relative)
	var path := ProjectPaths.resolve(root, relative)
	if path.is_empty(): return _issue(doc, "UNSAFE_PATH", "底图资产路径不安全。", root.path_join(relative))
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return _issue(doc, "ASSET_MISSING", "无法读取底图资产。", path)
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if hash.finish().hex_encode() != relative.get_file().get_basename():
		return _issue(doc, "ASSET_HASH", "底图内容与文件名中的哈希不符。", path)
	var decoded := BasemapLoader.load_image(path)
	if not decoded.ok: return _issue(doc, "IMAGE_DECODE", decoded.error, path)
	var image: Image = decoded.image
	if image.get_size() != node.props.size:
		return _issue(doc, "IMAGE_SIZE", "底图实际尺寸与场景声明的尺寸不符。", path, "properties.size")
	put(relative, image)
	return null

func put(path: String, image: Image) -> void:
	_textures[path] = ImageTexture.create_from_image(image)

func clear() -> void:
	_textures.clear()

func _issue(doc: SceneDocument, code: String, message: String, file: String, field := "properties.path") -> Diagnostic:
	var issue := Diagnostic.create(code, message, "image", field)
	issue.scene_uid = doc.uid
	issue.file = file
	return issue
