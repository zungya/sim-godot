extends VerifySuite

var _project: String
var _asset: AssetImportResult

func _session(name := "状态测试") -> DocumentSession:
	var session := DocumentSession.new()
	session.document = SceneDocument.create(name, _asset.relative_path, _asset.image.get_size(), Vector2.ZERO, Vector2(16, 0), 8.0, 2.0, 8, 6)
	session.uid = session.document.uid
	session.manifest_name = name
	return session

func _sources(doc: SceneDocument) -> Dictionary:
	var texts := {}
	for id in doc.ids(): texts[id] = NodeCodec.text(doc.node(id))
	return texts

func _context(sessions: Array[DocumentSession], current := "") -> EditorContext:
	var context := EditorContext.new()
	root.add_child(context)
	context.open_project(_project, sessions, current if not current.is_empty() else sessions[0].uid)
	return context

func _counts(context: EditorContext) -> Dictionary:
	var counts := {"edit": 0, "list": 0, "reject": 0, "notice": 0, "selection": 0, "replace": 0, "order": [], "reverted": [], "sessions": []}
	context.document_edited.connect(func(session: DocumentSession, _edit: SceneEdit, reverted: bool):
		counts.edit += 1
		counts.order.append("edit")
		counts.reverted.append(reverted)
		counts.sessions.append(session))
	context.documents_changed.connect(func():
		counts.list += 1
		counts.order.append("list"))
	context.edit_rejected.connect(func(_items: Array[Diagnostic]): counts.reject += 1)
	context.notice.connect(func(_message: String): counts.notice += 1)
	context.selection_changed.connect(func(_id: String): counts.selection += 1)
	context.document_replaced.connect(func(_session: DocumentSession): counts.replace += 1)
	return counts

func _save(context: EditorContext) -> void:
	var scenes: Array[SceneSnapshot] = []
	for session in context.documents:
		var scene := SceneSnapshot.new()
		scene.uid = session.uid
		scene.document = session.document
		scene.files = session.files
		scene.texts = session.disk_texts
		scenes.append(scene)
	var saved := ProjectStorage.save_project(_project, scenes, context.active.uid, ProjectStorage.fingerprint(_project))
	check(saved.ok, "State save fixture commits a real project")
	if saved.ok: context.mark_saved(saved)

func _has(items: Array[Diagnostic], code: String, id := "") -> bool:
	for item in items:
		if item.code == code and (id.is_empty() or item.node_id == id): return true
	return false

func _draft(session: DocumentSession, id: String, value: Dictionary) -> void:
	var canonical: String = session.disk_texts[id] if session.is_broken() else NodeCodec.text(session.document.node(id))
	session.drafts.set_text(id, JSON.stringify(value, "\t", false, true) + "\n", canonical)

func _write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _edits() -> void:
	var session := _session()
	check(session.is_dirty() and not session.is_broken(), "New document starts unsaved")
	var other := _session("后台文档")
	var context := _context([session, other], session.uid)
	check(not context.is_project_dirty() and context.active == session, "Opening records document save points and scene order")
	check(context.selected_id() == "map" and context.selected_node() == session.document.node("map"), "Selection resolves from the active session")
	var counts := _counts(context)
	var before := session.document.node("map")
	var state := session.history.state_id()
	var errors := context.edit("无变化", func(tx: SceneTransaction): tx.set_value("map", "name", before.props.name))
	check(errors.is_empty() and counts.edit == 0 and counts.list == 0 and counts.reject == 0 and counts.notice == 0 and counts.selection == 0, "No-op emits no editor signals")
	check(session.document.node("map") == before and session.history.state_id() == state, "No-op retains node identity and history")
	errors = context.edit("非法网格", func(tx: SceneTransaction):
		tx.set_value("map", "name", "不能部分应用")
		tx.set_value("grid", "columns", 10000)
		tx.set_value("grid", "rows", 2))
	check(_has(errors, "GRID_LIMIT") and counts.reject == 1 and counts.notice == 1 and counts.edit == 0 and counts.list == 0, "Rejected transaction emits rejection and first notice exactly once")
	check(session.document.node("map") == before and session.history.state_id() == state and not context.is_project_dirty(), "Rejected transaction preserves model, save point and history")
	errors = context.edit("改名", func(tx: SceneTransaction): SceneOps.rename(tx, "map", "已编辑"))
	check(errors.is_empty() and counts.edit == 1 and counts.list == 1 and counts.order == ["edit", "list"], "Committed edit emits each signal once, in order")
	check(session.display_name() == "已编辑" and session.is_dirty() and context.is_project_dirty(), "Session name and dirty state follow the model")
	_save(context)
	var saved_id := session.saved_state
	check(not context.is_project_dirty() and session.disk_texts.map == session.source_text("map") and not session.files.is_empty(), "Successful save updates canonical disk texts, paths and history save point")
	context.edit("保存后编辑", func(tx: SceneTransaction): SceneOps.rename(tx, "map", "再次编辑"))
	context.undo()
	check(not session.is_dirty() and session.history.state_id() == saved_id, "Undo to the save point clears dirty")
	context.undo()
	check(session.is_dirty() and session.document.node("map") == before, "Undo before save point restores original node and is dirty")
	context.edit("分叉", func(tx: SceneTransaction): SceneOps.rename(tx, "map", "撤销后新编辑"))
	check(session.history.state_id() > saved_id and not session.history.can_redo() and session.is_dirty(), "Branch edit gets a new state id even at the saved stack depth")
	context.edit_in(other, "后台改名", func(tx: SceneTransaction): SceneOps.rename(tx, "map", "后台已改"))
	check(context.active == session and counts.sessions.back() == other and other.is_dirty(), "Explicit document edit does not switch the active session")
	context.edit("添加", func(tx: SceneTransaction): SceneOps.add_node(tx, "staticEntity", &"terrain"))
	context.select("terrain")
	check(context.selected_node().id == "terrain", "New node can become the selection")
	var edits: int = counts.edit
	var lists: int = counts.list
	context.undo()
	check(not session.document.has("terrain") and context.selected_id() == "map" and counts.reverted.back(), "Undo creation falls back to map")
	check(counts.edit == edits + 1 and counts.list == lists + 1, "Undo emits one edit and one list signal")
	context.redo()
	check(session.document.has("terrain") and context.selected_id() == "map" and not counts.reverted.back(), "Redo reapplies the same edit without reviving removed selection")
	context.activate(other)
	context.select("grid")
	other.view = {"zoom": 2.5}
	context.activate(session)
	context.activate(other)
	check(context.selected_id() == "grid" and other.view.zoom == 2.5, "Selections and view snapshots belong to each session")
	var tools := [0]
	context.tool_changed.connect(func(_tool: StringName): tools[0] += 1)
	context.set_tool(&"paint")
	context.set_tool(&"paint")
	check(context.tool == &"paint" and tools[0] == 1, "Tool transition emits only on change")
	_save(context)
	context.move_document(other, 0)
	check(context.is_project_dirty() and not other.is_dirty() and not session.is_dirty(), "Changing only scene order dirties the project")
	context.move_document(other, 1)
	check(not context.is_project_dirty(), "Restoring the saved scene order clears project dirty")
	var issue := Diagnostic.create("TEST", "删除文档诊断", "grid")
	issue.scene_uid = other.uid
	context.diagnostics.set_channel("scene:" + other.uid, [issue])
	context.diagnostics.set_channel("draft:" + other.uid, [issue])
	context.remove_document(other)
	check(context.is_project_dirty() and context.active == session and context.diagnostics.for_scene(other.uid).is_empty(), "Deleting a document dirties project, switches active and clears its channels")
	var fresh := _session("新增")
	context.add_document(fresh)
	check(context.active == fresh and fresh.is_dirty() and context.is_project_dirty(), "Adding an unsaved session activates it and dirties project")
	context.basemaps.put(_asset.relative_path, _asset.image)
	context.close_project()
	check(context.documents.is_empty() and context.active == null and context.selected_id().is_empty() and context.selected_node() == null and context.project_root.is_empty() and not context.is_project_dirty(), "Closing resets project state and selection")
	check(context.diagnostics.all().is_empty() and context.basemaps.texture(_asset.relative_path) == null and context.tool == &"select", "Closing clears diagnostics, cache and tool")
	context.open_project(_project, [], "")
	check(context.active == null and not context.is_project_dirty(), "An empty project has no active document and is clean")
	context.undo()
	context.redo()
	context.free()

func _history() -> void:
	var session := _session()
	session.saved_state = 0
	var history := session.history
	var last := 0
	for index in CommandHistory.LIMIT + 5:
		var tx := SceneTransaction.new(session.document, "Edit %d" % index)
		tx.set_value("map", "name", "History %d" % index)
		var edit := tx.commit()
		history.push(edit)
		edit.apply(session.document)
		check(history.state_id() > last, "Every pushed edit has a distinct increasing state id")
		last = history.state_id()
	var undone := 0
	while history.can_undo():
		history.undo(session.document)
		undone += 1
	check(undone == CommandHistory.LIMIT and session.document.display_name() == "History 4", "History discards oldest edits and retains exactly 200 undo steps")
	check(history.state_id() == 5 and session.is_dirty(), "Pruned history cannot report the discarded initial save state")
	check(history.undo(session.document) == null, "Undo at retained boundary is a no-op")
	while history.can_redo(): history.redo(session.document)
	check(history.state_id() == last and session.document.display_name() == "History 204", "Redo retains original edit state ids")
	check(history.redo(session.document) == null, "Redo on empty stack is a no-op")
	history.clear()
	check(history.state_id() == 0 and not history.can_undo() and not history.can_redo(), "Clear resets stacks and current boundary")
	var tx := SceneTransaction.new(session.document, "After clear")
	tx.set_value("map", "name", "After clear")
	history.push(tx.commit())
	check(history.state_id() > last, "Clear never reuses previously issued edit ids")

func _drafts() -> void:
	var drafts := SourceDrafts.new()
	drafts.set_text("map", "base", "base")
	check(drafts.is_empty(), "Canonical source has no draft")
	drafts.set_text("map", "first", "base")
	drafts.set_text("map", "second", "new canonical")
	check(drafts.text("map") == "second" and drafts.base("map") == "base" and drafts.ids() == PackedStringArray(["map"]), "Updating a draft retains its first base")
	drafts.set_text("map", "new canonical", "new canonical")
	check(drafts.is_empty(), "Returning to current canonical removes the draft")
	drafts.set_text("map", "third", "new canonical")
	check(drafts.base("map") == "new canonical", "New draft records a fresh base after discard")
	drafts.clear()
	check(drafts.is_empty(), "Draft clear removes texts and bases")
	var session := _session()
	var context := _context([session])
	context.edit("两个地形", func(tx: SceneTransaction):
		SceneOps.add_node(tx, "staticEntity", &"terrain")
		SceneOps.add_node(tx, "staticEntity", &"terrain"))
	_save(context)
	var counts := _counts(context)
	var state := session.history.state_id()
	var original := _sources(session.document)
	var first := NodeCodec.encode(session.document.node("terrain"))
	var second := NodeCodec.encode(session.document.node("terrain_2"))
	first.properties.name = "terrain (2)"
	second.properties.name = "联合新名"
	_draft(session, "terrain", first)
	_draft(session, "terrain_2", second)
	check(context.validate_drafts(session).is_empty() and _sources(session.document) == original and session.history.state_id() == state, "Coupled renames validate together without changing document or history")
	check(session.is_dirty() and session.source_text("terrain") == session.drafts.text("terrain"), "Source text prioritizes draft and drafts dirty the session")
	first.properties.name = "重复新名"
	second.properties.name = "重复新名"
	_draft(session, "terrain", first)
	_draft(session, "terrain_2", second)
	var errors := context.apply_drafts(session)
	check(_has(errors, "DUPLICATE_NAME", "terrain") and _has(errors, "DUPLICATE_NAME", "terrain_2"), "Cross-node failures are assigned to each affected draft")
	check(_sources(session.document) == original and session.history.state_id() == state and session.drafts.ids().size() == 2 and counts.edit == 0 and counts.list == 0, "Failed multi-draft application applies nothing and preserves both drafts")
	for issue in errors:
		check(issue.scene_uid == session.uid and issue.file == _project.path_join(session.files[issue.node_id]) and issue.line > 1 and issue.field == "properties.name", "Draft diagnostics include bound scene, node, file and property line")
	first.properties.name = "terrain (2)"
	second.properties.name = "联合新名"
	_draft(session, "terrain", first)
	_draft(session, "terrain_2", second)
	check(context.apply_drafts(session).is_empty() and session.drafts.is_empty() and context.diagnostics.for_scene(session.uid).is_empty(), "Successful application clears drafts and draft diagnostics")
	check(counts.edit == 1 and counts.list == 1 and session.document.node("terrain").props.name == "terrain (2)" and session.document.node("terrain_2").props.name == "联合新名", "All drafts commit as one edit and signal pair")
	context.undo()
	check(_sources(session.document) == original and session.history.state_id() == state and not session.is_dirty(), "One undo restores every text-applied node to its saved state")
	context.redo()
	check(session.document.node("terrain_2").props.name == "联合新名", "Text application is redoable")
	var formatting_state := session.history.state_id()
	var formatting_edits: int = counts.edit
	session.drafts.set_text("map", session.source_text("map") + "\n", session.source_text("map"))
	check(context.apply_drafts(session).is_empty() and session.drafts.is_empty() and session.history.state_id() == formatting_state and counts.edit == formatting_edits, "Formatting-only application clears draft without adding a history entry")
	_save(context)
	for field in ["id", "type", "parent"]:
		var value := NodeCodec.encode(session.document.node("terrain"))
		if field == "id": value.id = "terrain_2"
		elif field == "type": value = NodeCodec.encode(NodeTypes.new_node(&"entrance", "terrain", "staticEntity"))
		else: value.parent = "dynamicEntity"
		_draft(session, "terrain", value)
		var before := _sources(session.document)
		state = session.history.state_id()
		errors = context.apply_drafts(session)
		check(_has(errors, "IMMUTABLE_IDENTITY", "terrain") and _sources(session.document) == before and session.history.state_id() == state, "Bound draft rejects identity change including id of another existing same-type node: " + field)
		session.drafts.clear()
		context.validate_drafts(session)
	var value := NodeCodec.encode(session.document.node("terrain"))
	value.properties.name = "未应用草稿"
	_draft(session, "terrain", value)
	var base := session.drafts.base("terrain")
	var validations := [0]
	context.diagnostics.changed.connect(func(): validations[0] += 1)
	context.edit("画布修改", func(tx: SceneTransaction):
		SceneOps.rename(tx, "terrain", "Inspector 修改")
		SceneOps.rename(tx, "terrain_2", "同时修改"))
	check(validations[0] == 1 and _has(context.diagnostics.for_scene(session.uid), "SOURCE_CONFLICT", "terrain"), "Editing draft-bearing nodes performs one conflict validation")
	check(session.drafts.base("terrain") == base and session.source_text("terrain").contains("未应用草稿"), "Conflict keeps draft text and its original base")
	var modified := _sources(session.document)
	state = session.history.state_id()
	check(_has(context.apply_drafts(session), "SOURCE_CONFLICT") and _sources(session.document) == modified and session.history.state_id() == state, "Conflicted draft cannot overwrite later model edits")
	context.undo()
	check(not _has(context.diagnostics.for_scene(session.uid), "SOURCE_CONFLICT"), "Undo restoring the base automatically clears conflict")
	context.redo()
	check(_has(context.diagnostics.for_scene(session.uid), "SOURCE_CONFLICT"), "Redo of model edit restores conflict")
	session.drafts.remove("terrain")
	context.validate_drafts(session)
	check(context.diagnostics.for_scene(session.uid).is_empty(), "Discard and validation clear conflict")
	session.drafts.set_text("map", "{\n  broken\n}", NodeCodec.text(session.document.node("map")))
	value = NodeCodec.encode(session.document.node("grid"))
	value.properties.columns = 0
	_draft(session, "grid", value)
	errors = context.validate_drafts(session)
	check(_has(errors, "JSON_SYNTAX", "map") and _has(errors, "PROPERTY_RANGE", "grid"), "All independent parse errors are retained with their bound ids")
	for issue in errors:
		if issue.code == "JSON_SYNTAX": check(issue.line == 2, "Syntax diagnostic preserves the parser's exact line")
	session.drafts.clear()
	context.validate_drafts(session)
	value = NodeCodec.encode(session.document.node("terrain"))
	value.properties.name = "删除前的草稿"
	_draft(session, "terrain", value)
	context.edit("删除带草稿的节点", func(tx: SceneTransaction): tx.remove_node("terrain"))
	check(_has(context.diagnostics.for_scene(session.uid), "SOURCE_CONFLICT", "terrain"), "Deleting a draft-bearing node preserves the draft as a conflict")
	context.undo()
	check(not _has(context.diagnostics.for_scene(session.uid), "SOURCE_CONFLICT"), "Undo deletion restores the base without losing the draft")
	context.free()

func _repair() -> void:
	var healthy := _session("修复后的名称")
	var session := DocumentSession.new()
	session.uid = healthy.uid
	session.manifest_name = "损坏清单名称"
	session.disk_texts = _sources(healthy.document)
	for id in session.disk_texts: session.files[id] = "scenes/%s/disk/%s.simnode.json" % [session.uid, id]
	var correct_grid: String = session.disk_texts.grid
	var correct_map: String = session.disk_texts.map
	session.disk_texts.grid = "{ damaged grid\n"
	session.disk_texts.map = "{ damaged map\n"
	var disk := session.disk_texts.duplicate()
	var context := _context([session])
	check(session.is_broken() and not session.is_dirty() and session.display_name() == "损坏清单名称" and context.selected_node() == null, "Broken session keeps only original disk source and manifest name, without a substitute model")
	check(session.source_text("grid") == disk.grid, "Broken source falls back to disk text")
	session.drafts.set_text("grid", correct_grid, disk.grid)
	var draft_before := session.drafts.text("grid")
	var counts := _counts(context)
	var errors := context.apply_drafts(session)
	check(_has(errors, "JSON_SYNTAX", "map") and session.document == null and session.disk_texts == disk and session.drafts.text("grid") == draft_before and counts.replace == 0, "Failed repair retains complete disk texts and every draft")
	check(_has(context.diagnostics.for_scene(session.uid), "JSON_SYNTAX", "map"), "Failed repair diagnostics live in the scene channel")
	context.validate_drafts(session)
	check(context.diagnostics.for_scene(session.uid).size() == 1, "Broken validation and application share the scene channel without duplicating diagnostics")
	session.drafts.set_text("map", correct_map, disk.map)
	check(context.validate_drafts(session).is_empty() and session.document == null, "Broken validation rehearses the whole text package")
	check(context.apply_drafts(session).is_empty() and session.document != null and counts.replace == 1 and counts.edit == 0 and counts.list == 1, "Successful repair replaces the entire document and emits replacement once")
	check(session.saved_state == -1 and session.history.state_id() == 0 and not session.history.can_undo() and session.is_dirty() and session.drafts.is_empty(), "Repair has no undo history, is unsaved and clears drafts")
	check(session.disk_texts == disk and session.display_name() == "修复后的名称" and context.diagnostics.for_scene(session.uid).is_empty(), "Repair retains disk baseline, uses model name and clears decoding channels")
	check(context.basemaps.texture(_asset.relative_path) != null, "Repair loads basemap through the state cache")
	_save(context)
	check(not context.is_project_dirty() and session.disk_texts == _sources(session.document), "Saving repair replaces the broken disk baseline with canonical texts")
	context.close_project()
	var without_asset := DocumentSession.new()
	without_asset.uid = session.uid
	without_asset.disk_texts = _sources(session.document)
	without_asset.disk_texts.grid = "{ damaged grid"
	without_asset.drafts.set_text("grid", correct_grid, without_asset.disk_texts.grid)
	context.open_project(temp_dir("state_repair_missing_asset"), [without_asset], without_asset.uid)
	check(context.apply_drafts(without_asset).is_empty() and not without_asset.is_broken() and _has(context.diagnostics.for_scene(without_asset.uid), "ASSET_MISSING", "image"), "Repair can succeed as a normal document while basemap failure remains a scene diagnostic")
	context.free()

func _diagnostics() -> void:
	var store := DiagnosticStore.new()
	var notifications := [0]
	store.changed.connect(func(): notifications[0] += 1)
	var project := Diagnostic.create("PROJECT", "项目错误")
	var a := Diagnostic.create("A", "场景错误", "map")
	a.scene_uid = "a"
	var b := Diagnostic.create("B", "草稿错误", "grid")
	b.scene_uid = "b"
	var items: Array[Diagnostic] = [a]
	store.set_channel("project", [project])
	store.set_channel("scene:a", items)
	items.clear()
	store.set_channel("draft:b", [b])
	store.set_channel("draft:a", [a])
	check(notifications[0] == 4 and store.all().size() == 4, "Each channel operation emits once and owns its array")
	check(store.for_scene("a").size() == 2 and store.for_node("b", "grid") == [b] and store.for_node("a", "grid").is_empty(), "Diagnostic queries respect both scene and node")
	store.set_channel("scene:a", [b])
	check(notifications[0] == 5 and store.for_scene("a").size() == 1, "Setting a channel replaces rather than appends")
	store.set_channel("scene:a", [])
	check(notifications[0] == 6 and store.all().size() == 3, "Empty items remove a channel")
	store.clear_prefix("draft:")
	check(notifications[0] == 7 and store.all() == [project], "Prefix clear removes several channels with one notification")
	store.clear_prefix("")
	check(notifications[0] == 8 and store.all().is_empty(), "Empty prefix clears all diagnostics once")

func _basemaps() -> void:
	var cache := BasemapCache.new()
	var doc := _session().document
	check(cache.texture(_asset.relative_path) == null, "Unavailable texture returns null")
	check(cache.load(_project, doc) == null and cache.texture(_asset.relative_path).get_size() == Vector2(32, 24), "Valid content-addressed asset loads its texture")
	var path := _project.path_join(_asset.relative_path)
	var bytes := FileAccess.get_file_as_bytes(path)
	_write(path, "modified".to_utf8_buffer())
	var issue := cache.load(_project, doc)
	check(issue.code == "ASSET_HASH" and issue.scene_uid == doc.uid and issue.node_id == "image" and issue.file == path and issue.field == "properties.path" and cache.texture(_asset.relative_path) == null, "Hash mismatch rejects asset with a located diagnostic and clears stale texture")
	_write(path, bytes)
	var image := doc.node("image").clone()
	image.props.size = Vector2i(64, 48)
	issue = cache.load(_project, doc.overlay({"image": image}, []))
	check(issue.code == "IMAGE_SIZE" and issue.field == "properties.size", "Decoded size must match model declaration")
	var junk := "this is not an image".to_utf8_buffer()
	var relative := "assets/" + "this is not an image".sha256_text() + ".png"
	_write(_project.path_join(relative), junk)
	image = doc.node("image").clone()
	image.props.path = relative
	issue = cache.load(_project, doc.overlay({"image": image}, []))
	check(issue.code == "IMAGE_DECODE", "Correct hash with undecodable bytes returns IMAGE_DECODE")
	DirAccess.remove_absolute(path)
	check(cache.load(_project, doc).code == "ASSET_MISSING", "Missing asset is an IO diagnostic")
	_write(path, bytes)
	cache.put(_asset.relative_path, _asset.image)
	check(cache.texture(_asset.relative_path) != null, "Imported image can be cached without re-reading disk")
	cache.clear()
	check(cache.texture(_asset.relative_path) == null, "Cache clear releases every texture")
	if OS.get_name() in ["macOS", "Linux"]:
		var unsafe := temp_dir("state_unsafe_asset")
		var output: Array = []
		check(OS.execute("/bin/ln", ["-s", _project.path_join("assets"), unsafe.path_join("assets")], output, true) == 0, "Create temporary linked asset directory")
		check(cache.load(unsafe, doc).code == "UNSAFE_PATH", "Asset loading uses the shared safe path boundary")

func _shortcut(key: Key) -> Shortcut:
	var shortcut := Shortcut.new()
	var event := InputEventKey.new()
	event.keycode = key
	shortcut.events = [event]
	return shortcut

func _key(key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.echo = echo
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	event.echo = false
	root.push_input(event, true)

func _actions() -> void:
	var actions := EditorActions.new()
	root.add_child(actions)
	var state := {"mode": &"canvas", "blocked": false, "enabled": true, "checked": false, "canvas": 0, "safe": 0, "script": 0, "duplicate": 0, "refresh": 0}
	actions.scope_active = func(scope: StringName) -> bool: return scope == &"global" or scope == state.mode
	actions.blocked = func() -> bool: return state.blocked
	actions.state_changed.connect(func(): state.refresh += 1)
	actions.add(&"canvas", func(): state.canvas += 1, _shortcut(KEY_G), &"canvas", func() -> bool: return state.enabled, func() -> bool: return state.checked)
	actions.add(&"safe", func(): state.safe += 1, _shortcut(KEY_S), &"global", Callable(), Callable(), true)
	actions.add(&"script", func(): state.script += 1, _shortcut(KEY_H), &"script")
	actions.add(&"plain", func(): state.safe += 1)
	var line := LineEdit.new()
	line.size = Vector2(240, 30)
	root.add_child(line)
	var text := TextEdit.new()
	text.position = Vector2(0, 40)
	text.size = Vector2(240, 120)
	root.add_child(text)
	await frames()
	check(actions.is_enabled(&"canvas") and not actions.is_checked(&"canvas") and not actions.shortcut_text(&"canvas").is_empty() and actions.shortcut_text(&"plain").is_empty(), "Action queries expose enabled, checked and shortcut text")
	state.checked = true
	actions.refresh()
	check(actions.is_checked(&"canvas") and state.refresh == 1, "Explicit refresh emits one action state notification")
	line.grab_focus()
	await frames(2)
	check(root.gui_get_focus_owner() == line, "Native focus is in LineEdit")
	_key(KEY_G)
	_key(KEY_S)
	check(state.canvas == 0 and state.safe == 1, "LineEdit preserves ordinary shortcuts and permits text-safe actions")
	text.grab_focus()
	await frames(2)
	check(root.gui_get_focus_owner() == text, "Native focus is in TextEdit")
	_key(KEY_G)
	_key(KEY_S)
	check(state.canvas == 0 and state.safe == 2, "TextEdit uses the same focus policy")
	text.release_focus()
	_key(KEY_G)
	check(state.canvas == 1, "Unfocused canvas shortcut triggers exactly once including key release")
	_key(KEY_G, true)
	check(state.canvas == 1, "Key echo does not repeat a command")
	state.mode = &"script"
	_key(KEY_G)
	_key(KEY_H)
	check(state.canvas == 1 and state.script == 1, "Only shortcuts in the active scope execute")
	check(actions.trigger(&"canvas") and state.canvas == 2, "Menu trigger availability is independent of shortcut scope")
	state.enabled = false
	check(not actions.is_enabled(&"canvas") and not actions.trigger(&"canvas") and state.canvas == 2, "Disabled command rejects direct trigger")
	state.mode = &"canvas"
	_key(KEY_G)
	check(state.canvas == 2, "Disabled shortcut does not execute")
	state.enabled = true
	state.blocked = true
	_key(KEY_S)
	_key(KEY_G)
	check(state.safe == 2 and state.canvas == 2 and not actions.trigger(&"safe"), "Modal blocking suppresses both text-safe shortcuts and direct triggers")
	state.blocked = false
	actions.add(&"duplicate", func(): state.duplicate += 1, _shortcut(KEY_G), &"canvas")
	var refreshes: int = state.refresh
	_key(KEY_G)
	check(state.canvas == 3 and state.duplicate == 0 and state.refresh == refreshes + 1, "One key is consumed by one matching action with one state refresh")
	line.free()
	text.free()
	actions.free()

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	_project = temp_dir("editor_state_project")
	var source := temp_dir("editor_state_source").path_join("source.png")
	var image := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.4, 0.6, 1))
	image.save_png(source)
	_asset = ProjectStorage.import_asset(_project, source)
	check(_asset.ok, "Import a real image for state fixtures")
	_edits()
	_history()
	_drafts()
	_repair()
	_diagnostics()
	_basemaps()
	await _actions()
	finish("Editor state")
