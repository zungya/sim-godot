## Optional sequential AC4.7(c)/AC4.13 measurements, never part of default verification.
extends SceneTree
const F := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
const C := preload("res://tests/helpers/analysis_chasing_fixture.gd")
const D := preload("res://tests/helpers/analysis_dense_fixture.gd")
const Comparison := preload("res://tests/helpers/analysis_objective_comparison.gd")
var _watch := VerifySuite.ErrorWatch.new()
var _snapshot_path := ""
var _snapshot_root := ""
var _levels: Array[String] = ["low", "medium", "high"]
var _output_directory := "res://.godot/analyse-phase-4a"
var _time_limit := 0

func _init() -> void:
	OS.add_logger(_watch)
	call_deferred("_run")

func _process(_delta: float) -> bool:
	if not _watch.error.is_empty():
		printerr(_watch.error)
		quit(1)
	return false

func _drive(task: AnalysisTask) -> Dictionary:
	while not task.done:
		task.step(12000)
		if not _watch.error.is_empty():
			printerr(_watch.error)
			quit(1)
			return {}
	return task.result

func _revision() -> Dictionary:
	var output: Array = []
	OS.execute("git", ["rev-parse", "HEAD"], output)
	var hashes := {}
	var dir := DirAccess.open("res://editor/core/analysis")
	for name in dir.get_files():
		if name.ends_with(".gd"): hashes["editor/core/analysis/" + name] = FileAccess.get_file_as_string("res://editor/core/analysis/" + name).sha256_text()
	for name in DirAccess.get_files_at("res://editor/core/analysis/types"):
		if name.ends_with(".gd"): hashes["editor/core/analysis/types/" + name] = FileAccess.get_file_as_string("res://editor/core/analysis/types/" + name).sha256_text()
	for path in ["tools/measure_analysis_dynamic.gd", "tests/helpers/analysis_dynamic_fixture.gd", "tests/helpers/analysis_chasing_fixture.gd", "tests/helpers/analysis_dense_fixture.gd", "tests/helpers/analysis_objective_comparison.gd",
		"editor/core/sim/behavior_navigation.gd", "editor/core/sim/behavior_runtime.gd", "editor/core/sim/simulation.gd",
		"pysim/src/pysim/behavior.py", "pysim/src/pysim/kernel.py"]:
		hashes[path] = FileAccess.get_file_as_string("res://" + path).sha256_text()
	return {"revision": String(output[0]).strip_edges(), "source_hashes": hashes}

func _save(name: String, data: Dictionary) -> void:
	var path := _output_directory.path_join(name + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(data, "\t"))
	print("artifact ", ProjectSettings.globalize_path(path))

func _measure(data: Dictionary, strength: String) -> Dictionary:
	var options := {"intruder": data.intruder, "goal": data.goal, "strength": strength}
	if _time_limit > 0: options.time_limit = _time_limit
	var task := SceneAnalysis.new().create_task(data.doc, options, F.rules())
	var start := Time.get_ticks_usec()
	var result := _drive(task)
	var wall := Time.get_ticks_usec() - start
	var paths := {}
	for mode in AnalysisTask.MODES:
		var path := AnalysisFixture.labelled(result, mode) if result.get("ok", false) else {}
		paths[mode] = {"ok": not path.is_empty()}
		if not path.is_empty(): paths[mode].merge({"ticks": path.ticks, "pd": path.pd, "pi": path.pi, "cdp": path.cdp, "events": path.events.size(), "objective": AnalysisObjective.measured(mode, path, task.settings)})
	var report := {"strength": strength, "ok": result.get("ok", false), "horizon": result.get("time_limit", 0),
		"wall_usec": wall, "timings_usec": task.timings, "corrections": result.get("corrections", {}),
		"reviews": task.review_count, "searches": task.search_count, "max_step_usec": task.max_step_usec,
		"max_non_kernel_step_usec": task.max_non_kernel_step_usec, "max_analysis_step_usec": task.max_analysis_step_usec, "max_kernel_usec": task.max_kernel_usec,
		"max_init_usec": task.max_init_usec, "max_analysis_step_phase": task.get("max_analysis_step_phase"), "max_step_phase": task.get("max_step_phase"), "memory_peak_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),
		"paths": paths, "repair_log": result.get("repair_log", []), "corridor": result.get("corridor", {}), "scale": result.get("scale", 0), "warnings": result.get("warnings", []), "failures": result.get("failures", []).size()}
	if not _snapshot_path.is_empty():
		var file := FileAccess.open(_snapshot_path, FileAccess.WRITE)
		assert(file != null, "Cannot write analysis reference")
		_write_value(file, result)
		file.store_string("\n")
		file.close()
		file = FileAccess.open(_snapshot_path + ".simscene.json", FileAccess.WRITE)
		assert(file != null)
		file.store_string(SceneExport.text(data.doc))
		file.close()
	return report

## Stream the complete result without constructing another copy of large frame arrays.
func _write_value(file: FileAccess, value: Variant) -> void:
	if value is Vector2i:
		file.store_string("[%d,%d]" % [value.x, value.y])
	elif value is Dictionary:
		file.store_string("{")
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		for index in keys.size():
			if index > 0: file.store_string(",")
			file.store_string(StrictJson.stringify(str(keys[index])) + ":")
			_write_value(file, value[keys[index]])
		file.store_string("}")
	elif value is Array or value is PackedInt32Array or value is PackedStringArray:
		file.store_string("[")
		for index in value.size():
			if index > 0: file.store_string(",")
			_write_value(file, value[index])
		file.store_string("]")
	elif value is Diagnostic:
		_write_value(file, {"severity": str(value.severity), "code": value.code, "message": value.message,
			"scene_uid": value.scene_uid, "node_id": value.node_id, "file": value.file, "line": value.line, "field": value.field})
	else: file.store_string(StrictJson.stringify(value))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for argument: String in args.duplicate():
		if not argument.begins_with("--"): continue
		var value := argument.get_slice("=", 1)
		if argument.begins_with("--snapshot="):
			_snapshot_path = value
		elif argument.begins_with("--snapshot-root="):
			_snapshot_root = value
		elif argument.begins_with("--output-dir="):
			_output_directory = value
		elif argument.begins_with("--levels="):
			_levels.assign(value.split(","))
			assert(not _levels.is_empty() and _levels.all(func(level: String) -> bool: return level in ["low", "medium", "high"]))
		elif argument.begins_with("--time-limit="):
			assert(value.is_valid_int() and value.to_int() > 0 and value.to_int() <= 100000)
			_time_limit = value.to_int()
		else:
			printerr("Unknown measurement argument: " + argument)
			quit(2)
			return
		args.remove_at(args.find(argument))
	for path in [_snapshot_path, _snapshot_root]:
		if path.is_empty(): continue
		assert(path.is_absolute_path(), "Snapshot path must be absolute")
		assert(DirAccess.make_dir_recursive_absolute(path if path == _snapshot_root else path.get_base_dir()) == OK)
	assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output_directory)) == OK)
	var rng := RandomNumberGenerator.new()
	if args.size() == 3 and args[0] == "benchmark" and args[1] in ["small", "large"] and args[2] in ["low", "medium", "high"]:
		rng.seed = 20261126
		# Consume the probe's patrol-only map first, then its reactive small and large maps.
		F.generate(40, 30, 8, 3, 3, rng, 1, [1, 2], false)
		var small := F.generate(40, 30, 8, 3, 3, rng, 1, [1, 2], true)
		var large := F.generate(100, 100, 10, 9, 8, rng, 1, [1, 2], true)
		var result := _measure(small if args[1] == "small" else large, args[2])
		result.merge(_revision())
		print(JSON.stringify(result))
		_save("benchmark-%s-%s" % [args[1], args[2]], result)
	elif args.size() == 1 and args[0] in ["quality", "chasing", "dense-tuning", "dense-acceptance"]:
		var chasing: bool = args[0] == "chasing"
		var dense: bool = args[0].begins_with("dense-")
		var count := D.COUNT if dense else (C.COUNT if chasing else 50)
		var seed := (D.TUNING_SEED if args[0] == "dense-tuning" else D.ACCEPTANCE_SEED) if dense else (C.SEED if chasing else 20261127)
		rng.seed = seed
		var rows: Array = []
		var totals := {}
		for strength in _levels:
			totals[strength] = {"usec": 0, "modes": {}}
			for mode in AnalysisTask.MODES: totals[strength].modes[mode] = {"successes": 0, "pd_sum": 0.0}
		for trial in count:
			var data := D.generate(rng) if dense else C.generate(rng, trial) if chasing else F.generate(30, 20, 6, 3, 3, rng, 1, [1, 2], true)
			var levels := {}
			for strength in _levels:
				if not _snapshot_root.is_empty(): _snapshot_path = _snapshot_root.path_join("map-%02d-%s.json" % [trial, strength])
				var result := _measure(data, strength)
				levels[strength] = result
				totals[strength].usec += result.wall_usec
				for mode in AnalysisTask.MODES:
					if result.paths[mode].ok:
						totals[strength].modes[mode].successes += 1
						totals[strength].modes[mode].pd_sum += result.paths[mode].pd
			rows.append(levels)
			print(args[0], " map ", trial + 1, "/", count, ": ", _levels, " seconds ", _levels.map(func(level: String) -> float: return levels[level].wall_usec / 1e6))
			_save(args[0] + "-progress", {"maps": rows.size(), "rows": rows, "totals": totals})
		for strength in _levels:
			totals[strength]["mean_usec"] = totals[strength].usec / float(count)
			for mode: String in AnalysisTask.MODES:
				var values: Dictionary = totals[strength].modes[mode]
				values["success_rate"] = values.successes / float(count)
				values["mean_pd"] = values.pd_sum / values.successes if values.successes > 0 else null
		var report := {"maps": count, "seed": seed, "totals": totals, "rows": rows}
		if "medium" in _levels and "high" in _levels: report["comparison"] = Comparison.summarize(rows)
		report.merge(_revision())
		_save(args[0], report)
	else:
		printerr("Usage: -- benchmark small|large low|medium|high OR -- quality|chasing|dense-tuning|dense-acceptance")
		quit(2)
		return
	quit(1 if not _watch.error.is_empty() else 0)
