## Reproducible key-and-door task; the command writes an editor-ready project.
class_name PysimKeyDoorExample extends VerifySuite

const IMAGE_SIZE := Vector2i(384, 256)

static func create(asset: String) -> SceneDocument:
	var doc := SceneDocument.create("钥匙开门", asset, IMAGE_SIZE, Vector2.ZERO, Vector2(32, 0), 1, 1, 12, 8)
	doc.uid = "ca800000-0000-4000-8000-000000000002"
	var tx := SceneTransaction.new(doc, "Key and door example")
	var ground_cells: Dictionary[Vector2i, bool] = {}
	var wall_cells: Dictionary[Vector2i, bool] = {}
	for y in 8:
		for x in 12: ground_cells[Vector2i(x, y)] = true
		if y != 4: wall_cells[Vector2i(6, y)] = true
	var ground := SimulationFixture.terrain(tx, "ground_preset", ground_cells)
	tx.set_value(ground, "name", "地面")
	var wall := SimulationFixture.terrain(tx, "wall_preset", wall_cells)
	tx.set_value(wall, "name", "隔墙")
	tx.set_value(wall, "can_be_destroyed", false)
	var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(6, 4): true})
	tx.set_value(door, "name", "门")
	tx.set_value(door, "can_be_destroyed", false)
	var actor := SimulationFixture.node(tx, &"character")
	tx.set_value(actor, "name", "队员")
	tx.set_value(actor, "position", Vector2i(1, 6))
	tx.set_value(actor, "controller", "formatInput")
	tx.set_value(actor, "observation_level", "map")
	tx.set_value(actor, "actions", [
		{"name": "up", "quota": 1}, {"name": "down", "quota": 1},
		{"name": "left", "quota": 1}, {"name": "right", "quota": 1},
		{"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}])
	var key := SimulationFixture.node(tx, &"object")
	tx.set_value(key, "name", "钥匙")
	tx.set_value(key, "position", Vector2i(2, 1))
	var goal := SimulationFixture.node(tx, &"area")
	tx.set_value(goal, "name", "目标点")
	tx.set_value(goal, "cells", {Vector2i(10, 1): true})
	var channel := SimulationFixture.node(tx, &"signalFormatOut")
	tx.set_value(channel, "name", "到达目标")
	tx.set_value(channel, "fields", [{"key": "目标", "value": "目标点"}])
	var unlock := SimulationFixture.logic(tx, [{"type": "picked_up", "object": key}], [{"type": "open", "terrain": door}], [], 1)
	tx.set_value(unlock, "name", "拾取钥匙开门")
	var arrival := SimulationFixture.logic(tx, [{"type": "area_enter", "area": goal}], [
		{"type": "signal", "target": channel, "payload": {"fields": [{"key": "目标", "value": "目标点"}]}}])
	tx.set_value(arrival, "name", "到达目标点")
	var issues := tx.validate()
	assert(issues.is_empty(), str(issues.map(func(issue: Diagnostic) -> String: return issue.message)))
	tx.commit().apply(doc)
	return doc

static func save_project(folder: String, export_name := "key_door.simscene.json") -> Dictionary:
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var image := Image.create(IMAGE_SIZE.x, IMAGE_SIZE.y, false, Image.FORMAT_RGBA8)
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
	var loaded := ProjectStorage.load_project(folder)
	assert(loaded.manifest_ok and loaded.scenes[0].document != null)
	var path := folder.path_join(export_name)
	assert(SceneExport.save(loaded.scenes[0].document, path).is_empty())
	return {"project": folder, "uid": doc.uid, "export": path}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 1 and args[0].is_absolute_path())
	print(StrictJson.stringify(save_project(args[0])))
	quit()
