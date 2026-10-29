## Validated runtime fixtures and disposable on-disk projects shared by interface suites.
class_name SimulationFixture extends RefCounted

const ASSET := "assets/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png"
const ACTIONS := [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}, {"name": "destroy"}, {"name": "jump"}]

static func node(tx: SceneTransaction, type: StringName) -> String:
	return tx.add_node(NodeTypes.item_parent(type), type).id

static func create(positions: Array, build: Callable, quotas: Array = [], controllers: Array = []) -> SceneDocument:
	var doc := SceneDocument.create("Interface", ASSET, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, 16, 16)
	var tx := SceneTransaction.new(doc, "Interface fixture")
	for index in positions.size():
		var id := node(tx, &"character")
		tx.set_value(id, "position", positions[index])
		tx.set_value(id, "actions", ACTIONS)
		if not quotas.is_empty(): tx.set_value(id, "quota", quotas[index])
		if not controllers.is_empty():
			if controllers[index] == "behaviorTree": BehaviorFixture.assign(tx, id)
			else: tx.set_value(id, "controller", controllers[index])
	build.call(tx)
	var errors := tx.validate()
	assert(errors.is_empty(), str(errors.map(func(issue: Diagnostic) -> String: return issue.message)))
	tx.commit().apply(doc)
	return doc

static func terrain(tx: SceneTransaction, kind: String, cells: Dictionary) -> String:
	var id := node(tx, &"terrain")
	SceneOps.set_terrain_kind(tx, id, kind)
	tx.set_value(id, "cells", cells)
	return id

static func signal_text(tx: SceneTransaction, text: String) -> Dictionary:
	var channel := ""
	var view := tx.preview()
	for id in view.ids():
		var item := view.node(id)
		if item.type == &"signalFormatOut" and item.props.fields == [{"key": "text", "value": ""}]:
			channel = id
			break
	if channel.is_empty():
		channel = node(tx, &"signalFormatOut")
		tx.set_value(channel, "fields", [{"key": "text", "value": ""}])
	return {"type": "signal", "target": channel, "payload": {"fields": [{"key": "text", "value": text}]}}

static func logic(tx: SceneTransaction, when: Array, actions: Array, conditions: Array = [], max_runs := 0) -> String:
	var id := node(tx, &"rule")
	tx.set_value(id, "when", when)
	tx.set_value(id, "conditions", conditions)
	tx.set_value(id, "actions", actions)
	tx.set_value(id, "max_runs", max_runs)
	return id

static func listen(tx: SceneTransaction, rule_id: String, timing: Dictionary) -> void:
	var rows: Array = tx.preview().node(rule_id).props.when.duplicate(true)
	rows.append(timing)
	tx.set_value(rule_id, "when", rows)

static func act(kernel: Simulation, choices: Dictionary) -> void:
	for id in kernel.waiting.duplicate(): assert(kernel.submit(id, choices[id] if choices.has(id) else "wait"))
	kernel.advance_to(kernel.time + 6000)

static func project(suite: VerifySuite, documents: Array[SceneDocument]) -> String:
	var folder := suite.temp_dir("sim_interface_project")
	var source := suite.temp_dir("sim_interface_image").path_join("source.png")
	var image := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	assert(image.save_png(source) == OK)
	var asset := ProjectStorage.import_asset(folder, source)
	assert(asset.ok)
	var snapshots: Array[SceneSnapshot] = []
	for doc in documents:
		var tx := SceneTransaction.new(doc, "Fixture asset")
		tx.set_value("image", "path", asset.relative_path)
		assert(tx.validate().is_empty())
		var edit := tx.commit()
		if edit != null: edit.apply(doc)
		var snapshot := SceneSnapshot.new()
		snapshot.uid = doc.uid
		snapshot.document = doc
		snapshots.append(snapshot)
	assert(ProjectStorage.save_project(folder, snapshots, documents[0].uid, ProjectStorage.fingerprint(folder)).ok)
	return folder
