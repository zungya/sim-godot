class_name EditorContext extends Node

signal project_changed
signal documents_changed
signal active_document_changed
signal document_replaced(session: DocumentSession)
signal document_edited(session: DocumentSession, edit: SceneEdit, reverted: bool)
signal edit_rejected(diagnostics: Array[Diagnostic])
signal selection_changed(id: String)
signal tool_changed(tool: StringName)
signal commit_pending_requested
signal notice(message: String)
signal log_message(message: String, severity: StringName)
signal project_saved
signal source_requested(line: int)
signal output_requested
signal canvas_requested
signal placement_changed
signal simulation_changed
signal simulation_updated
signal simulation_input_requested
signal frame_selection_changed
signal analysis_changed
signal analysis_mode_changed
signal analysis_breakpoint_changed
signal analysis_progress_changed
signal analysis_point_requested(field: String, cell: Vector2i, index: int)
signal analysis_remove_requested(index: int)
var analysis_active := false

signal settings_changed(category: StringName, key: StringName)

class Placement extends RefCounted:
	var parent: String
	var type: StringName
	var points: Array[Vector2i] = []
	var properties: Array[PropertySpec] = []

class DraftValidation extends RefCounted:
	var transaction: SceneTransaction
	var diagnostics: Array[Diagnostic] = []

var simulation: SimulationSession
## Panel simulation port the next formatInput run connects to; follows the run setting.
var simulation_port := 5577
var settings := LocalSettings.new()
var _retiring_links: Array[SimulationLink] = []
var project_root: String
var documents: Array[DocumentSession] = []
var active: DocumentSession
var tool: StringName = &"select"
var diagnostics := DiagnosticStore.new()
var basemaps := BasemapCache.new()
var actions: EditorActions
var placement: Placement
var _saved_order := PackedStringArray()

func open_project(root: String, sessions: Array[DocumentSession], current_uid: String) -> void:
	stop_simulation()
	cancel_placement()
	project_root = root
	documents = sessions.duplicate()
	_saved_order = _document_order()
	active = null
	for session in documents:
		if session.uid == current_uid: active = session
	set_tool(&"select")
	project_changed.emit()
	documents_changed.emit()
	active_document_changed.emit()
	selection_changed.emit(selected_id())

func close_project() -> void:
	stop_simulation()
	cancel_placement()
	project_root = ""
	documents.clear()
	_saved_order.clear()
	active = null
	diagnostics.clear_prefix("")
	basemaps.clear()
	set_tool(&"select")
	project_changed.emit()
	documents_changed.emit()
	active_document_changed.emit()
	selection_changed.emit("")

func add_document(session: DocumentSession) -> void:
	if not can_edit():
		locked_error()
		return
	documents.append(session)
	documents_changed.emit()
	activate(session)

func remove_document(session: DocumentSession) -> void:
	if not can_edit():
		locked_error()
		return
	var index := documents.find(session)
	documents.remove_at(index)
	diagnostics.set_channel("scene:" + session.uid, [])
	diagnostics.set_channel("draft:" + session.uid, [])
	diagnostics.set_channel("load:" + session.uid, [])
	diagnostics.set_channel("analysis:" + session.uid, [])
	if active == session:
		activate(null if documents.is_empty() else documents[mini(index, documents.size() - 1)])
	documents_changed.emit()

func move_document(session: DocumentSession, index: int) -> void:
	if not can_edit():
		locked_error()
		return
	var previous := documents.find(session)
	if previous == index: return
	documents.remove_at(previous)
	documents.insert(index, session)
	documents_changed.emit()

func activate(session: DocumentSession) -> void:
	if active != session: stop_simulation()
	if active != null and active != session: commit_pending_requested.emit()
	cancel_placement()
	if active != null: active.history.seal()
	if session != null: session.history.seal()
	if active == session: return
	if active != null: active.selected_frame = -1
	active = session
	if active != null: active.selected_frame = -1
	active_document_changed.emit()
	selection_changed.emit(selected_id())

func select(id: String) -> void:
	if active.selection != id: commit_pending_requested.emit()
	cancel_placement()
	active.history.seal()
	if active.selection == id: return
	active.selected_frame = -1
	active.selection = id
	selection_changed.emit(id)

func reveal(uid: String, node_id: String, line := 0) -> void:
	for session in documents:
		if session.uid == uid:
			if not (session.disk_texts.has(node_id) if session.is_broken() else session.document.has(node_id)): return
			activate(session)
			select(node_id)
			source_requested.emit(line)
			return

func _pending_drafts(session: DocumentSession, removed: PackedStringArray) -> Array[Diagnostic]:
	var errors: Array[Diagnostic] = []
	for id in removed:
		if not session.drafts.has(id): continue
		var issue := Diagnostic.create("DRAFT_PENDING", "节点「%s」有未应用草稿，请先应用或放弃再移除。" % id, id)
		issue.scene_uid = session.uid
		issue.file = _source_file(session, id)
		errors.append(issue)
	return errors

func selected_id() -> String:
	return "" if active == null else active.selection

func selected_node() -> SceneNode:
	return null if active == null or active.is_broken() else active.document.node(active.selection)

func cell_target() -> CellTarget:
	var node := selected_node()
	if node != null and active.selected_frame >= 0:
		return CellTarget.new(node.id, "detection_action", &"cells", active.selected_frame, node.type)
	return CellTarget.for_node(node)

func set_tool(value: StringName) -> void:
	if simulation != null and value != &"select": return
	if analysis_active and value != &"select" and not String(value).begins_with("analysis_"): return
	cancel_placement()
	if active != null: active.history.seal()
	if tool == value: return
	tool = value
	tool_changed.emit(tool)

func edit(label: String, build: Callable, merge_key := "") -> Array[Diagnostic]:
	return edit_in(active, label, build, merge_key)

func edit_in(session: DocumentSession, label: String, build: Callable, merge_key := "") -> Array[Diagnostic]:
	if not can_edit(): return locked_error()
	cancel_placement()
	var tx := SceneTransaction.new(session.document, label)
	build.call(tx)
	if not session.drafts.is_empty():
		var removed := PackedStringArray()
		var preview := tx.preview()
		for id in session.drafts.ids():
			if not preview.has(id): removed.append(id)
		var pending := _pending_drafts(session, removed)
		if not pending.is_empty():
			_reject(pending)
			return pending
	var errors := tx.validate()
	if not errors.is_empty():
		_reject(errors)
		return errors
	var change := tx.commit()
	if change != null: _commit(session, change, merge_key)
	return []

func validate_drafts(session: DocumentSession) -> Array[Diagnostic]:
	if session.is_broken():
		var errors := _decode_repair(session).diagnostics
		diagnostics.set_channel("scene:" + session.uid, errors)
		return errors
	var errors: Array[Diagnostic] = []
	if not session.drafts.is_empty(): errors = _draft_transaction(session).diagnostics
	diagnostics.set_channel("draft:" + session.uid, errors)
	return errors

func apply_drafts(session: DocumentSession) -> Array[Diagnostic]:
	if not can_edit():
		if not session.drafts.is_empty(): return locked_error()
		var empty: Array[Diagnostic] = []
		return empty
	cancel_placement()
	session.history.seal()
	if session.drafts.is_empty(): return []
	if session.is_broken():
		var repaired := _decode_repair(session)
		if not repaired.diagnostics.is_empty():
			diagnostics.set_channel("scene:" + session.uid, repaired.diagnostics)
			return repaired.diagnostics
		session.document = repaired.document
		session.history.clear()
		session.saved_state = -1
		session.drafts.clear()
		var image_error := basemaps.load(project_root, session.document)
		var image_errors: Array[Diagnostic] = []
		if image_error != null: image_errors.append(image_error)
		var restored := _restore_selection(session)
		# Rebind source-only views before diagnostics ask them to refresh valid model rows.
		document_replaced.emit(session)
		if restored and active == session: selection_changed.emit(session.selection)
		diagnostics.set_channel("draft:" + session.uid, [])
		diagnostics.set_channel("load:" + session.uid, repaired.warnings)
		diagnostics.set_channel("scene:" + session.uid, image_errors)
		documents_changed.emit()
		return []
	var validation := _draft_transaction(session)
	if not validation.diagnostics.is_empty():
		diagnostics.set_channel("draft:" + session.uid, validation.diagnostics)
		return validation.diagnostics
	var change := validation.transaction.commit()
	session.drafts.clear()
	diagnostics.set_channel("draft:" + session.uid, [])
	if change != null: _commit(session, change)
	else: documents_changed.emit()
	return []

func undo() -> void:
	_travel_history(true)

func redo() -> void:
	_travel_history(false)

func _travel_history(reverted: bool) -> void:
	if not can_edit():
		locked_error()
		return
	cancel_placement()
	if active == null or active.is_broken(): return
	var change := active.history.next_undo() if reverted else active.history.next_redo()
	if change == null: return
	var target: Dictionary = change.before if reverted else change.after
	var removed := PackedStringArray()
	for id in target:
		if target[id] == null: removed.append(id)
	var errors := _pending_drafts(active, removed)
	if not errors.is_empty():
		_reject(errors)
		return
	if reverted: active.history.undo(active.document)
	else: active.history.redo(active.document)
	_edited(active, change, reverted)

func is_project_dirty() -> bool:
	if _document_order() != _saved_order: return true
	for session in documents:
		if session.is_dirty(): return true
	return false

func mark_saved(result: ProjectSaveResult) -> void:
	var snapshots := {}
	for scene in result.scenes: snapshots[scene.uid] = scene
	for session in documents:
		var scene: SceneSnapshot = snapshots[session.uid]
		session.files = scene.files.duplicate()
		session.disk_texts = scene.texts.duplicate()
		session.manifest_name = scene.name
		session.saved_state = session.history.state_id()
		session.saved_analysis = scene.analysis.duplicate(true)
		session.history.seal()
	_saved_order = _document_order()
	diagnostics.set_channel("project", [])
	diagnostics.clear_prefix("load:")
	diagnostics.clear_prefix("analysis:")
	documents_changed.emit()
	project_saved.emit()

func _document_order() -> PackedStringArray:
	var result := PackedStringArray()
	for session in documents: result.append(session.uid)
	return result

func _reject(errors: Array[Diagnostic]) -> void:
	edit_rejected.emit(errors)
	notice.emit(errors[0].message)

func _commit(session: DocumentSession, change: SceneEdit, merge_key := "") -> void:
	session.history.push(change, merge_key)
	change.apply(session.document)
	_edited(session, change, false)

func _edited(session: DocumentSession, change: SceneEdit, reverted: bool) -> void:
	var restored := _restore_selection(session)
	var frame_cleared := false
	if session.selected_frame >= 0:
		var node := session.document.node(session.selection)
		if restored or session.selected_frame >= node.props.detection_action.size():
			session.selected_frame = -1
			frame_cleared = true
	document_edited.emit(session, change, reverted)
	if restored and active == session: selection_changed.emit(session.selection)
	if frame_cleared and active == session: frame_selection_changed.emit()
	documents_changed.emit()
	for id in change.changed_ids():
		if session.drafts.has(id):
			validate_drafts(session)
			break

func _restore_selection(session: DocumentSession) -> bool:
	if session.document.has(session.selection): return false
	session.selection = "map"
	return true

func _source_file(session: DocumentSession, id: String) -> String:
	return project_root.path_join(session.files[id]) if session.files.has(id) else ""

func _draft_transaction(session: DocumentSession) -> DraftValidation:
	var result := DraftValidation.new()
	result.transaction = SceneTransaction.new(session.document, "应用文本")
	var lines := {}
	for id in session.drafts.ids():
		var parsed := NodeCodec.parse_node(session.drafts.text(id), _source_file(session, id))
		lines[id] = parsed.lines
		for issue in parsed.diagnostics:
			issue.scene_uid = session.uid
			issue.node_id = id
		result.diagnostics.append_array(parsed.diagnostics)
		if parsed.node == null: continue
		# The binding id belongs to the session; the transaction checks type and parent.
		if parsed.node.id != id:
			var issue := Diagnostic.create("IMMUTABLE_IDENTITY", "节点文本不能修改 id、type 或 parent", id, "id")
			result.diagnostics.append(issue)
		else: result.transaction.replace_node(parsed.node)
	var transaction_errors := result.transaction.validate()
	result.diagnostics.append_array(transaction_errors)
	for id in session.drafts.ids():
		if session.drafts.base(id) != NodeCodec.text(session.document.node(id)):
			result.diagnostics.append(Diagnostic.create("SOURCE_CONFLICT", "节点已在草稿建立后修改，请放弃草稿或保留内容另行处理。", id))
	for issue in result.diagnostics:
		issue.scene_uid = session.uid
		issue.file = _source_file(session, issue.node_id)
		if not issue.field.is_empty():
			if not lines.has(issue.node_id) and session.document.has(issue.node_id): lines[issue.node_id] = StrictJson.parse(session.source_text(issue.node_id)).lines
			if lines.has(issue.node_id): issue.line = NodeCodec.field_line(lines[issue.node_id], issue.field)
	return result

func _decode_repair(session: DocumentSession) -> NodeCodec.SceneDecodeResult:
	var sources := session.disk_texts.duplicate()
	for id in session.drafts.ids(): sources[id] = session.drafts.text(id)
	var files := {}
	for id in sources: files[id] = _source_file(session, id)
	return NodeCodec.decode_scene(session.uid, sources, files)

func begin_placement(parent: String, type: StringName) -> void:
	if not can_edit():
		locked_error()
		return
	canvas_requested.emit()
	cancel_placement()
	var pending := Placement.new()
	pending.parent = parent
	pending.type = type
	for spec in NodeTypes.props(type):
		if spec.kind == &"cell": pending.properties.append(spec)
	placement = pending
	placement_changed.emit()

func cancel_placement() -> void:
	if placement == null: return
	placement = null
	placement_changed.emit()

func place_cell(cell: Vector2i) -> void:
	if not can_edit():
		locked_error()
		return
	if not CellShapes.contains(active.document.grid_size(), cell): return
	var pending := placement
	var points: Array[Vector2i] = pending.points.duplicate()
	points.append(cell)
	if points.size() < pending.properties.size():
		pending.points = points
		placement_changed.emit()
		return
	var added := PackedStringArray()
	var errors := edit("放置 " + String(pending.type), func(tx: SceneTransaction) -> void:
		added.append(SceneOps.place_node(tx, pending.parent, pending.type, points)))
	if errors.is_empty(): select(added[0])
	else:
		placement = pending
		placement_changed.emit()

func delete_selected() -> void:
	var errors := edit("删除对象", SceneOps.delete_node.bind(selected_id()))
	if not errors.is_empty():
		for issue in errors: log_message.emit(issue.message, &"error")
		output_requested.emit()

func reject_form(id: String, property: String, code: String, message: String) -> void:
	var issue := Diagnostic.create(code, message, id, "properties." + property)
	issue.scene_uid = active.uid
	_reject([issue])

func select_frame(index: int) -> void:
	if not can_edit():
		locked_error()
		return
	cancel_placement()
	active.history.seal()
	if active.selected_frame == index: return
	active.selected_frame = index
	set_tool(&"terrain_brush" if index >= 0 else &"select")
	frame_selection_changed.emit()

func add_frame() -> void:
	edit("新增动画帧", SceneOps.add_frame.bind(selected_id(), "detection_action"))

func remove_frame(index: int) -> void:
	var selected := active.selected_frame
	var errors := edit("删除动画帧", SceneOps.remove_frame.bind(selected_id(), "detection_action", index))
	if errors.is_empty():
		select_frame(-1 if selected == index else (selected - 1 if selected > index else selected))

func move_frame(index: int, destination: int) -> void:
	var selected := active.selected_frame
	var errors := edit("移动动画帧", SceneOps.move_frame.bind(selected_id(), "detection_action", index, destination))
	if errors.is_empty():
		if selected == index: select_frame(destination)
		elif selected == destination: select_frame(index)

func set_frame_ticks(index: int, ticks: Variant) -> void:
	edit("修改动画帧持续 tick", SceneOps.frame_ticks.bind(selected_id(), "detection_action", index, ticks), selected_id() + ":detection_action")

func can_edit() -> bool:
	return simulation == null and not analysis_active

func locked_error() -> Array[Diagnostic]:
	var errors: Array[Diagnostic] = [Diagnostic.create("ANALYSIS_READ_ONLY", "Analyse 为只读视图，请切回 2D 或 Script 后编辑地图。") if analysis_active else Diagnostic.create("SIMULATION_RUNNING", "运行期间不能修改场景，请先结束运行。")]
	_reject(errors)
	return errors

## A non-empty panel_refusal refuses a run that would attach to the panel; local runs ignore it.
func start_simulation(panel_refusal := "") -> void:
	if simulation != null:
		simulation.paused = false
		simulation_changed.emit()
		return
	commit_pending_requested.emit()
	if active == null or active.is_broken():
		_simulation_failure("请先打开未损坏的地图。")
		return
	var errors := apply_drafts(active)
	if not errors.is_empty():
		_simulation_failure(errors[0].message)
		return
	for issue in diagnostics.for_scene(active.uid):
		if issue.severity == &"error":
			_simulation_failure(issue.message)
			return
	var scene := SceneExport.encode(active.document)
	if not panel_refusal.is_empty() and SimulationSession.uses_panel(scene):
		_simulation_failure(panel_refusal)
		return
	cancel_placement()
	set_tool(&"select")
	active.selected_frame = -1
	simulation = SimulationSession.new(scene, simulation_port)
	_flush_simulation_logs()
	simulation_changed.emit()
	_request_simulation_input()

func _simulation_failure(message: String) -> void:
	message = "无法运行：" + message
	notice.emit(message)
	log_message.emit(message, &"error")
	output_requested.emit()

## A formatInput run that could not attach to the panel ends before it started.
func refuse_simulation(message: String) -> void:
	stop_simulation()
	_simulation_failure(message)

func pause_simulation() -> void:
	if simulation == null: return
	simulation.paused = true
	simulation_changed.emit()

func stop_simulation() -> void:
	if simulation == null: return
	var retiring := simulation.stop()
	if retiring != null: _retiring_links.append(retiring)
	simulation = null
	simulation_changed.emit()

func submit_simulation_action(action: String) -> bool:
	if simulation == null or not simulation.submit(action): return false
	simulation_updated.emit()
	_request_simulation_input()
	return true

func _process(delta: float) -> void:
	for link in _retiring_links.duplicate():
		link.poll()
		if link.ended(): _retiring_links.erase(link)
	if simulation == null: return
	var previous := [simulation.kernel, simulation.kernel.time, simulation.paused, simulation.link_status()]
	var actor := simulation.focus_actor()
	simulation.advance(delta)
	_flush_simulation_logs()
	if simulation.finished:
		var failure := simulation.failure
		var attached := simulation.attached
		stop_simulation()
		if failure.is_empty(): return
		if not attached:
			_simulation_failure(failure)
			return
		# The panel link is the only way out; once it ends the run cannot continue.
		var message := "运行已结束：" + failure
		notice.emit(message)
		log_message.emit(message, &"warning")
		output_requested.emit()
		return
	if previous[2] != simulation.paused: simulation_changed.emit()
	if previous != [simulation.kernel, simulation.kernel.time, simulation.paused, simulation.link_status()]: simulation_updated.emit()
	if actor != simulation.focus_actor() or previous[0] != simulation.kernel: _request_simulation_input()

func _request_simulation_input() -> void:
	var actor := simulation.focus_actor()
	if actor.is_empty(): return
	select(actor)
	simulation_input_requested.emit()

func load_settings() -> void:
	for message in settings.load_file():
		notice.emit(message)
		log_message.emit(message, &"error")
	simulation_port = settings.value(&"run", &"sim_port")

## Saves one parsed form value at once; returns the running lock or a write failure, otherwise "".
func set_setting(category: StringName, key: StringName, value: Variant) -> String:
	var lock := setting_lock(category, key)
	if not lock.is_empty(): return lock
	var message := settings.write(category, key, value)
	if not message.is_empty(): return message
	if category == &"run" and key == &"sim_port": simulation_port = value
	settings_changed.emit(category, key)
	return ""

func setting_lock(category: StringName, key: StringName) -> String:
	return "运行期间不能修改，请先结束运行。" if LocalSettings.spec(category, key).locked_while_running and simulation != null else ""

func _flush_simulation_logs() -> void:
	for entry in simulation.kernel.drain_logs():
		log_message.emit("[tick %s] %s" % [Simulation.format_time(entry.time), entry.message], &"info")
