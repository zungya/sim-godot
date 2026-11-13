## Optional transport benchmark: overlapping non-exclusive ground layers make a legal large hello.
extends VerifySuite

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 1 and args[0].is_absolute_path())
	var folder := args[0]
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var image := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	var source := folder.path_join("source.png")
	assert(image.save_png(source) == OK)
	var asset := ProjectStorage.import_asset(folder, source)
	assert(asset.ok)
	var doc := SceneDocument.create("Transport large hello", asset.relative_path, Vector2i(100, 100), Vector2.ZERO, Vector2(100, 0), 100, 1, 100, 100)
	doc.uid = "ca800000-0000-4000-8000-000000000003"
	var tx := SceneTransaction.new(doc, "Large hello benchmark")
	var cells: Dictionary[Vector2i, bool] = {}
	for y in 100:
		for x in 100: cells[Vector2i(x, y)] = true
	for index in 16:
		var ground := SimulationFixture.terrain(tx, "ground_preset", cells)
		tx.set_value(ground, "independent_occupy", false)
	var actor := SimulationFixture.node(tx, &"character")
	tx.set_value(actor, "controller", "formatInput")
	tx.set_value(actor, "vision_range", 1)
	tx.set_value(actor, "actions", [{"name": "wait", "quota": 1}])
	var issues := tx.validate()
	assert(issues.is_empty(), str(issues.map(func(issue: Diagnostic) -> String: return issue.message)))
	tx.commit().apply(doc)
	var snapshot := SceneSnapshot.new()
	snapshot.uid = doc.uid
	snapshot.document = doc
	assert(ProjectStorage.save_project(folder, [snapshot], doc.uid, ProjectStorage.fingerprint(folder)).ok)
	var path := folder.path_join("large.simscene.json")
	assert(SceneExport.save(doc, path).is_empty())
	print(StrictJson.stringify({"project": folder, "uid": doc.uid, "export": path}))
	quit()
