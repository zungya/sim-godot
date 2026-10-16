extends VerifySuite

const DIRECTIONS := {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT}

func _init() -> void: call_deferred("_run")

func _marker(f: UIFixture, id: String) -> Dictionary:
	for entry in f.workspace.map_view.scene.marker_entries():
		if entry.node_id == id: return entry
	return {}

func _outline_size(f: UIFixture, marker: Dictionary) -> Vector2i:
	var view := f.workspace.map_view
	var center: Vector2 = view.get_global_transform_with_canvas() * (MapView.ORIGIN + marker.center)
	var direction: Vector2 = DIRECTIONS[marker.facing]
	var image := root.get_texture().get_image()
	var pixels: Array[Vector2i] = []
	for along in range(3, 9):
		for across in range(-4, 5):
			var point := center + direction * along + direction.orthogonal() * across
			var color := image.get_pixelv(Vector2i(root.get_final_transform() * point))
			if color.r < 0.6 and color.g < 0.28 and color.b < 0.4: pixels.append(Vector2i(along, across))
	if pixels.is_empty(): return Vector2i.ZERO
	var bounds := Rect2i(pixels[0], Vector2i.ONE)
	for point in pixels: bounds = bounds.expand(point)
	return bounds.size

func _outline_contained(f: UIFixture, marker: Dictionary, stacked := false) -> bool:
	var view := f.workspace.map_view
	var step := view.document.cell_px() * view.zoom
	var allowed := Rect2(view.cam + Vector2(marker.cell) * step, Vector2.ONE * step * (0.5 if stacked else 1.0))
	var image := root.get_texture().get_image()
	for y in range(-10, 11):
		for x in range(-10, 11):
			var point: Vector2 = marker.center + Vector2(x, y)
			if allowed.grow(0.5).has_point(point): continue
			var screen: Vector2 = view.get_global_transform_with_canvas() * (MapView.ORIGIN + point)
			var color := image.get_pixelv(Vector2i(root.get_final_transform() * screen))
			if color.r < 0.6 and color.g < 0.28 and color.b < 0.4: return false
	return true

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var c := f.context
	var view := f.workspace.map_view
	var ids: Array[String] = []
	c.edit("Four facing directions", func(tx: SceneTransaction) -> void:
		for index in 4:
			var id := tx.add_node("dynamicEntity", &"character").id
			ids.append(id)
			tx.set_value(id, "position", Vector2i(8 + index * 2, 10))
			tx.set_value(id, "facing", DIRECTIONS.keys()[index])
			tx.set_value(id, "quota", 5)
		SceneOps.set_visible(tx, "grid", false))
	var state := view.capture_view()
	state.zoom = 1.7 # Development preview: 17 screen pixels per cell.
	state.fit = false
	state.show_coords = false
	state.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(11.5, 10.5) * 17
	view.restore_view(state)
	c.select("grid")
	await f.move(Vector2(5, 5))
	await frames()
	check(ids.all(func(id: String) -> bool: return _marker(f, id).facing == c.active.document.node(id).props.facing), "Four unselected markers use each character's actual facing at preview scale")
	for id in ids:
		if f.native:
			var size := _outline_size(f, _marker(f, id))
			check(size.x >= 4 and size.y >= 5, "Unselected 17px-cell indicator has at least a 4 by 5 pixel outline: %s %s" % [id, size])
		c.select(id)
		await frames()
		if f.native:
			var size := _outline_size(f, _marker(f, id))
			check(size.x >= 4 and size.y >= 5 and _outline_contained(f, _marker(f, id)), "Indicator stays above the selection ring and inside its cell: %s %s" % [id, size])
		c.select("grid")
		await frames()
	var solo := _marker(f, ids[3])
	var item := f.add_node(&"object")
	c.edit("Stacked facing fixture", func(tx: SceneTransaction) -> void: tx.set_value(item, "position", Vector2i(14, 10)))
	c.select(ids[3])
	await frames()
	var stacked := _marker(f, ids[3])
	check(stacked.radius < solo.radius and stacked.center.x < solo.center.x and stacked.center.y < solo.center.y, "Shared-cell character moves to its smaller top-left slot")
	if f.native:
		check(_outline_contained(f, stacked, true), "At 17px per cell the shared-cell indicator stays in its own quarter")
		var enlarged := state.duplicate()
		enlarged.zoom = 3.5
		enlarged.cam = view.size * 0.5 - MapView.ORIGIN - Vector2(11.5, 10.5) * 35
		view.restore_view(enlarged)
		await frames()
		stacked = _marker(f, ids[3])
		var size := _outline_size(f, stacked)
		check(is_equal_approx(stacked.radius, solo.radius) and size.x >= 4 and size.y >= 5 and _outline_contained(f, stacked, true), "A shared-cell glyph at double zoom retains the same indicator proportions and stays in its quarter: " + str(size))
		view.restore_view(state)
	c.select("grid")
	# Preview and runtime use the same renderer and preserve the source model.
	var snapshot := f.snapshot(c.active.document)
	var history := c.active.history.state_id()
	c.begin_placement("dynamicEntity", &"character")
	await f.move(f.cell_point(view, Vector2i(8, 12)))
	var preview: Dictionary = view.scene.marker_entries().filter(func(e: Dictionary) -> bool: return e.node_id.is_empty())[0]
	check(preview.facing == "up" and preview.selected and f.snapshot(c.active.document) == snapshot, "Placement preview shows the default facing without creating a node")
	await frames()
	if f.native:
		var size := _outline_size(f, preview)
		check(size.x >= 4 and size.y >= 5, "Placement preview retains the enlarged outlined indicator: " + str(size))
	f.key(KEY_ESCAPE)
	await f.click(f.workspace.menu_bar.run_button)
	await f.click(f.workspace.simulation_panel.action_button("right"))
	for index in range(1, 4): await f.click(f.workspace.simulation_panel.action_button("wait"))
	var started := Time.get_ticks_msec()
	while c.simulation.current_actor().is_empty() and Time.get_ticks_msec() - started < 3000: await frames(1)
	await frames()
	check(_marker(f, ids[0]).facing == "right" and c.simulation.kernel.time == 12 and f.snapshot(c.active.document) == snapshot and c.active.history.state_id() == history, "Runtime action changes the displayed facing without changing the initial scene or history")
	if f.native:
		var size := _outline_size(f, _marker(f, ids[0]))
		check(size.x >= 4 and size.y >= 5, "Runtime facing remains visible above selection at preview scale")
	await f.click(f.workspace.menu_bar.stop_button)
	check(_marker(f, ids[0]).facing == "up", "End restores the initial facing")
	await f.finish("Character indicator")
