## Persistence boundaries: canonical manifests, partial recovery and no analysis in scene exports.
extends VerifySuite
func _init() -> void: call_deferred("_run")

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(text)
	file.close()

func _files(folder: String) -> Dictionary:
	var result := {}
	for file in DirAccess.get_files_at(folder): result[folder.path_join(file)] = FileAccess.get_sha256(folder.path_join(file))
	for child in DirAccess.get_directories_at(folder): result.merge(_files(folder.path_join(child)))
	return result

func _scene(asset: AssetImportResult, name: String) -> SceneSnapshot:
	var scene := SceneSnapshot.new()
	scene.document = SceneDocument.create(name, asset.relative_path, Vector2i(80, 60), Vector2.ZERO, Vector2(40, 0), 40, 1, 8, 6)
	var tx := SceneTransaction.new(scene.document, "Settings fixture")
	var actor := SimulationFixture.node(tx, &"character")
	tx.set_value(actor, "actions", SimulationFixture.ACTIONS)
	check(tx.validate().is_empty(), "Settings fixture uses a validated scene")
	tx.commit().apply(scene.document)
	scene.uid = scene.document.uid
	return scene

func _inputs() -> Dictionary:
	return {"intruder": "character", "start": [0, 0], "goal": [7, 5], "waypoints": [[2, 1], [5, 3]],
		"risk_cost": 3.25, "response_time": 17,
		"time_limit": 100, "strength": "high", "rules": [
			{"node_type": "terrain", "target": "kind:wall_preset", "type": "destroy", "pd": 0.25},
			{"node_type": "camera", "target": "node:deleted_camera", "type": "camera_enter", "pd": 1.0}]}

func _defaults(project: String, saved: ProjectSaveResult) -> ProjectSaveResult:
	var path := project.path_join(ProjectStorage.MANIFEST)
	var manifest: Dictionary = StrictJson.parse(FileAccess.get_file_as_string(path)).value
	for entry: Dictionary in manifest.scenes: entry.erase("analysis")
	_write(path, StrictJson.stringify(manifest, "\t") + "\n")
	var before := _files(project)
	var loaded := ProjectStorage.load_project(project)
	check(loaded.manifest_ok and loaded.diagnostics.is_empty() and loaded.scenes.all(func(scene: SceneSnapshot) -> bool: return scene.document != null and scene.analysis == AnalysisSettings.defaults() and scene.analysis_diagnostics.is_empty() and scene.warnings.is_empty()), "Missing analysis opens every v10 map with clean defaults and no warnings")
	check(before == _files(project), "Opening old manifests performs no writes")
	for scene: SceneSnapshot in loaded.scenes:
		var session := DocumentSession.new()
		session.document = scene.document
		session.saved_state = session.history.state_id()
		session.analysis.load_settings(scene.analysis)
		session.saved_analysis = scene.analysis.duplicate(true)
		check(not session.is_dirty(), "Missing analysis defaults do not mark the loaded map dirty")
	var first := ProjectStorage.save_project(project, loaded.scenes, loaded.current_scene, loaded.fingerprint)
	check(first.ok, "Explicit save writes default analysis for old maps")
	manifest = StrictJson.parse(FileAccess.get_file_as_string(path)).value
	check(manifest.version == 10 and manifest.scenes.all(func(entry: Dictionary) -> bool: return entry.has("analysis") and entry.analysis == AnalysisSettings.defaults()), "Every saved map has analysis, including untouched maps, in project format v10")
	var bytes := FileAccess.get_file_as_bytes(path)
	before = _files(project)
	var second := ProjectStorage.save_project(project, first.scenes, first.scenes[0].uid, first.fingerprint)
	check(second.ok and FileAccess.get_file_as_bytes(path) == bytes and _files(project) == before and second.fingerprint == first.fingerprint, "Second unchanged save is byte-stable, including manifest revision")
	check(first.scenes[0].files == saved.scenes[0].files, "Default materialization never rewrites node files")
	return second

func _roundtrip(project: String, saved: ProjectSaveResult) -> ProjectSaveResult:
	var before := _files(project.path_join("scenes"))
	var export_before := SceneExport.text(saved.scenes[0].document)
	saved.scenes[0].analysis = _inputs()
	var original := saved.scenes[0].analysis.duplicate(true)
	var result := ProjectStorage.save_project(project, saved.scenes, saved.scenes[0].uid, saved.fingerprint)
	check(result.ok and _files(project.path_join("scenes")) == before and saved.scenes[0].analysis == original, "Only manifest changes; source inputs and node revisions are untouched")
	var loaded := ProjectStorage.load_project(project)
	check(loaded.scenes[0].analysis == original and loaded.scenes[1].analysis == AnalysisSettings.defaults(), "All inputs roundtrip independently per map")
	var state := AnalysisState.new()
	state.load_settings(loaded.scenes[0].analysis)
	check(state.options.start == Vector2i.ZERO and state.options.goal == Vector2i(7, 5) and state.options.waypoints == [Vector2i(2, 1), Vector2i(5, 3)] and state.settings() == original and state.paths.is_empty() and state.cache.lookup(loaded.scenes[0].document, "character", 1) == null, "Runtime coordinates restore while results and cache start empty")
	check(SceneExport.text(loaded.scenes[0].document) == export_before, "Persisted analysis cannot change export bytes")
	var raw: Dictionary = StrictJson.parse(FileAccess.get_file_as_string(project.path_join(ProjectStorage.MANIFEST))).value.scenes[0].analysis
	check(raw.keys() == ["intruder", "start", "goal", "waypoints", "risk_cost", "response_time", "time_limit", "strength", "rules"] and raw.rules[0].keys() == ["node_type", "target", "type", "pd"], "Analysis and rule fields have the documented canonical order")
	# Semantic problems stay loadable and unchanged: unknown refs/identifiers, off-grid coordinates, relationships.
	var semantic := original.duplicate(true)
	semantic.intruder = "deleted_actor"
	semantic.start = [-1, 999]
	semantic.goal = [999, 999]
	semantic.waypoints = [[-50, 50]]
	semantic.rules.append({"node_type": "unknown_node", "target": "invalid target", "type": "unknown_rule", "pd": 0.5})
	var decoded := AnalysisSettings.decode(semantic)
	check(decoded.ok and decoded.value == semantic, "Structure validation does not reject semantic references, geometry or cross-field relationships")
	var request := AnalysisRequest.parse(loaded.scenes[0].document, AnalysisSettings.options(semantic), semantic.rules, AnalysisRules.new())
	check(not request.ok and not request.diagnostics.is_empty(), "Existing analysis boundary still reports semantic failures")
	return result

func _invalid(project: String, saved: ProjectSaveResult) -> void:
	var path := project.path_join(ProjectStorage.MANIFEST)
	var original := FileAccess.get_file_as_string(path)
	var template: Dictionary = StrictJson.parse(original).value
	var cases: Array = [null, [], "settings", {}, _inputs()]
	cases[-1].extra = true
	for pair in [["intruder", 7], ["start", [0]], ["goal", [1.5, 2]], ["goal", [2147483648, 0]], ["waypoints", {}], ["waypoints", [[0, true]]], ["risk_cost", 0], ["risk_cost", -0.5], ["risk_cost", 100000.01], ["risk_cost", true], ["risk_cost", "10"], ["response_time", -1], ["response_time", 1.0], ["time_limit", 0], ["time_limit", 100001], ["time_limit", true], ["strength", "ultra"], ["rules", {}], ["rules", [null]], ["rules", [{"node_type": "camera", "target": "all", "type": "camera_enter"}]], ["rules", [{"node_type": "camera", "target": 1, "type": "camera_enter", "pd": 0.5}]], ["rules", [{"node_type": "camera", "target": "all", "type": "camera_enter", "pd": -0.1}]]]:
		var value := _inputs()
		value[pair[0]] = pair[1]
		cases.append(value)
	for extra in ["results", "cache", "breakpoint"]:
		var value := _inputs()
		value[extra] = {}
		cases.append(value)
	for value in cases:
		var manifest := template.duplicate(true)
		manifest.scenes[0].analysis = value
		_write(path, StrictJson.stringify(manifest, "\t") + "\n")
		var before := _files(project)
		var loaded := ProjectStorage.load_project(project)
		check(loaded.manifest_ok and loaded.diagnostics.is_empty() and loaded.scenes[0].document != null and loaded.scenes[1].document != null and loaded.scenes[0].analysis == AnalysisSettings.defaults() and loaded.scenes[1].analysis == template.scenes[1].analysis, "Bad analysis falls back only its map; both scenes still open")
		check(not loaded.scenes[0].analysis_diagnostics.is_empty() and loaded.scenes[0].analysis_diagnostics.all(func(issue: Diagnostic) -> bool: return issue.scene_uid == saved.scenes[0].uid and issue.file == path and issue.field.begins_with("scenes[0].analysis") and issue.line >= 1 and issue.severity == &"warning"), "Analysis fallback diagnostics locate map, file, field and line without breaking the scene")
		check(_files(project) == before and loaded.fingerprint == ProjectStorage.fingerprint(project), "Invalid settings are never rewritten on open and remain covered by fingerprints")
	var manifest := template.duplicate(true)
	manifest.scenes[1].analysis.extra = true
	var text := StrictJson.stringify(manifest, "\t") + "\n"
	_write(path, text)
	var issue: Diagnostic = ProjectStorage.load_project(project).scenes[1].analysis_diagnostics[0]
	check(issue.scene_uid == saved.scenes[1].uid and issue.field == "scenes[1].analysis.extra" and issue.line == text.substr(0, text.find('"extra"')).count("\n") + 1, "Second-map unknown field has the exact source line and full path")
	_write(path, original)

func _failures(project: String, saved: ProjectSaveResult) -> void:
	var path := project.path_join(ProjectStorage.MANIFEST)
	var bytes := FileAccess.get_file_as_bytes(path)
	saved.scenes[0].analysis.risk_cost = 7.0
	var inputs := saved.scenes[0].analysis.duplicate(true)
	var output: Array = []
	var locked := OS.execute("/bin/chmod", ["500", project], output, true)
	var result := ProjectStorage.save_project(project, saved.scenes, saved.scenes[0].uid, saved.fingerprint)
	var restored := OS.execute("/bin/chmod", ["700", project], output, true)
	check(locked == 0 and restored == 0 and not result.ok and result.diagnostics[0].code == "WRITE_MANIFEST" and FileAccess.get_file_as_bytes(path) == bytes and saved.scenes[0].analysis == inputs, "Actual manifest write failure preserves committed bytes and unsaved settings")
	var manifest: Dictionary = StrictJson.parse(bytes.get_string_from_utf8()).value
	manifest.scenes[1].analysis.response_time = 99
	_write(path, StrictJson.stringify(manifest, "\t") + "\n")
	var external := FileAccess.get_file_as_bytes(path)
	result = ProjectStorage.save_project(project, saved.scenes, saved.scenes[0].uid, saved.fingerprint)
	check(not result.ok and result.diagnostics[0].code == "EXTERNAL_CHANGE" and FileAccess.get_file_as_bytes(path) == external and saved.scenes[0].analysis == inputs, "External analysis-only edit rejects save without overwriting either copy")

func _run() -> void:
	for cost in [0.0001, 10, 12.5, 100000]:
		var inputs := _inputs()
		inputs.risk_cost = cost
		var decoded := AnalysisSettings.decode(inputs)
		check(decoded.ok and decoded.value.risk_cost == cost and decoded.value.risk_cost is float and AnalysisSettings.decode(decoded.value).value == decoded.value, "Risk cost boundaries and decimals canonicalize and roundtrip")
	for cost in [NAN, INF, -INF]:
		var inputs := _inputs()
		inputs.risk_cost = cost
		var decoded := AnalysisSettings.decode(inputs)
		check(not decoded.ok and decoded.value == AnalysisSettings.defaults() and decoded.diagnostics[0].field == "risk_cost", "Nonfinite risk costs fall back with the correct field diagnostic")
	var project := temp_dir("analysis_settings")
	var source := temp_dir("analysis_settings_image").path_join("map.png")
	var image := Image.create(80, 60, false, Image.FORMAT_RGBA8)
	image.fill(Color.GRAY)
	image.save_png(source)
	var asset := ProjectStorage.import_asset(project, source)
	check(asset.ok, "Import private settings fixture image")
	var scenes: Array[SceneSnapshot] = [_scene(asset, "A"), _scene(asset, "B")]
	var saved := ProjectStorage.save_project(project, scenes, scenes[0].uid, ProjectStorage.fingerprint(project))
	check(saved.ok, "Save settings fixture")
	saved = _defaults(project, saved)
	saved = _roundtrip(project, saved)
	_invalid(project, saved)
	_failures(project, saved)
	finish("Analysis settings")
