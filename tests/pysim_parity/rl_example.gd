## Reproducible fps training scene; the command writes a disposable real project.
class_name PysimRlExample extends VerifySuite

static func create(asset: String) -> SceneDocument:
	var doc := SceneDocument.create("PyTorch 射击练习", asset, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, 5, 5)
	doc.uid = "ca800000-0000-4000-8000-000000000001"
	var tx := SceneTransaction.new(doc, "RL example")
	tx.set_value("map", "interaction_rule", "fps")
	tx.set_value("map", "fps_health", 3)
	var tree := SimulationFixture.node(tx, &"behaviorTree")
	tx.set_value(tree, "root", {"type": "selector", "children": [
		{"type": "cooldown", "ticks": 1, "children": [{"type": "act", "action": "attack"}]},
		{"type": "act", "action": "wait"}]})
	for index in 2:
		var actor := SimulationFixture.node(tx, &"character")
		tx.set_value(actor, "position", Vector2i(1 + index, 2))
		tx.set_value(actor, "faction", "red" if index == 0 else "blue")
		tx.set_value(actor, "controller", "formatInput" if index == 0 else "behaviorTree")
		tx.set_value(actor, "behavior", tree if index == 1 else "")
		tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
		tx.set_value(actor, "quota", 1)
		tx.set_value(actor, "vision_range", 8)
		tx.set_value(actor, "vision_angle", 360)
		tx.set_value(actor, "independent_occupy", false)
	assert(tx.validate().is_empty())
	tx.commit().apply(doc)
	return doc

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 1 and args[0].is_absolute_path())
	var folder := args[0]
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var image := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	var source := folder.path_join("source.png")
	assert(image.save_png(source) == OK)
	var asset := ProjectStorage.import_asset(folder, source)
	assert(asset.ok)
	var doc := create(asset.relative_path)
	var snapshot := SceneSnapshot.new()
	snapshot.uid = doc.uid
	snapshot.document = doc
	assert(ProjectStorage.save_project(folder, [snapshot], doc.uid, ProjectStorage.fingerprint(folder)).ok)
	var path := folder.path_join("fps.simscene.json")
	assert(SceneExport.save(doc, path).is_empty())
	print(StrictJson.stringify({"project": folder, "uid": doc.uid, "export": path}))
	quit()
