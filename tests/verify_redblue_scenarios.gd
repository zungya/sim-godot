extends VerifySuite

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var started := Time.get_ticks_msec()
	for family: String in RedblueGenerator.FAMILIES:
		for tier: String in RedblueLayout.TIERS:
			var seen := {}
			for split: String in RedblueGenerator.SPLITS:
				var count := 500 if split == "train" else 100
				var first: int = RedblueGenerator.SPLITS[split][0]
				for seed in range(first, first + count):
					var result := RedblueGenerator.create(family, tier, split, seed)
					check(result.ok, "%s/%s/%s/%d generated: %s" % [family, tier, split, seed, result.get("error", "")])
					_validate(result, family, tier)
					check(result.layout_sha256 not in seen, "train/test layouts do not repeat, ignoring name and uid")
					seen[result.layout_sha256] = true
					if seed == first or (result.retry > 0 and seed % 50 == 0):
						var again := RedblueGenerator.create(family, tier, split, seed)
						check(SceneExport.text(result.document) == SceneExport.text(again.document), "repeated seed is byte-identical")
						if split == "train" and seed == first:
							check(SceneExport.text(result.document) == FileAccess.get_file_as_string("res://pysim/examples/redblue/%s_%s.simscene.json" % [family, tier]), "canonical example matches generator")
					if seed % 50 == 0: await frames(1)
			check(seen.size() == 600, "500 training + 100 held-out distinct layouts")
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
	print("Redblue 5400 maps checked in %.2f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	finish("Redblue scenarios")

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
	if result.roles.has("item"):
		var item: Vector2i = doc.node(result.roles.item).props.position
		var first := RedblueLayout.path(spec.side, blocked, start, item)
		var second := RedblueLayout.path(spec.side, blocked, item, goal)
		check(not first.is_empty() and not second.is_empty(), "item then evacuation is reachable")
		distance = first.size() + second.size() - 2
	else:
		var path := RedblueLayout.path(spec.side, blocked, start, goal)
		check(not path.is_empty(), "goal reachable")
		distance = path.size() - 1
	check(distance == result.statistics.shortest_path and distance >= spec.path_min and distance <= spec.path_max, "shortest path within tier range")
	check(doc.grid_size() == Vector2i(spec.side, spec.side) and red.props.observation_level == spec.observation, "fixed dimensions and observation tier")
	for id: String in result.roles.blue:
		var blue := doc.node(id)
		check(absi(start.x - blue.props.position.x) + absi(start.y - blue.props.position.y) > spec.vision + 2, "spawn neither adjacent to nor in sight of enemy")
		for point: Dictionary in blue.props.route:
			check(not RedblueLayout.path(spec.side, blocked, blue.props.position, point.cell).is_empty(), "patrol route point reachable")
	for id in doc.ids():
		var node := doc.node(id)
		if node.type == &"camera":
			check(node.props.detection_action[0].cells != node.props.detection_action[1].cells, "camera scans distinct frames")
			for frame: Dictionary in node.props.detection_action:
				check(start not in frame.cells, "spawn outside every camera frame")
				for cell: Vector2i in frame.cells:
					check(absi(cell.x - node.props.position.x) + absi(cell.y - node.props.position.y) <= 3, "camera frames remain near their physical sensor")
					check(cell.x >= 0 and cell.y >= 0 and cell.x < spec.side and cell.y < spec.side and cell not in result.witness, "frame in grid and a detection-free witness remains")
		elif node.type == &"detection":
			check(start not in node.props.cells, "spawn outside detection")
			for cell: Vector2i in node.props.cells: check(cell not in result.witness, "detection-free witness")
	check(result.statistics.guards == spec.guards and result.statistics.cameras == (spec.cameras if family == "intrusion" else 0), "family and tier entity counts")
