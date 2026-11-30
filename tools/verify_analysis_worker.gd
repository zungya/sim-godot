## Sequential full-result acceptance, separate from the quick default thread suite.
extends VerifySuite
const F := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
var worker := AnalysisWorker.new()
var folder := ""
var records: Array = []
func _init() -> void: call_deferred("_run")
func _same(name: String, doc: SceneDocument, options: Dictionary, rules: Array, custom := false) -> void:
	var stepped := SceneAnalysis.new().create_task(doc.overlay({}, []), options, rules, null, custom)
	while not stepped.done: stepped.step(12000)
	var expected := AnalysisResultWriter.save(folder.path_join(name + "-stepped.json"), stepped.result)
	stepped.release_workspace()
	worker.start(SceneAnalysis.new().create_task(doc.overlay({}, []), options, rules, null, custom))
	var result: Dictionary
	while true:
		var status := worker.poll()
		if status.done:
			result = status.result
			worker.complete()
			break
		await frames(1)
	var actual := AnalysisResultWriter.save(folder.path_join(name + "-threaded.json"), result)
	check(expected == actual, "Complete bytes agree: " + name)
	records.append({"case": name, "stepped": expected, "threaded": actual, "equal": expected == actual})
	var file := FileAccess.open(folder.path_join("comparison.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(records, "\t"))
	file.close()
	print("PASS full result ", name, " ", expected)
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 2 and args[0] in ["quality", "high", "extras"] and args[1].is_absolute_path())
	folder = args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	var rng := RandomNumberGenerator.new()
	if args[0] == "quality":
		rng.seed = 20261127
		for index in 50:
			var data := F.generate(30, 20, 6, 3, 3, rng, 1, [1, 2], true)
			for level in ["low", "medium"]: await _same("quality-%02d-%s" % [index, level], data.doc, {"intruder": data.intruder, "goal": data.goal, "strength": level}, F.rules())
	elif args[0] == "high":
		rng.seed = 20261126
		F.generate(40, 30, 8, 3, 3, rng, 1, [1, 2], false)
		var data := F.generate(40, 30, 8, 3, 3, rng, 1, [1, 2], true)
		await _same("small-high", data.doc, {"intruder": data.intruder, "goal": data.goal, "strength": "high"}, F.rules())
	else:
		rng.seed = 20261130
		var data := F.generate(12, 8, 3, 1, 1, rng, 1, [1, 2], true)
		var options := {"intruder": data.intruder, "goal": data.goal, "strength": "medium", "waypoints": [Vector2i(1, 0)]}
		await _same("dynamic-waypoints", data.doc, options, F.rules())
		await _same("dynamic-custom-only", data.doc, options, F.rules(), true)
		var doc := AnalysisFixture.document(8, 5)
		options = {"goal": Vector2i(7, 4), "waypoints": [Vector2i(3, 2)]}
		await _same("static", doc, options, [])
		await _same("static-custom-only", doc, options, [], true)
	worker.shutdown()
	finish("Analysis worker full results")

func _finalize() -> void:
	worker.shutdown()
	super._finalize()
