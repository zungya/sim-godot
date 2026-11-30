extends VerifySuite
const F := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
var worker := AnalysisWorker.new()
func _init() -> void: call_deferred("_run")
func _result() -> Dictionary:
	var start := Time.get_ticks_msec()
	while true:
		var state := worker.poll()
		check(worker.pending_count() > 0, "A running job remains owned")
		if state.done:
			var result: Dictionary = state.result
			worker.complete()
			return result
		check(Time.get_ticks_msec() - start < 15000, "Thread finishes without a stalled coroutine")
		await frames(1)
	return {}
func _same(doc: SceneDocument, options: Dictionary, rules: Array, custom := false) -> void:
	var expected := SceneAnalysis.new().create_task(doc, options, rules, null, custom)
	while not expected.done: expected.step(12000)
	if rules.is_empty():
		var original := SceneAnalysis.new().custom_route(doc, options) if custom else SceneAnalysis.new().analyse(doc, options)
		check(expected.result == original, "Static task preserves the synchronous public API, including custom routes")
	var folder := temp_dir("thread_result")
	var hash := AnalysisResultWriter.save(folder.path_join("stepped.json"), expected.result)
	expected.release_workspace()
	worker.start(SceneAnalysis.new().create_task(doc.overlay({}, []), options, rules, null, custom))
	var actual := await _result()
	check(hash == AnalysisResultWriter.save(folder.path_join("threaded.json"), actual), "Thread and stepped full results are byte-identical")
func _cancel(doc: SceneDocument, options: Dictionary, rules: Array) -> void:
	var task := SceneAnalysis.new().create_task(doc.overlay({}, []), options, rules)
	worker.start(task)
	await frames(2)
	var start := Time.get_ticks_usec()
	worker.cancel()
	while worker.pending_count() > 0:
		worker.collect()
		check(Time.get_ticks_usec() - start < 1000000, "Cancellation reclaims the thread within one second")
		await frames(1)
	check(worker.poll().is_empty(), "Cancelled result is never published")
func _run() -> void:
	var doc := AnalysisFixture.document(8, 6)
	for custom in [false, true]: await _same(doc, {"goal": Vector2i(7, 5), "waypoints": [Vector2i(3, 2)]}, [], custom)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	for index in 20:
		var data := AnalysisFixture.random_scene(rng, 4, 3, 0.25)
		var options := {"goal": data.goal, "response_time": index % 3}
		var task := SceneAnalysis.new().create_task(data.document, options, data.rules)
		var folder := temp_dir("thread_static")
		check(AnalysisResultWriter.save(folder.path_join("task.json"), task.run()) == AnalysisResultWriter.save(folder.path_join("sync.json"), SceneAnalysis.new().analyse(data.document, options, data.rules)), "Static cooperative task preserves synchronous operation order")
	for index in 3:
		var data := F.generate(10, 8, 3, 1, 1, rng, 1, [1, 2], true)
		await _same(data.doc, {"intruder": data.intruder, "goal": data.goal, "strength": "low"}, F.rules())
		await _same(data.doc, {"intruder": data.intruder, "goal": data.goal, "waypoints": [Vector2i(1, 0)], "strength": "low"}, F.rules(), true)
	var large := F.generate(40, 30, 8, 3, 3, rng, 1, [1, 2], true)
	var schema_before := StrictJson.stringify(SceneExport.schema())
	worker.start(SceneAnalysis.new().create_task(large.doc.overlay({}, []), {"intruder": large.intruder, "goal": large.goal, "time_limit": 10000}, F.rules()))
	for index in 30:
		check(NodeTypes.is_valid_id("character_1") and not NodeTypes.is_valid_id("bad/id") and NodeTypes.spec(&"character", "name").check("守卫").is_empty() and StrictJson.parse(StrictJson.stringify({"control": "\u0001"})).ok, "Main-thread forms and shared regex reads remain valid during worker validation")
		check(schema_before == StrictJson.stringify(SceneExport.schema()), "Static registries remain unchanged during analysis")
		await frames(1)
	worker.cancel()
	worker.shutdown()
	for rules in [[], F.rules()]: await _cancel(large.doc, {"intruder": large.intruder, "goal": large.goal, "time_limit": 10000}, rules)
	worker.start(SceneAnalysis.new().create_task(large.doc.overlay({}, []), {"intruder": large.intruder, "goal": large.goal, "time_limit": 10000}, F.rules()))
	await frames(2)
	worker.cancel()
	worker.start(SceneAnalysis.new().create_task(doc.overlay({}, []), {"goal": Vector2i(7, 5)}, []))
	check((await _result()) == SceneAnalysis.new().analyse(doc, {"goal": Vector2i(7, 5)}), "Immediate restart waits for retirement and publishes only the new result")
	var pending := SceneAnalysis.new().create_task(doc, {"goal": Vector2i(7, 5)}, [])
	pending.request_cancel()
	check(not pending.done and not pending.cancelled, "Request only sets the cancellation flag")
	pending.step()
	check(pending.done and pending.cancelled and pending.result.is_empty(), "Driver consumes a pre-start cancellation")
	var cache := AnalysisTimelineCache.new()
	var snap := doc.overlay({}, [])
	var timeline := AnalysisTimeline.new()
	timeline.horizon = 10
	cache.store(snap, "character", timeline)
	check(cache.lookup(doc, "character", 10) == timeline, "Snapshot shares frozen identities with the live map")
	var tx := SceneTransaction.new(doc, "Edit while reading snapshot")
	tx.set_value("character", "name", "Live edit")
	tx.commit().apply(doc)
	check(snap.node("character").props.name != doc.node("character").props.name and cache.lookup(doc, "character", 10) == null and cache.lookup(snap, "character", 10) == timeline, "Editing the live map cannot mutate a worker snapshot or validate a stale cache")
	cache.clear()
	check(cache.lookup(snap, "character", 10) == null, "Cache clear is synchronized")
	worker.shutdown()
	check(worker.pending_count() == 0, "Shutdown joins every retired thread")
	finish("Analysis thread")

func _finalize() -> void:
	worker.shutdown()
	super._finalize()
