class_name BasemapCache extends RefCounted

var _textures: Dictionary = {}

func texture(doc: SceneDocument) -> Texture2D:
	var node := doc.node("image")
	if not _textures.has(node.props.path): return null
	var cached: Texture2D = _textures[node.props.path]
	return cached if cached.get_width() == node.props.size.x and cached.get_height() == node.props.size.y else null

func load(root: String, doc: SceneDocument) -> Diagnostic:
	var node := doc.node("image")
	var relative: String = node.props.path
	var path := ProjectPaths.resolve(root, relative)
	if path.is_empty(): return _asset_issue(doc, "UNSAFE_PATH", TextMessage.make("Unsafe basemap asset path."), root.path_join(relative))
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return _asset_issue(doc, "ASSET_MISSING", TextMessage.make("Cannot read basemap asset."), path)
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if hash.finish().hex_encode() != relative.get_file().get_basename():
		return _asset_issue(doc, "ASSET_HASH", TextMessage.make("Basemap content does not match the filename hash."), path)
	var decoded := BasemapLoader.load_image(path)
	if not decoded.ok: return _asset_issue(doc, "IMAGE_DECODE", decoded.error, path)
	var image: Image = decoded.image
	put(relative, image)
	if image.get_size() != node.props.size:
		return _issue(doc, "IMAGE_SIZE", TextMessage.make("Basemap dimensions do not match the scene declaration."), path, "properties.size")
	return null

func put(path: String, image: Image) -> void:
	_textures[path] = ImageTexture.create_from_image(image)

func clear() -> void:
	_textures.clear()

func _issue(doc: SceneDocument, code: String, message: Variant, file: String, field := "properties.path") -> Diagnostic:
	var issue := Diagnostic.create(code, message, "image", field)
	issue.scene_uid = doc.uid
	issue.file = file
	return issue

func _asset_issue(doc: SceneDocument, code: String, message: Variant, file: String) -> Diagnostic:
	_textures.erase(doc.node("image").props.path)
	return _issue(doc, code, message, file)
