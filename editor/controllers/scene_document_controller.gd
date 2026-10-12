## Coordinates node sources, persistence and diagnostics across the authored panels.
class_name SceneDocumentController
extends Node

var session := SceneDocumentSession.new()
var _workspace: EditorWorkspace
var _timer: Timer
var _binding := false
var _pending_map := {}
var _pending_key := ""
var _unrecoverable_load := false
var _recovery_scenes := {}
var _recovery_sources := {}
var _observed_fingerprint := ""

func setup(workspace: EditorWorkspace) -> void:
	_workspace = workspace
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 0.35
	add_child(_timer)
	_timer.timeout.connect(_validate_active)
	workspace.get_window().focus_entered.connect(check_external_changes)
	var panel := workspace.viewport_workspace.script_panel
	panel.text_edited.connect(_on_text_edited)
	panel.apply_requested.connect(apply_active)
	panel.discard_requested.connect(discard_active)
	panel.save_requested.connect(save_project)
	panel.reload_requested.connect(func() -> void: workspace.reload_project_requested.emit())
	workspace.inspector.script_requested.connect(show_script)
	workspace.tree_panel.script_requested.connect(show_script)
	workspace.inspector.node_name_changed.connect(_on_name_changed)
	workspace.inspector.node_visibility_changed.connect(workspace.set_layer_visibility)
	workspace.menu_bar.script_requested.connect(func() -> void: show_script(workspace.map_view.scene.selected))
	workspace.menu_bar.discard_project_requested.connect(func() -> void: workspace.discard_project_requested.emit())
	workspace.viewport_workspace.output_panel.diagnostic_selected.connect(_on_diagnostic_selected)

func clear() -> void:
	_timer.stop()
	_pending_map = {}
	_observed_fingerprint = ""
	session.reset()
	_unrecoverable_load = false
	_recovery_scenes.clear()
	_recovery_sources.clear()
	_workspace.viewport_workspace.script_panel.clear_context()
	_workspace.viewport_workspace.show_2d()
	_workspace.viewport_workspace.output_panel.clear_log()
	_workspace.viewport_workspace.output_panel.set_diagnostics([])

func load_project(path: String) -> void:
	session.reset(path)
	_recovery_scenes.clear()
	_recovery_sources.clear()
	var result := ProjectStore.load_project(path)
	var loaded: Array[Dictionary] = result.get("maps", [])
	var recovered := _recover_scenes(result)
	loaded.append_array(recovered)
	var ordered: Array[Dictionary] = []
	for entry in result.get("scene_entries", []):
		if not entry is Dictionary: continue
		var m := _map_by_uid(str(entry.get("scene_uid", "")), loaded)
		if not m.is_empty(): ordered.append(m)
	if ordered.size() == loaded.size(): loaded = ordered
	session.mark_saved(loaded, result.get("node_paths", {}), str(result.get("fingerprint", "")), result.get("raw_documents", {}))
	_observed_fingerprint = session.fingerprint
	# Preserve the entire original source bundle: valid nodes may depend on the
	# damaged node and cannot safely be reconstructed one at a time.
	for entry in result.get("recoverable_scenes", []):
		var uid := str(entry.get("scene_uid", ""))
		var m := _map_by_uid(uid, loaded)
		if m.is_empty(): continue
		_recovery_scenes[uid] = true
		_recovery_sources[uid] = result.get("raw_documents", {}).get(uid, {}).duplicate(true)
		for key in result.get("raw_documents", {}).get(uid, {}):
			session.set_source(m, key, str(result.raw_documents[uid][key]))
	_unrecoverable_load = not bool(result.ok) and (result.get("recoverable_scenes", []).is_empty() or loaded.size() != result.get("scene_entries", []).size())
	for entry in result.get("scene_entries", []):
		if not entry is Dictionary:
			_unrecoverable_load = true
			continue
		var restored := _map_by_uid(str(entry.get("scene_uid", "")), loaded)
		if restored.is_empty() or not entry.get("nodes") is Dictionary:
			_unrecoverable_load = true
			continue
		for key in entry.nodes:
			if key not in SceneCodec.node_keys(restored):
				_unrecoverable_load = true
				session.io_diagnostics.append({"severity": "error", "code": "RECOVERY_UNAVAILABLE", "message": "无法确定损坏节点的类型，请修复磁盘文件后重新读取项目。", "node_id": key, "scene_uid": str(restored.scene_uid), "file": session.path_for(restored, key), "line": 1})
	for issue in result.get("diagnostics", []):
		var m := _map_by_uid(str(issue.get("scene_uid", "")), loaded)
		if m.is_empty() and issue.has("file"):
			for candidate in loaded:
				for key in session.node_paths.get(candidate.scene_uid, {}):
					if session.path_for(candidate, key) == str(issue.file):
						m = candidate
						issue.scene_uid = str(m.scene_uid)
						issue.node_id = key
		if not m.is_empty():
			var key := SceneDocumentSession.normalize_key(str(issue.get("node_id", "map")))
			var raw := str(result.get("raw_documents", {}).get(m.scene_uid, {}).get(key, ""))
			session.set_source(m, key, raw)
			session.validate_source(m, key)
			# Asset/IO failures can have valid JSON; retain these until a successful apply.
			if session.node_diagnostics(m, key).is_empty():
				var id := session.token(m, key)
				session.load_diagnostics[id] = [issue]
		else:
			session.io_diagnostics.append(issue)
	var selected := int(result.get("current_index", 0))
	var current := _map_by_uid(str(result.get("current_scene_uid", "")), loaded)
	if not current.is_empty(): selected = loaded.find(current)
	_workspace.replace_maps(loaded, clampi(selected, 0, loaded.size() - 1) if not loaded.is_empty() else -1)
	_workspace.viewport_workspace.output_panel.log_message("项目已打开 · %s · %d 个场景" % [path, loaded.size()])
	if not result.ok:
		_workspace.viewport_workspace.show_output()
		_workspace.viewport_workspace.output_panel.log_message("恢复模式：节点原文已保留；修复后合并校验当前场景。", "warning")
		_workspace.status_bar.flash("项目文件存在错误，请在 Output 定位并修复")
	on_model_changed()

func _recover_scenes(result: Dictionary) -> Array[Dictionary]:
	var recovered: Array[Dictionary] = []
	for entry in result.get("recoverable_scenes", []):
		var uid := str(entry.get("scene_uid", ""))
		if uid.is_empty(): continue
		var raw: Dictionary = result.get("raw_documents", {}).get(uid, {})
		var m := {"scene_uid": uid, "name": "损坏的场景", "image_path": "assets/missing-image.png", "image_size": Vector2.ONE,
			"image_offset": Vector2.ZERO, "w": 1, "h": 1, "cell": 1.0, "cell_m": 1.0,
			"meters_per_pixel": 1.0, "grid_visible": true, "visibility": {}, "scene_items": []}
		for manifest_entry in result.get("scene_entries", []):
			if manifest_entry.get("scene_uid") == uid:
				m.name = str(manifest_entry.get("name", m.name))
		# A harmless placeholder keeps broken nodes selectable while their raw text is repaired.
		var placeholder := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		placeholder.fill(Color("344055"))
		m.image_texture = ImageTexture.create_from_image(placeholder)
		m._recovery_placeholder = true
		for key in raw:
			if not str(key).begins_with("item:"): continue
			var parser := JSON.new()
			var parse_ok := parser.parse(str(raw[key])) == OK
			var document: Variant = parser.data if parse_ok else null
			var type_name := str(document.get("type", "")) if document is Dictionary else ""
			var layer := ""
			var known_type := false
			for types in MapLayers.NODE_TYPES.values():
				if type_name in types: known_type = true
			if not known_type: type_name = ""
			for candidate_layer in MapLayers.NODE_TYPES:
				for candidate_type in MapLayers.NODE_TYPES[candidate_layer]:
					if type_name == candidate_type or (type_name.is_empty() and str(key).trim_prefix("item:").begins_with(candidate_type)):
						type_name = candidate_type
						layer = candidate_layer
			if layer.is_empty():
				continue
			var item := MapLayers.add_item(m, layer, type_name)
			item.id = str(key).trim_prefix("item:")
			item.name = item.id
		# Apply valid nodes first; erroneous sources remain separate drafts below.
		for attempt in 2:
			for key in SceneCodec.node_keys(m):
				if not raw.has(key): continue
				var compiled := SceneCodec.compile_node(str(raw[key]), m, key)
				if compiled.ok:
					m = compiled.map
		var image_path := str(m.image_path)
		if not image_path.is_empty():
			if not image_path.is_absolute_path(): image_path = session.project_root.path_join(image_path).simplify_path()
			var image := BasemapLoader.load_image(image_path)
			if image.ok:
				m.image_path = image_path
				m.image_texture = ImageTexture.create_from_image(image.image)
				m.erase("_recovery_placeholder")
		recovered.append(m)
	return recovered

func bind_selection() -> void:
	if _binding: return
	_binding = true
	var m := _workspace.map_view.map
	if m.is_empty():
		_workspace.viewport_workspace.script_panel.clear_context()
	else:
		var key := SceneDocumentSession.normalize_key(_workspace.map_view.scene.selected)
		var issues := session.node_diagnostics(m, key)
		_workspace.viewport_workspace.script_panel.set_document(session.path_for(m, key), session.source_for(m, key), session.drafts.has(session.token(m, key)) or session.map_dirty(m), issues)
		_workspace.inspector.set_document_status(session.path_for(m, key), session.map_dirty(m), issues)
		_workspace.viewport_workspace.script_panel.discard_button.disabled = not session.drafts.has(session.token(m, key))
		if _recovery_scenes.has(str(m.scene_uid)):
			_workspace.viewport_workspace.script_panel.status_label.tooltip_text = "恢复模式：保留所有节点的磁盘原文。修复后校验/应用会一起检查当前场景的全部节点。放弃文本修改恢复磁盘原文。"
	_binding = false

func show_script(key: String = "") -> void:
	if _workspace.map_view.map.is_empty(): return
	_workspace.select_entity("" if key == "map" else key)
	bind_selection()
	_workspace.viewport_workspace.show_script()

func _on_text_edited(source: String) -> void:
	var m := _workspace.map_view.map
	if m.is_empty() or _binding: return
	session.set_source(m, _workspace.map_view.scene.selected, source)
	_pending_map = m
	_pending_key = _workspace.map_view.scene.selected
	_timer.start()
	_refresh_dirty()

func _validate_active() -> void:
	var m := _pending_map
	if m.is_empty(): return
	session.validate_scene(m)
	_pending_map = {}
	_refresh_diagnostics()
	bind_selection()

func apply_active() -> void:
	_timer.stop()
	var m := _workspace.map_view.map
	if m.is_empty(): return
	var key := SceneDocumentSession.normalize_key(_workspace.map_view.scene.selected)
	var recovering := _recovery_scenes.has(str(m.scene_uid))
	var result := session.validate_scene(m) if recovering else session.validate_source(m, key)
	if result.ok:
		result = _prepare_image(result.map, m)
	if not result.ok:
		if not result.get("diagnostics", []).is_empty(): session.source_diagnostics[session.token(m, key)] = result.diagnostics
		_refresh_diagnostics()
		bind_selection()
		_workspace.viewport_workspace.show_output()
		_workspace.status_bar.flash("文本校验失败，场景保留上一次有效数据")
		return
	_commit_map(m, result.map)
	session.load_diagnostics.erase(session.token(m, key))
	session.load_diagnostics.erase(session.token(m, "image"))
	if recovering:
		for node_key in SceneCodec.node_keys(m):
			session.discard_source(m, node_key)
			session.load_diagnostics.erase(session.token(m, node_key))
		_recovery_scenes.erase(str(m.scene_uid))
		_recovery_sources.erase(str(m.scene_uid))
	else:
		session.discard_source(m, key)
	_workspace.mark_map_changed()
	_workspace.viewport_workspace.show_script()
	_workspace.viewport_workspace.output_panel.log_message("节点文本已应用 · %s" % key)

func _prepare_image(candidate: Dictionary, previous: Dictionary) -> Dictionary:
	var image_path := str(candidate.get("image_path", ""))
	if not image_path.is_absolute_path() and not image_path.begins_with("res://") and not image_path.begins_with("user://"):
		image_path = session.project_root.path_join(image_path).simplify_path()
	if image_path != str(previous.get("image_path", "")) or not previous.get("image_texture") is Texture2D or previous.get("_recovery_placeholder", false):
		var loaded := BasemapLoader.load_image(image_path)
		if not loaded.ok:
			return {"ok": false, "diagnostics": [{"severity": "error", "code": "IMAGE_LOAD", "message": loaded.error, "node_id": "image", "scene_uid": str(previous.scene_uid), "file": session.path_for(previous, "image"), "line": 1}]}
		if Vector2(loaded.image.get_size()) != Vector2(candidate.image_size):
			return {"ok": false, "diagnostics": [{"severity": "error", "code": "IMAGE_SIZE", "message": "image_size 必须与底图实际尺寸一致。", "node_id": "image", "scene_uid": str(previous.scene_uid), "file": session.path_for(previous, "image"), "line": 1}]}
		candidate.image_texture = ImageTexture.create_from_image(loaded.image)
		candidate.erase("_recovery_placeholder")
	if candidate.get("image_texture") is Texture2D and Vector2(candidate.image_texture.get_width(), candidate.image_texture.get_height()) != Vector2(candidate.image_size):
		return {"ok": false, "diagnostics": [{"severity": "error", "code": "IMAGE_SIZE", "message": "image_size 必须与底图实际尺寸一致。", "node_id": "image", "scene_uid": str(previous.scene_uid), "file": session.path_for(previous, "image"), "line": 1}]}
	candidate.image_path = image_path
	return {"ok": true, "map": candidate, "diagnostics": []}

func _commit_map(target: Dictionary, candidate: Dictionary) -> void:
	var state := _workspace.map_view.capture_view_state() if is_same(target, _workspace.map_view.map) else {}
	var saved_view: Dictionary = _workspace.map_state_for(target).get("view", {})
	target.clear()
	target.merge(candidate, true)
	if not saved_view.is_empty(): saved_view.show_grid = MapLayers.is_local_visible(target, "grid")
	for item in target.get("scene_items", []):
		if TerrainRegion.is_terrain(item): item.terrain_revision = int(item.get("terrain_revision", 0)) + 1
	if not state.is_empty():
		state.show_grid = MapLayers.is_local_visible(target, "grid")
		_workspace.map_view.setup(target)
		_workspace.map_view.restore_view_state(state)
		_workspace.terrain_controller.update_context(_workspace.map_state_for(target))

func discard_active() -> void:
	var m := _workspace.map_view.map
	if m.is_empty(): return
	_timer.stop()
	var key := SceneDocumentSession.normalize_key(_workspace.map_view.scene.selected)
	if _recovery_scenes.has(str(m.scene_uid)):
		session.set_source(m, key, str(_recovery_sources.get(m.scene_uid, {}).get(key, "")))
		_workspace.status_bar.flash("已恢复磁盘原文，损坏内容仍需修复")
	else:
		session.discard_source(m, key)
	on_model_changed()

func save_project() -> bool:
	flush_inspector_edits()
	_timer.stop()
	if _workspace.project_path.is_empty(): return false
	if _unrecoverable_load:
		_workspace.viewport_workspace.show_output()
		_workspace.status_bar.flash("项目清单损坏，请修复磁盘文件后重新读取项目")
		return false
	session.io_diagnostics.clear()
	# All drafts are validated before any scene is updated or files are written.
	var candidates: Array[Dictionary] = []
	var valid := true
	for m in _workspace.maps:
		var result := session.validate_scene(m)
		if not result.ok:
			valid = false
			candidates.append(m.duplicate(true))
			continue
		var candidate: Dictionary = result.map
		var prepared := _prepare_image(candidate, m)
		if not prepared.ok:
			valid = false
			session.load_diagnostics[session.token(m, "image")] = prepared.diagnostics
		else:
			candidate = prepared.map
			session.load_diagnostics.erase(session.token(m, "image"))
		candidates.append(candidate)
	if not valid or not session.io_diagnostics.is_empty() or not session.load_diagnostics.is_empty():
		_refresh_diagnostics()
		bind_selection()
		_workspace.viewport_workspace.show_output()
		_workspace.status_bar.flash("保存已阻止：请先修复 Output 中的错误")
		return false
	var stored := ProjectStore.save_project(_workspace.project_path, candidates, _workspace.current_map_index, session.fingerprint)
	if not stored.ok:
		session.io_diagnostics.assign(stored.get("diagnostics", []))
		_refresh_diagnostics()
		_workspace.viewport_workspace.show_output()
		_workspace.status_bar.flash("保存失败，未保存修改已保留")
		return false
	for index in candidates.size():
		var uid := str(candidates[index].scene_uid)
		candidates[index].image_path = stored.get("asset_paths", {}).get(uid, candidates[index].image_path)
		_commit_map(_workspace.maps[index], candidates[index])
	session.mark_saved(_workspace.maps, stored.get("node_paths", {}), str(stored.get("fingerprint", "")), stored.get("raw_documents", {}))
	_observed_fingerprint = session.fingerprint
	_recovery_scenes.clear()
	_recovery_sources.clear()
	_workspace.fs_panel.set_project_root(_workspace.project_path)
	_workspace.refresh_active_map()
	on_model_changed()
	_workspace.viewport_workspace.output_panel.log_message("项目已保存 · %d 个场景" % _workspace.maps.size())
	_workspace.status_bar.flash("项目已保存")
	return true

func discard_project() -> void:
	_timer.stop()
	var path := _workspace.project_path
	load_project(path)
	_workspace.fs_panel.set_project_root(path)
	_workspace.viewport_workspace.output_panel.log_message("已重新读取磁盘项目，未保存修改已放弃")

func on_model_changed() -> void:
	session.reconcile(_workspace.maps)
	for uid in _recovery_scenes.keys():
		if _map_by_uid(str(uid), _workspace.maps).is_empty():
			_recovery_scenes.erase(uid)
			_recovery_sources.erase(uid)
	_refresh_dirty()
	_refresh_diagnostics()
	bind_selection()

func _refresh_dirty() -> void:
	for index in _workspace.maps.size():
		var dirty := session.map_dirty(_workspace.maps[index])
		_workspace.set_map_dirty(index, dirty)
	_workspace.project_dirty_changed.emit(session.project_dirty(_workspace.maps))

func _refresh_diagnostics() -> void:
	var all := session.all_diagnostics()
	_workspace.viewport_workspace.output_panel.set_diagnostics(all)
	var current: Array[Dictionary] = []
	for issue in all:
		if str(issue.get("scene_uid", "")) == str(_workspace.map_view.map.get("scene_uid", "")):
			current.append(issue)
	_workspace.tree_panel.set_node_diagnostics(current)

func _on_name_changed(key: String, value: String) -> void:
	var m := _workspace.map_view.map
	if m.is_empty(): return
	var document := SceneCodec.encode_node(m, SceneDocumentSession.normalize_key(key))
	if not document.properties.has("name"): return
	document.properties.name = value.strip_edges()
	var result := SceneCodec.compile_node(JSON.stringify(document), m, SceneDocumentSession.normalize_key(key), session.path_for(m, key))
	if result.ok:
		_commit_map(m, result.map)
		_workspace.mark_map_changed()
	else:
		_workspace.status_bar.flash(str(result.diagnostics[0].message))
		_workspace.inspector.inspect(m, key)

func _on_diagnostic_selected(issue: Dictionary) -> void:
	var m := _map_by_uid(str(issue.get("scene_uid", "")), _workspace.maps)
	if m.is_empty(): return
	_workspace.select_map(_workspace.maps.find(m))
	var key := str(issue.get("node_id", "map"))
	_workspace.tree_panel.reveal_id("" if key == "map" else key)
	show_script(key)
	_workspace.viewport_workspace.script_panel.focus_diagnostic(int(issue.get("line", 1)))

func open_path(path: String) -> void:
	for m in _workspace.maps:
		for key in SceneCodec.node_keys(m):
			if session.path_for(m, key) == path:
				_workspace.select_map(_workspace.maps.find(m))
				show_script(key)
				return

func _map_by_uid(uid: String, maps: Array[Dictionary]) -> Dictionary:
	for m in maps:
		if str(m.get("scene_uid", "")) == uid: return m
	return {}


## Reimport external edits on returning to the app. Unsaved work stays in memory
## and is protected by the same fingerprint used at the persistence commit point.
func check_external_changes() -> void:
	if _workspace.project_path.is_empty() or not _workspace.is_visible_in_tree() or session.fingerprint.is_empty(): return
	flush_inspector_edits()
	var fingerprint := ProjectStore.fingerprint_project(_workspace.project_path)
	if fingerprint == session.fingerprint or fingerprint == _observed_fingerprint: return
	_observed_fingerprint = fingerprint
	if not _workspace.has_unsaved_changes():
		load_project(_workspace.project_path)
		_workspace.fs_panel.set_project_root(_workspace.project_path)
		_workspace.viewport_workspace.output_panel.log_message("已同步外部文件修改")
		return
	var disk := ProjectStore.load_project(_workspace.project_path)
	session.io_diagnostics.clear()
	for m in _workspace.maps:
		var original: Dictionary = session.disk_sources.get(m.scene_uid, {})
		var current: Dictionary = disk.get("raw_documents", {}).get(m.scene_uid, {})
		for key in original:
			if str(current.get(key, "")) != str(original[key]):
				session.io_diagnostics.append({"severity": "error", "code": "EXTERNAL_CHANGE", "message": "磁盘节点已被外部修改，内存中的未保存修改已保留。请重新读取项目后再保存。", "node_id": key, "scene_uid": str(m.scene_uid), "file": session.path_for(m, key), "line": 1})
	if session.io_diagnostics.is_empty():
		session.io_diagnostics.append({"severity": "error", "code": "EXTERNAL_CHANGE", "message": "项目清单或底图已被外部修改。请重新读取项目后再保存。", "node_id": "map", "scene_uid": str(_workspace.map_view.map.get("scene_uid", "")), "file": _workspace.project_path.path_join(ProjectStore.MANIFEST), "line": 1})
	_refresh_diagnostics()
	bind_selection()
	_workspace.viewport_workspace.show_output()
	_workspace.status_bar.flash("发现外部修改，当前未保存内容已保留")


## Commit the current Inspector field before keyboard save/quit or a reimport.
## CodeEdit drafts are already tracked and keep their focus/caret.
func flush_inspector_edits() -> void:
	var focus := _workspace.get_viewport().gui_get_focus_owner()
	if focus is LineEdit and _workspace.inspector.is_ancestor_of(focus):
		focus.release_focus()
