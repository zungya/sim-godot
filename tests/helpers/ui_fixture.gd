## Shared authored application and real input, with disposable v9 projects.
class_name UIFixture extends RefCounted

var suite: VerifySuite
var application: EditorApplication
var workspace: EditorWorkspace
var context: EditorContext
var folder: String
var image_path: String
var native: bool

func _init(owner: VerifySuite) -> void:
	suite = owner
	native = DisplayServer.get_name() != "headless"

func start(with_map := true, size := Vector2i(320, 240), language := "en") -> void:
	suite.root.mode = Window.MODE_WINDOWED
	suite.root.size = Vector2i(1440, 900)
	folder = suite.temp_dir("ui_project")
	image_path = suite.temp_dir("ui_source").path_join("example.png")
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	image.save_png(image_path)
	# macOS can create a key window while its application remains in the background.
	if native and OS.get_name() == "macOS":
		var activation: Array = []
		var script := "ObjC.import('AppKit'); $.NSRunningApplication.runningApplicationWithProcessIdentifier(%d).activateWithOptions(3);" % OS.get_process_id()
		var activation_result := OS.execute("/usr/bin/osascript", ["-l", "JavaScript", "-e", script], activation, true)
		assert(activation_result == 0, "Cannot activate the native Godot test application")
		suite.root.grab_focus()
	application = load("res://editor/application.tscn").instantiate()
	application.settings_path = suite.temp_dir("ui_settings").path_join("settings.cfg")
	if language != "en":
		var config := ConfigFile.new()
		config.set_value("interface", "language", language)
		config.save(application.settings_path)
	suite.root.add_child(application)
	await suite.frames()
	workspace = application.workspace
	context = workspace.context
	# UI suites never touch the real settings file, start a real panel or open a browser.
	context.load_settings()
	workspace.gateway_controller.spawn = func(_program: String, _arguments: PackedStringArray) -> ChildProcess: return null
	workspace.gateway_controller.open_url = func(_url: String) -> int: return OK
	application.project_manager.open_project(folder)
	if with_map: add_map("example", size)
	await suite.frames()

func add_map(name := "example", size := Vector2i(320, 240), cell_m := 10.0) -> DocumentSession:
	var document := SceneDocument.create(name, NodeTypes.spec(&"Basemap", "path").default, size,
		Vector2.ZERO, Vector2(size.x * 0.5, 0), size.x * 0.5, cell_m, ceili(size.x / cell_m), ceili(size.y / cell_m))
	workspace.project_controller.create_map(document, image_path)
	return context.active

func add_node(type: StringName, loaded := "") -> String:
	var added := PackedStringArray()
	var errors := context.edit("Fixture node", func(tx: SceneTransaction) -> void:
		var item := tx.add_node(NodeTypes.item_parent(type), type)
		added.append(item.id)
		if type == &"terrain" and not loaded.is_empty(): SceneOps.set_terrain_kind(tx, item.id, loaded))
	assert(errors.is_empty())
	context.select(added[0])
	return added[0]

func finish(title: String) -> void:
	application.queue_free()
	await suite.frames()
	suite.finish(title, " · " + ("native" if native else "headless"))

func row(id: String) -> TreeItem:
	return find_row(workspace.tree_panel.tree.get_root(), id)

func find_row(item: TreeItem, id: String) -> TreeItem:
	if item == null: return null
	if item.get_metadata(0) == id: return item
	for child in item.get_children():
		var found := find_row(child, id)
		if found != null: return found
	return null

func click(control: Control) -> void:
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer and parent.get_viewport() == control.get_viewport():
			for attempt in 4:
				parent.ensure_control_visible(control)
				await suite.frames(3)
				if parent.get_global_rect().encloses(control.get_global_rect()): break
		parent = parent.get_parent()
	await pointer(control.get_global_rect().get_center(), control.get_window())

func pointer(point: Vector2, window: Window = null, button := MOUSE_BUTTON_LEFT) -> void:
	if window == null: window = suite.root
	await move(point, window)
	mouse_button(point, true, window, button)
	mouse_button(point, false, window, button)
	await suite.frames(3)

func mouse_button(point: Vector2, pressed: bool, window: Window = null, button := MOUSE_BUTTON_LEFT) -> void:
	if window == null: window = suite.root
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = pressed
	send_event(event, window)

func move(point: Vector2, window: Window = null, relative := Vector2.ZERO, held := false) -> void:
	if window == null: window = suite.root
	if window != suite.root and window.is_embedded():
		# Embedded window positions and pixels belong to the parent's logical viewport.
		var transform := window.get_final_transform()
		point = Vector2(window.position) + transform * point
		relative = transform.basis_xform(relative)
		window = suite.root
	# Warping during a held drag can add an OS motion to the explicit relative motion below.
	if native and not held:
		Input.warp_mouse(window.get_final_transform() * point)
		await suite.frames(2)
	var event := InputEventMouseMotion.new()
	event.position = point
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	# Input's buffered pointer state drives native Tree hit testing as well as Viewport GUI input.
	var global_event := event.duplicate()
	global_event.position = window.get_final_transform() * point
	global_event.global_position = global_event.position
	global_event.window_id = window.get_window_id()
	global_event.relative = Vector2.ZERO
	Input.parse_input_event(global_event)
	Input.flush_buffered_events()
	window.push_input(event, true)

func key(code: Key, unicode := 0, primary := false, window: Window = null, shift := false) -> void:
	if window == null: window = suite.root
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = unicode
		event.shift_pressed = shift
		event.pressed = pressed
		event.meta_pressed = primary and OS.get_name() == "macOS"
		event.ctrl_pressed = primary and OS.get_name() != "macOS"
		send_event(event, window)

func type_text(control: Control, text: String, submit := false) -> void:
	await click(control)
	var window := control.get_window()
	if control is CodeEdit:
		control.auto_brace_completion_enabled = false
		control.indent_automatic = false
	key(KEY_A, 0, true, window)
	key(KEY_BACKSPACE, 0, false, window)
	for character in text:
		if character == "\n": key(KEY_ENTER, 0, false, window)
		else: key(KEY_NONE, character.unicode_at(0), false, window)
	if submit: key(KEY_ENTER, 0, false, window)
	await suite.frames(4)

func tree_click(id: String, button := MOUSE_BUTTON_LEFT, tree_button := -1) -> void:
	var tree := workspace.tree_panel.tree
	var item := row(id)
	tree.scroll_to_item(item)
	await suite.frames(3)
	var area := tree.get_item_area_rect(item, 0, item.get_button_by_id(0, tree_button) if tree_button >= 0 else -1)
	var point := area.get_center() if tree_button >= 0 else Vector2(60, area.get_center().y)
	await pointer(tree.get_global_transform_with_canvas() * point, suite.root, button)

func menu_pick(menu: PopupMenu, index: int) -> void:
	await suite.frames(4)
	var panel := menu.get_theme_stylebox("panel")
	var height := (menu.size.y - panel.get_margin(SIDE_TOP) - panel.get_margin(SIDE_BOTTOM)) / menu.item_count
	var point := Vector2(menu.size.x * 0.5, panel.get_margin(SIDE_TOP) + height * (index + 0.5))
	await pointer(point, menu)

func dialog_click(dialog: Window, button: Button) -> void:
	await suite.frames(4)
	await pointer(button.get_global_rect().get_center(), dialog)

func cell_point(view: MapView, cell: Vector2i) -> Vector2:
	return view.get_global_transform_with_canvas() * (MapView.ORIGIN + view.cam + (Vector2(cell) + Vector2(0.5, 0.5)) * view.document.cell_px() * view.zoom)

func marker_point(view: MapView, id: String, property := "position") -> Vector2:
	for entry in view.scene.marker_entries():
		if entry.node_id == id and entry.property == property: return view.get_global_transform_with_canvas() * (MapView.ORIGIN + entry.center)
	assert(false, "Marker not found: " + id + "." + property)
	return Vector2.ZERO

func drag(view: MapView, cells: Array[Vector2i], release_outside := false) -> void:
	var window := view.get_window()
	var start := cell_point(view, cells[0])
	await move(start, window)
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	window.push_input(press, true)
	var previous := start
	for cell in cells.slice(1):
		var point := cell_point(view, cell)
		await move(point, window, point - previous, true)
		previous = point
	press.position = Vector2(5, 5) if release_outside else previous
	press.pressed = false
	window.push_input(press, true)
	await suite.frames(4)

func snapshot(document: SceneDocument) -> Dictionary:
	var value := {"uid": document.uid, "nodes": []}
	for id in document.ids(): value.nodes.append(NodeCodec.encode(document.node(id)))
	return value

func write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func has_issue(code: String, id := "") -> bool:
	for issue in context.diagnostics.all():
		if issue.code == code and (id.is_empty() or issue.node_id == id): return true
	return false

func edit_cells(id: String, add: Array[Vector2i], remove: Array[Vector2i] = []) -> Array[Diagnostic]:
	return context.edit("Fixture cells", SceneOps.edit_cells.bind(id, add, remove))

func send_event(event: InputEvent, window: Window) -> void:
	if window != suite.root and window.is_embedded():
		if event is InputEventMouse:
			event.position = Vector2(window.position) + window.get_final_transform() * event.position
		window = suite.root
	if event is InputEventMouseButton:
		event.position = window.get_final_transform() * event.position
		event.global_position = event.position
		event.window_id = window.get_window_id()
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	else: window.push_input(event, true)

## Analysis is asynchronous even for static maps; wait without changing control behavior.
func analysis_done(state: AnalysisState) -> void:
	var start := Time.get_ticks_msec()
	while state.running:
		suite.check(Time.get_ticks_msec() - start < 15000, "Analysis UI job finishes")
		await suite.frames(1)
	await suite.frames(2)
