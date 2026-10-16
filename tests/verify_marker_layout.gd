extends VerifySuite

func _init() -> void: call_deferred("_run")

func _cell_entries(f: UIFixture, cell := Vector2i(10, 10)) -> Array:
	return f.workspace.map_view.scene.marker_entries().filter(func(e: Dictionary) -> bool: return e.cell == cell)

func _pixel(f: UIFixture, canvas: Vector2, color: Color, text: String) -> void:
	if not f.native: return
	var view := f.workspace.map_view
	var point: Vector2 = view.get_global_transform_with_canvas() * (MapView.ORIGIN + canvas)
	var actual := root.get_texture().get_image().get_pixelv(Vector2i(root.get_final_transform() * point))
	check(absf(actual.r - color.r) < 0.035 and absf(actual.g - color.g) < 0.035 and absf(actual.b - color.b) < 0.035, text + ": " + str(actual))

func _hits(f: UIFixture, ids: Array) -> void:
	var view := f.workspace.map_view
	for id: String in ids:
		f.context.select("grid")
		var point := f.marker_point(view, id, "start" if id == "jump" else "position")
		await f.pointer(point)
		check(f.context.selected_id() == id and _cell_entries(f).any(func(e: Dictionary) -> bool: return e.node_id == id and e.selected), "Real icon hit and its own selection highlight agree: " + id)

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var view := f.workspace.map_view
	var object := f.add_node(&"object")
	c.edit("Object position", func(tx: SceneTransaction) -> void: tx.set_value(object, "position", Vector2i(10, 10)))
	var state := view.capture_view()
	state.zoom = 5.0
	state.fit = false
	state.show_coords = false
	state.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(13, 10.5) * c.active.document.cell_px() * state.zoom
	view.restore_view(state)
	await frames()
	var single: Dictionary = _cell_entries(f)[0]
	check(single.center == view.cam + Vector2(10.5, 10.5) * 50 and single.radius == 16, "A single icon retains its original center and size")
	var actor := f.add_node(&"character")
	c.edit("Actor position", func(tx: SceneTransaction) -> void:
		tx.set_value(actor, "position", Vector2i(10, 10))
		tx.set_value(actor, "quota", 5)
		tx.set_value(actor, "actions", [{"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}]))
	var entries := _cell_entries(f)
	check(entries.map(func(e: Dictionary) -> String: return e.node_id) == [actor, object] and entries[0].center.x < single.center.x and entries[0].center.y < single.center.y and entries[1].center.x > single.center.x and entries[1].center.y > single.center.y and entries[0].radius < single.radius, "Two icons use top-left and bottom-right; character wins type order despite being created later")
	await _hits(f, [actor, object])
	var camera := f.add_node(&"camera")
	c.edit("Camera position", func(tx: SceneTransaction) -> void: tx.set_value(camera, "position", Vector2i(10, 10)))
	entries = _cell_entries(f)
	check(entries.map(func(e: Dictionary) -> String: return e.node_id) == [actor, camera, object] and entries[2].center.x > single.center.x and entries[2].center.y < single.center.y, "Three icons add top-right in character/camera/item order")
	await _hits(f, [actor, camera, object])
	var jump := f.add_node(&"jump")
	c.edit("Jump points", func(tx: SceneTransaction) -> void:
		tx.set_value(jump, "start", Vector2i(10, 10))
		tx.set_value(jump, "end", Vector2i(14, 10)))
	entries = _cell_entries(f)
	check(entries.size() == 4 and entries[3].node_id == jump and entries[3].center.x < single.center.x and entries[3].center.y > single.center.y, "Four icons use the remaining bottom-left corner")
	await _hits(f, [actor, camera, object, jump])
	c.select("grid")
	await f.move(Vector2(5, 5))
	await frames()
	entries = _cell_entries(f)
	_pixel(f, entries[0].center, c.active.document.node(actor).props.color, "Native character remains visible at top-left")
	_pixel(f, entries[1].center, c.active.document.node(camera).props.color, "Native camera occupies bottom-right")
	_pixel(f, entries[2].center, c.active.document.node(object).props.color, "Native item occupies top-right")
	_pixel(f, single.center, Color("718db4"), "Separated icons leave the cell center clear")
	for index in 2:
		var id := f.add_node(&"object")
		c.edit("Stacked object", func(tx: SceneTransaction) -> void: tx.set_value(id, "position", Vector2i(10, 10)))
		entries = _cell_entries(f)
		check(entries.size() == 4 and entries[3].shape == &"count" and entries[3].label == "+%d" % (index + 2) and entries[2].node_id == object, "Overflow shows the remaining count while earlier same-type document order stays visible")
	# New placement shares the same type ordering and hit geometry.
	var history := c.active.history.state_id()
	var snapshot := f.snapshot(c.active.document)
	c.begin_placement("staticEntity", &"object")
	await f.move(f.cell_point(view, Vector2i(14, 10)))
	entries = _cell_entries(f, Vector2i(14, 10))
	check(entries.size() == 2 and entries[0].shape == &"item" and entries[0].node_id.is_empty() and entries[0].selected and entries[1].property == "end" and c.active.history.state_id() == history and f.snapshot(c.active.document) == snapshot, "Placement preview and committed jump share layout without changing the model/history")
	f.key(KEY_ESCAPE)
	await frames()
	check(c.placement == null and _cell_entries(f, Vector2i(14, 10)).size() == 1, "Cancel restores the original centered icon")
	var other := f.add_node(&"object")
	c.edit("Move preview neighbor", func(tx: SceneTransaction) -> void:
		tx.set_value(other, "position", Vector2i(16, 10))
		tx.set_value(other, "color", Color.GREEN))
	c.select(object)
	await f.click(f.workspace.toolbar.tool_buttons.move)
	var original := c.active.document.node(object)
	history = c.active.history.state_id()
	await f.move(f.marker_point(view, object))
	f.mouse_button(f.marker_point(view, object), true)
	await f.move(f.cell_point(view, Vector2i(16, 10)), root, Vector2.ZERO, true)
	entries = _cell_entries(f, Vector2i(16, 10))
	check(entries.map(func(e: Dictionary) -> String: return e.node_id) == [object, other] and is_same(original, c.active.document.node(object)) and c.active.history.state_id() == history, "Move preview retains document order and frozen model identity")
	f.key(KEY_ESCAPE)
	f.mouse_button(f.cell_point(view, Vector2i(16, 10)), false)
	await frames()
	check(is_same(original, c.active.document.node(object)), "Cancel preview leaves the model untouched")
	# Coincident S/E are distinct icons with distinct endpoint hit targets.
	var same := f.add_node(&"jump")
	c.edit("Same endpoint fixture", func(tx: SceneTransaction) -> void:
		tx.set_value(same, "start", Vector2i(20, 10))
		tx.set_value(same, "end", Vector2i(20, 10)))
	await f.click(f.workspace.toolbar.tool_buttons.move)
	var point := f.marker_point(view, same, "end")
	await f.move(point)
	f.mouse_button(point, true)
	await f.move(f.cell_point(view, Vector2i(21, 11)), root, Vector2.ZERO, true)
	f.mouse_button(f.cell_point(view, Vector2i(21, 11)), false)
	await frames()
	check(c.selected_node().props.start == Vector2i(20, 10) and c.selected_node().props.end == Vector2i(21, 11), "Coincident endpoints drag only the icon actually hit")
	c.undo()
	c.select(actor)
	snapshot = f.snapshot(c.active.document)
	history = c.active.history.state_id()
	await f.click(f.workspace.menu_bar.run_button)
	entries = _cell_entries(f)
	check(entries[0].node_id == actor and entries[2].node_id == object and entries[3].label == "+3", "Runtime uses the same six-icon layout")
	await f.click(f.workspace.simulation_panel.action_button("pick"))
	var start := Time.get_ticks_msec()
	while c.simulation.current_actor().is_empty() and Time.get_ticks_msec() - start < 3000: await frames(1)
	entries = _cell_entries(f)
	check(c.simulation.kernel.time == 12 and entries[0].node_id == actor and entries[2].node_id == "object_2" and entries[3].label == "+2" and f.snapshot(c.active.document) == snapshot and c.active.history.state_id() == history, "Runtime pickup recomputes icon slots and count without editing the initial scene")
	await f.click(f.workspace.menu_bar.stop_button)
	check(_cell_entries(f)[3].label == "+3" and f.snapshot(c.active.document) == snapshot, "End restores the initial stack layout")
	await f.finish("Marker layout")
