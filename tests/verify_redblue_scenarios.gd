extends VerifySuite

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var started := Time.get_ticks_msec()
	var maps_checked := 0
	for family: String in RedblueGenerator.FAMILIES:
		for tier: String in RedblueLayout.TIERS:
			var seen := {}
			var positions := {}
			var distances := {}
			for split: String in RedblueGenerator.SPLITS:
				var range_spec: Dictionary = RedblueGenerator.SPLITS[split]
				var count: int = range_spec.count
				var first: int = range_spec.first
				var detours := 0
				for seed in range(first, first + count):
					var result := RedblueGenerator.create(family, tier, split, seed)
					check(result.ok, "%s/%s/%s/%d generated: %s" % [family, tier, split, seed, result.get("error", "")])
					_validate(result, family, tier)
					check(result.layout_sha256 not in seen, "%s/%s: %s/%d repeats %s" % [family, tier, split, seed, seen.get(result.layout_sha256, "")])
					seen[result.layout_sha256] = "%s/%d" % [split, seed]
					if split == "train":
						positions[StrictJson.stringify([result.statistics.start, result.statistics.goal, result.statistics.item])] = true
						distances[result.statistics.shortest_path] = true
					if result.statistics.detour_steps > 0: detours += 1
					if seed == first or (result.retry > 0 and seed % 50 == 0):
						var again := RedblueGenerator.create(family, tier, split, seed)
						check(SceneExport.text(result.document) == SceneExport.text(again.document), "repeated seed is byte-identical")
					if split == "train" and seed == RedblueGenerator.EXAMPLE_SEEDS[family][tier]:
						check(SceneExport.text(result.document) == FileAccess.get_file_as_string("res://pysim/examples/redblue/%s_%s.simscene.json" % [family, tier]), "canonical example matches generator")
					if seed % 50 == 0: await frames(1)
				if family == "intrusion": check(float(detours) / count >= (0.1 if tier == "easy" else 0.3), "%s/%s: detectors require detours in enough maps" % [tier, split])
			check(positions.size() >= 100 and distances.size() >= 5, "training task positions and distances are diverse")
			check(seen.size() == 700, "500 train + 100 validation + 100 test distinct layouts")
			maps_checked += seen.size()
	_variants()
	var sample := RedblueGenerator.create("pursuit", "easy", "train", 0)
	var projection := SceneExport.encode(sample.document)
	projection.uid = "other"
	projection.name = "other"
	for node: Dictionary in projection.nodes:
		if "name" in node.properties: node.properties.name = "other"
		if "route" in node.properties:
			for point: Dictionary in node.properties.route: point.wait += 1
	check(RedblueGenerator.layout_digest(projection) == sample.layout_sha256, "metadata and patrol waiting do not inflate layout uniqueness")
	var folder := temp_dir("redblue_batch")
	var first_run := RedblueGenerator.generate("intrusion", "medium", "test", 1000000, 3, folder, true)
	check(first_run.ok, "batch export and editor projects")
	var second := RedblueGenerator.generate("intrusion", "medium", "test", 1000000, 3, temp_dir("redblue_repeat"))
	check(second.ok, "repeat batch")
	for entry: Dictionary in first_run.manifest.maps:
		var path := folder.path_join(entry.file)
		check(FileAccess.get_sha256(path) == entry.sha256, "manifest file digest")
		check(entry.sha256 == second.manifest.maps[first_run.manifest.maps.find(entry)].sha256, "batch seed bytes independent of project switch")
		var loaded := ProjectStorage.load_project(folder.path_join(entry.project))
		check(loaded.manifest_ok and loaded.scenes.size() == 1 and loaded.scenes[0].document != null, "generated project loads without error")
		check(SceneExport.text(loaded.scenes[0].document) == FileAccess.get_file_as_string(path), "project export roundtrip")
	check(first_run.manifest.summary.unique_ratio == 1.0 and first_run.manifest.summary.distributions.shortest_path.size() > 0, "manifest distributions")
	for args in [["unknown", "easy", "train", 0], ["intrusion", "wrong", "train", 0], ["intrusion", "easy", "other", 0], ["intrusion", "easy", "train", 1000000], ["intrusion", "easy", "test", 0], ["assault", "hard", "train", -1]]:
		check(not RedblueGenerator.create(args[0], args[1], args[2], args[3]).ok, "invalid generator input rejected")
	check(not RedblueGenerator.generate("pursuit", "easy", "train", 0, 0, folder).ok, "invalid count rejected")
	check(not RedblueGenerator.generate("pursuit", "easy", "train", 999999, 2, folder).ok, "seed interval cannot cross split")
	check(not RedblueGenerator.generate("pursuit", "easy", "train", 0, 1, "relative").ok, "relative path rejected")
	check(not RedblueGenerator.generate("pursuit", "easy", "train", 0, 1, folder).ok, "existing files never overwritten")
	var ui := UIFixture.new(self)
	await ui.start(false)
	ui.workspace.project_controller.open(folder.path_join(first_run.manifest.maps[0].project))
	await frames()
	check(ui.context.active != null and not ui.context.active.is_broken() and not ui.context.is_project_dirty(), "generated project opens cleanly in editor")
	check(ui.row("character") != null and ui.context.diagnostics.all().all(func(issue: Diagnostic) -> bool: return issue.severity != &"error"), "generated nodes and basemap are usable in editor")
	ui.application.queue_free()
	await frames()
	print("Redblue v%d: %d maps checked in %.2f s" % [RedblueGenerator.VERSION, maps_checked, (Time.get_ticks_msec() - started) / 1000.0])
	finish("Redblue scenarios")

func _spatial_baseline(result: Dictionary) -> Dictionary:
	var scene := SceneExport.encode(result.document)
	var changed_areas: Array = result.roles.get("wander_areas", {}).values()
	scene.erase("uid")
	scene.erase("name")
	scene.nodes = scene.nodes.filter(func(node: Dictionary) -> bool: return node.id not in changed_areas)
	for node: Dictionary in scene.nodes:
		if node.id in result.roles.blue:
			for field in ["route", "route_mode", "wander_area", "wander_inertia"]: node.properties.erase(field)
		elif node.type == "behaviorTree":
			node.properties.root.children.pop_back()
	return scene

func _validate_wander(result: Dictionary, guard: SceneNode, center: Vector2i, radius: int) -> void:
	var doc: SceneDocument = result.document
	var area := doc.node(result.roles.wander_areas[guard.id])
	var cells: Dictionary = area.props.cells
	var walls: Dictionary = doc.node("terrain_2").props.cells
	check(guard.props.wander_area == area.id and guard.props.wander_inertia == 65 and guard.props.route.is_empty(), "wander guard references only its own area and uses 65% inertia")
	check(cells.size() > 1 and guard.props.position in cells, "wander area contains the spawn and allows movement")
	check(cells.keys().all(func(cell: Vector2i) -> bool: return cell not in walls and RedblueLayout.manhattan(cell, center) <= radius), "wander area stays in free cells near its center")
	var pending: Array = [guard.props.position]
	var reached: Dictionary = {guard.props.position: true}
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		for direction: Vector2i in RedblueLayout.DIRECTIONS:
			var next := cell + direction
			if next in cells and next not in reached:
				reached[next] = true
				pending.append(next)
	check(reached.size() == cells.size(), "wander area connects every cell to the spawn")

func _variants() -> void:
	for family: String in RedblueGenerator.FAMILIES:
		for tier: String in RedblueLayout.TIERS:
			for split: String in RedblueGenerator.SPLITS:
				var seed: int = RedblueGenerator.EXAMPLE_SEEDS[family][tier] if split == "train" else RedblueGenerator.SPLITS[split].first
				var patrol := RedblueGenerator.create(family, tier, split, seed)
				var uids := {patrol.document.uid: true}
				for variant in ["loop", "wander"]:
					var result := RedblueGenerator.create(family, tier, split, seed, variant)
					check(result.ok, "%s/%s/%s/%s generated" % [family, tier, split, variant])
					if not result.ok: continue
					var doc: SceneDocument = result.document
					check(doc.uid not in uids and result.roles.variant == variant, "variant has its own stable identity")
					uids[doc.uid] = true
					check(_spatial_baseline(patrol) == _spatial_baseline(result) and result.layout_sha256 == patrol.layout_sha256 and result.statistics == patrol.statistics and result.witness == patrol.witness, "variant preserves the full base scene and combat branches")
					var again := RedblueGenerator.create(family, tier, split, seed, variant)
					check(SceneExport.text(doc) == SceneExport.text(again.document), "variant geometry is byte deterministic")
					var goal: Vector2i = doc.node(result.roles.goal).props.cells.keys()[0]
					var walls: Dictionary = doc.node("terrain_2").props.cells
					for id: String in result.roles.blue:
						var guard := doc.node(id)
						var root: Dictionary = doc.node(guard.props.behavior).props.root
						if variant == "loop":
							var points: Array = guard.props.route.map(func(row: Dictionary) -> Vector2i: return row.cell)
							check(root.children[-1].type == "patrol" and guard.props.route_mode == "loop" and points.size() == 4 and points.all(func(point: Vector2i) -> bool: return points.count(point) == 1), "loop guard patrols four distinct waypoints in cyclic mode")
							check(points.all(func(point: Vector2i) -> bool: return not RedblueLayout.path(doc.grid_size().x, walls, guard.props.position, point).is_empty()), "loop waypoints are reachable")
						else:
							check(root.children[-1].type == "wander", "wander guard uses the wander idle branch")
							_validate_wander(result, guard, goal if family == "assault" else guard.props.position, 4 if family == "assault" else 3)
					if split == "train" and tier == "easy":
						check(SceneExport.text(doc) == FileAccess.get_file_as_string("res://pysim/examples/redblue/%s_easy_%s.simscene.json" % [family, variant]), "variant canonical example matches generator")
	var default_dir := temp_dir("redblue_default")
	var patrol_dir := temp_dir("redblue_patrol")
	var default_run := RedblueGenerator.generate("assault", "easy", "train", 0, 2, default_dir)
	var explicit := RedblueGenerator.generate("assault", "easy", "train", 0, 2, patrol_dir, false, "patrol")
	check(default_run.ok and explicit.ok and FileAccess.get_file_as_bytes(default_dir.path_join("manifest.json")) == FileAccess.get_file_as_bytes(patrol_dir.path_join("manifest.json")), "omitted and explicit patrol produce identical manifests")
	for variant in ["loop", "wander"]:
		var folder := temp_dir("redblue_" + variant)
		var generated := RedblueGenerator.generate("assault", "easy", "train", 0, 2, folder, true, variant)
		check(generated.ok and generated.manifest.variant == variant and generated.manifest.generator_version == 3, "manifest records the selected variant on v3")
		for index in generated.manifest.maps.size():
			var entry: Dictionary = generated.manifest.maps[index]
			check(entry.variant == variant and entry.roles.variant == variant and entry.layout_sha256 == default_run.manifest.maps[index].layout_sha256, "variant entry has paired layout digest and its own identity")
			var project := ProjectStorage.load_project(folder.path_join(entry.project))
			check(SceneExport.text(project.scenes[0].document) == FileAccess.get_file_as_string(folder.path_join(entry.file)), "variant project and standalone export roundtrip")

func _validate(result: Dictionary, family: String, tier: String) -> void:
	var doc: SceneDocument = result.document
	var spec: Dictionary = RedblueLayout.TIERS[tier]
	var tx := SceneTransaction.new(doc, "Verify generated document")
	check(tx.validate().is_empty(), "all generated nodes pass transaction validation")
	var red := doc.node(result.roles.red)
	var start: Vector2i = red.props.position
	var blocked: Dictionary = doc.node("terrain_2").props.cells
	var goal: Vector2i = doc.node(result.roles.goal).props.cells.keys()[0]
	var distance := 0
	var targets: Array[Vector2i] = []
	if result.roles.has("item"):
		var item: Vector2i = doc.node(result.roles.item).props.position
		targets.append(item)
		check(RedblueLayout.manhattan(start, item) >= spec.min_separation and RedblueLayout.manhattan(goal, item) >= spec.min_separation, "item is separated from spawn and goal")
		var first := RedblueLayout.path(spec.side, blocked, start, item)
		var second := RedblueLayout.path(spec.side, blocked, item, goal)
		check(not first.is_empty() and not second.is_empty(), "item then evacuation is reachable")
		distance = first.size() + second.size() - 2
	else:
		var path := RedblueLayout.path(spec.side, blocked, start, goal)
		check(not path.is_empty(), "goal reachable")
		distance = path.size() - 1
	targets.append(goal)
	check(RedblueLayout.manhattan(start, goal) >= spec.min_separation, "goal separated from spawn")
	check(result.statistics.start == [start.x, start.y] and result.statistics.goal == [goal.x, goal.y], "position statistics match document")
	check(distance == result.statistics.shortest_path and distance >= spec.path_min and distance <= spec.path_max, "shortest path within tier range")
	check(doc.grid_size() == Vector2i(spec.side, spec.side), "fixed dimensions by tier")
	check(red.props.observation_level == "map", "red uses map observation in every tier")
	var avoided := blocked.duplicate()
	var frame_counts: Array = []
	var detection_counts: Array = []
	for id: String in result.roles.blue:
		var blue := doc.node(id)
		if family == "assault": check(RedblueLayout.manhattan(blue.props.position, goal) <= 3, "assault home is near objective")
		check(blue.props.position.distance_squared_to(start) > (spec.vision + 1) * (spec.vision + 1), "guards outside red's initial visibility radius")
		check(absi(start.x - blue.props.position.x) + absi(start.y - blue.props.position.y) > spec.vision + 2, "spawn neither adjacent to nor in sight of enemy")
		for point: Dictionary in blue.props.route:
			check(not RedblueLayout.path(spec.side, blocked, blue.props.position, point.cell).is_empty(), "patrol route point reachable")
	for id in doc.ids():
		var node := doc.node(id)
		if node.type == &"camera":
			check(node.props.detection_action[0].cells != node.props.detection_action[1].cells, "camera scans distinct frames")
			for frame: Dictionary in node.props.detection_action:
				check(frame.cells.size() >= 2, "camera scans multiple cells in each frame")
				frame_counts.append(frame.cells.size())
				avoided.merge(frame.cells)
				check(start not in frame.cells, "spawn outside every camera frame")
				for cell: Vector2i in frame.cells:
					check(absi(cell.x - node.props.position.x) + absi(cell.y - node.props.position.y) <= 3, "camera frames remain near their physical sensor")
					check(cell.x >= 0 and cell.y >= 0 and cell.x < spec.side and cell.y < spec.side and cell not in result.witness, "frame in grid and a detection-free witness remains")
		elif node.type == &"detection":
			check(node.props.cells.size() >= 2, "detection area covers multiple cells")
			detection_counts.append(node.props.cells.size())
			avoided.merge(node.props.cells)
			check(start not in node.props.cells, "spawn outside detection")
			for cell: Vector2i in node.props.cells: check(cell not in result.witness, "detection-free witness")
	var safe := RedblueLayout.itinerary(spec.side, avoided, start, targets)
	check(not safe.is_empty() and safe.size() - 1 == result.statistics.safe_path, "safe shortest route avoids the union of every detector frame")
	check(safe.size() - 1 + int(result.roles.has("item")) == result.statistics.completion_ticks and result.statistics.completion_ticks < spec.limit_ticks, "safe route including pick completes before deadline")
	check(result.statistics.detour_steps == result.statistics.safe_path - distance, "detour statistics match both shortest routes")
	check(result.statistics.camera_frame_cells == frame_counts and result.statistics.detection_cells == detection_counts, "every detector size is recorded")
	check(result.statistics.guards == spec.guards and result.statistics.cameras == (spec.cameras if family == "intrusion" else 0), "family and tier entity counts")
