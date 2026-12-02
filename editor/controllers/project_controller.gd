class_name ProjectController extends Node

var _context: EditorContext
var _fingerprint := ""
var _manifest_ok := false
var _reported_fingerprint := ""

func setup(context: EditorContext) -> void:
	_context = context

func open(root: String) -> void:
	_context.diagnostics.clear_prefix("")
	_context.basemaps.clear()
	var project := ProjectStorage.load_project(root)
	_fingerprint = project.fingerprint
	_reported_fingerprint = ""
	_manifest_ok = project.manifest_ok
	_context.diagnostics.set_channel("project", project.diagnostics)
	var sessions: Array[DocumentSession] = []
	for scene in project.scenes:
		var session := DocumentSession.new()
		session.uid = scene.uid
		session.document = scene.document
		session.manifest_name = scene.name
		session.files = scene.files.duplicate()
		session.disk_texts = scene.texts.duplicate()
		session.analysis.load_settings(scene.analysis)
		session.saved_analysis = scene.analysis.duplicate(true)
		_context.diagnostics.set_channel("analysis:" + session.uid, scene.analysis_diagnostics)
		var issues := scene.diagnostics.duplicate()
		if not session.is_broken():
			session.saved_state = session.history.state_id() if scene.warnings.is_empty() else -1
			var asset_error := _context.basemaps.load(root, session.document)
			if asset_error != null: issues.append(asset_error)
		_context.diagnostics.set_channel("scene:" + session.uid, issues)
		_context.diagnostics.set_channel("load:" + session.uid, scene.warnings)
		sessions.append(session)
	_context.open_project(root, sessions, project.current_scene)
	_context.log_message.emit(UiText.t("Project opened - ") + root, &"info")

func save() -> bool:
	_context.commit_pending_requested.emit()
	if not _manifest_ok:
		_context.notice.emit(UiText.t("The project manifest is damaged. Reload a valid manifest before saving."))
		_context.output_requested.emit()
		return false
	for session in _context.documents:
		var errors := _context.apply_drafts(session)
		if not errors.is_empty():
			_context.notice.emit(UiText.render(errors[0].text))
			_context.output_requested.emit()
			return false
	for session in _context.documents:
		if session.is_broken():
			_context.notice.emit(UiText.t("A scene is damaged. Repair it before saving the project."))
			_context.output_requested.emit()
			return false
	var scenes: Array[SceneSnapshot] = []
	for session in _context.documents:
		var scene := SceneSnapshot.new()
		scene.uid = session.uid
		scene.document = session.document
		scene.files = session.files
		scene.texts = session.disk_texts
		scene.analysis = session.analysis.settings()
		scenes.append(scene)
	var current := "" if _context.active == null else _context.active.uid
	var result := ProjectStorage.save_project(_context.project_root, scenes, current, _fingerprint)
	if not result.ok:
		_failure(result.diagnostics)
		return false
	_fingerprint = result.fingerprint
	_reported_fingerprint = ""
	_context.mark_saved(result)
	_context.log_message.emit(UiText.t("Project saved"), &"info")
	_context.notice.emit(UiText.t("Project saved"))
	return true

func revert() -> void:
	open(_context.project_root)

func check_external_changes() -> void:
	if _context.project_root.is_empty(): return
	var current_fingerprint := ProjectStorage.fingerprint(_context.project_root)
	if current_fingerprint == _fingerprint: return
	_context.commit_pending_requested.emit()
	if not _context.is_project_dirty():
		revert()
		return
	if current_fingerprint == _reported_fingerprint: return
	_reported_fingerprint = current_fingerprint
	var disk := ProjectStorage.load_project(_context.project_root)
	var previous := {}
	for session in _context.documents: previous[session.uid] = session
	var errors: Array[Diagnostic] = []
	for scene in disk.scenes:
		if not previous.has(scene.uid):
			for id in scene.texts: errors.append(_external(scene.uid, id, scene.files[id]))
			continue
		var session: DocumentSession = previous[scene.uid]
		if scene.analysis != session.saved_analysis or not scene.analysis_diagnostics.is_empty():
			var issue := _external(scene.uid, "", ProjectStorage.MANIFEST)
			issue.field = "scenes[%d].analysis" % disk.scenes.find(scene)
			errors.append(issue)
		var ids := session.disk_texts.keys()
		for id in scene.texts:
			if not id in ids: ids.append(id)
		for id in ids:
			if not session.disk_texts.has(id) or not scene.texts.has(id) or session.disk_texts[id] != scene.texts[id]:
				errors.append(_external(scene.uid, id, scene.files[id] if scene.files.has(id) else session.files[id]))
		previous.erase(scene.uid)
	for session: DocumentSession in previous.values():
		for id in session.disk_texts: errors.append(_external(session.uid, id, session.files[id]))
	if errors.is_empty(): errors.append(_external("", "", ProjectStorage.MANIFEST))
	_failure(errors)

func create_map(draft: SceneDocument, source_path: String) -> bool:
	if not _context.can_edit():
		_context.locked_error()
		return false
	var asset := ProjectStorage.import_asset(_context.project_root, source_path)
	if not asset.ok:
		_context.log_message.emit(UiText.render(asset.diagnostics[0].text), &"error")
		_context.notice.emit(UiText.render(asset.diagnostics[0].text))
		return false
	var names := PackedStringArray()
	for session in _context.documents: names.append(session.display_name())
	var name := draft.display_name()
	var suffix := 2
	while name in names:
		name = "%s (%d)" % [draft.display_name(), suffix]
		suffix += 1
	var tx := SceneTransaction.new(draft, UiText.t("Create map"))
	tx.set_value("image", "path", asset.relative_path)
	SceneOps.rename(tx, "map", name)
	var errors := tx.validate()
	if not errors.is_empty():
		_failure(errors)
		return false
	var change := tx.commit()
	if change != null: change.apply(draft)
	_context.basemaps.put(asset.relative_path, asset.image)
	var session := DocumentSession.new()
	session.uid = draft.uid
	session.document = draft
	session.manifest_name = name
	_context.add_document(session)
	_context.log_message.emit(UiText.t("Map created - ") + name, &"info")
	return true

## Form boundary: validate before allocating pixels or importing an asset.
func create_black_map(columns: Variant, rows: Variant, cell_m: Variant) -> String:
	if not columns is int or columns < 1 or columns > 10000:
		return "Columns must be an integer from 1 to 10000."
	if not rows is int or rows < 1 or rows > 10000:
		return "Rows must be an integer from 1 to 10000."
	if columns * rows > 10000: return "The grid must contain at most 10000 cells."
	if (not cell_m is int and not cell_m is float) or not is_finite(float(cell_m)) or cell_m <= 0:
		return "Cell size must be a finite number greater than 0."
	var pixels_per_cell := mini(32, 16384 / maxi(columns, rows))
	var image_size := Vector2i(columns, rows) * pixels_per_cell
	var draft := SceneDocument.create("Black map", NodeTypes.spec(&"Basemap", "path").default,
		image_size, Vector2.ZERO, Vector2(image_size.x, 0), columns * float(cell_m), float(cell_m), columns, rows)
	var tx := SceneTransaction.new(draft, "Create black map")
	tx.set_value("image", "real_length_m", columns * float(cell_m))
	tx.set_value("grid", "cell_m", float(cell_m))
	var errors := tx.validate()
	if not errors.is_empty(): return errors[0].message
	if not _context.can_edit(): return "Map creation is unavailable in the current mode."
	var image := Image.create_empty(image_size.x, image_size.y, false, Image.FORMAT_RGB8)
	image.fill(Color.BLACK)
	var temporary := "user://black_basemap_%d_%d.png" % [OS.get_process_id(), Time.get_ticks_usec()]
	var saved := image.save_png(temporary)
	if saved != OK:
		DirAccess.remove_absolute(temporary)
		return "Cannot write the temporary black basemap: %s" % error_string(saved)
	var created := create_map(draft, ProjectSettings.globalize_path(temporary))
	DirAccess.remove_absolute(temporary)
	return "" if created else "Cannot create the black map. See Output for details."

func delete_map(session: DocumentSession) -> void:
	_context.remove_document(session)

func export_scene(session: DocumentSession, path: String) -> bool:
	_context.commit_pending_requested.emit()
	if not session.drafts.is_empty():
		var errors := _context.apply_drafts(session)
		if not errors.is_empty():
			_context.notice.emit(UiText.render(errors[0].text))
			_context.output_requested.emit()
			return false
	var message := SceneExport.save(session.document, path)
	if not message.is_empty():
		_context.log_message.emit(message, &"error")
		_context.notice.emit(message)
		return false
	_context.log_message.emit(UiText.t("Scene exported - ") + path, &"info")
	return true

func _external(uid: String, id: String, relative: String) -> Diagnostic:
	var issue := Diagnostic.create("EXTERNAL_CHANGE", TextMessage.make("Project files changed externally. Reload before saving."), id)
	issue.scene_uid = uid
	issue.file = _context.project_root.path_join(relative)
	return issue

func _failure(errors: Array[Diagnostic]) -> void:
	_context.diagnostics.set_channel("project", errors)
	_context.log_message.emit(UiText.render(errors[0].text), &"error")
	_context.notice.emit(UiText.render(errors[0].text))
	_context.output_requested.emit()
