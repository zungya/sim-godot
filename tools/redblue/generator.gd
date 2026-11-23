## Public deterministic generation API shared by the CLI, examples and parity cases.
class_name RedblueGenerator extends RefCounted

const VERSION := 3
const VARIANTS := ["patrol", "loop", "wander"]
const FAMILIES := {"intrusion": preload("res://tools/redblue/families/intrusion.gd"), "pursuit": preload("res://tools/redblue/families/pursuit.gd"), "assault": preload("res://tools/redblue/families/assault.gd")}
# The medium and hard intrusion examples exercise evacuation and detector alarms in parity.
const EXAMPLE_SEEDS := {"intrusion": {"easy": 0, "medium": 2, "hard": 1}, "pursuit": {"easy": 0, "medium": 0, "hard": 0}, "assault": {"easy": 0, "medium": 0, "hard": 0}}
const SPLITS := {
	"train": {"first": 0, "last": 999999, "count": 500},
	"validation": {"first": 2000000, "last": 2999999, "count": 100},
	"test": {"first": 1000000, "last": 1999999, "count": 100},
}
const SPLIT_ERROR := "split 必须为 train / validation / test"
const MAX_ATTEMPTS := 256
static var _empty_sources := _sources()

static func validate(family: String, tier: String, split: String, seed: int, variant := "patrol") -> String:
	if family not in FAMILIES: return "family 必须为 intrusion / pursuit / assault"
	if tier not in RedblueLayout.TIERS: return "tier 必须为 easy / medium / hard"
	if split not in SPLITS: return SPLIT_ERROR
	if variant not in VARIANTS: return "variant 必须为 patrol / loop / wander"
	var range_spec: Dictionary = SPLITS[split]
	if seed < range_spec.first or seed > range_spec.last: return "%s 种子必须在 %d–%d" % [split, range_spec.first, range_spec.last]
	return ""

static func create(family: String, tier: String, split: String, seed: int, variant := "patrol") -> Dictionary:
	var error := validate(family, tier, split, seed, variant)
	if not error.is_empty(): return {"ok": false, "error": error}
	var spec: Dictionary = RedblueLayout.TIERS[tier]
	for attempt in MAX_ATTEMPTS:
		var identity := "redblue/v%d/%s/%s/%d" % [VERSION, family, tier, seed]
		var variant_identity := identity + "/" + variant if variant != "patrol" else identity
		var digest := variant_identity.sha256_text()
		var rng := RandomNumberGenerator.new()
		rng.seed = (identity + "/%d" % attempt).sha256_text().substr(0, 15).hex_to_int()
		var layout := RedblueLayout.create(family, tier, rng, family == "intrusion" and seed % 10 < spec.detour_buckets)
		if layout.is_empty(): continue
		var side: int = spec.side
		var uid := "%s-%s-4%s-8%s-%s" % [digest.substr(0, 8), digest.substr(8, 4), digest.substr(13, 3), digest.substr(17, 3), digest.substr(20, 12)]
		var decoded := NodeCodec.decode_scene(uid, _empty_sources, {})
		if decoded.document == null: return {"ok": false, "error": str(decoded.diagnostics)}
		var doc: SceneDocument = decoded.document
		var tx := SceneTransaction.new(doc, "生成红蓝场景")
		tx.set_value("map", "name", "%s_%s_%07d" % [family, tier, seed])
		tx.set_value("image", "size", Vector2i(side, side) * 32)
		tx.set_value("image", "measure_end", Vector2(32, 0))
		tx.set_value("grid", "columns", side)
		tx.set_value("grid", "rows", side)
		var ground := RedblueBuild.node(tx, &"terrain", "地面")
		SceneOps.set_terrain_kind(tx, ground, "ground_preset")
		tx.set_value(ground, "independent_occupy", false)
		var all: Dictionary[Vector2i, bool] = {}
		for y in side:
			for x in side: all[Vector2i(x, y)] = true
		tx.set_value(ground, "cells", all)
		var wall := RedblueBuild.node(tx, &"terrain", "障碍")
		SceneOps.set_terrain_kind(tx, wall, "wall_preset")
		tx.set_value(wall, "can_be_destroyed", false)
		tx.set_value(wall, "cells", layout.walls)
		var red := RedblueBuild.node(tx, &"character", "红方")
		tx.set_value(red, "position", layout.start)
		tx.set_value(red, "controller", "formatInput")
		tx.set_value(red, "observation_level", spec.observation)
		tx.set_value(red, "vision_range", spec.vision + 1)
		tx.set_value(red, "vision_angle", 360)
		tx.set_value(red, "actions", [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1},
			{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}])
		var roles: Dictionary = FAMILIES[family].build(tx, layout, spec, rng)
		roles["red"] = red
		roles["timeout"] = RedblueBuild.signal_rule(tx, "回合时限", [{"type": "every", "ticks": spec.limit_ticks}])
		var issues := tx.validate()
		if not issues.is_empty(): return {"ok": false, "error": str(issues.map(func(issue: Diagnostic) -> String: return issue.code + ": " + issue.message))}
		tx.commit().apply(doc)
		var layout_sha256 := layout_digest(SceneExport.encode(doc))
		if variant != "patrol":
			var variant_rng := RandomNumberGenerator.new()
			variant_rng.seed = digest.substr(0, 15).hex_to_int()
			var variant_edit := SceneTransaction.new(doc, "设置红蓝守方变体")
			variant_edit.set_value("map", "name", "%s_%s_%07d_%s" % [family, tier, seed, variant])
			RedblueBuild.guard_variant(variant_edit, layout, roles, family, variant, variant_rng)
			issues = variant_edit.validate()
			if not issues.is_empty(): return {"ok": false, "error": str(issues.map(func(issue: Diagnostic) -> String: return issue.code + ": " + issue.message))}
			variant_edit.commit().apply(doc)
		var stats := {"shortest_path": layout.shortest.size() - 1, "safe_path": layout.witness.size() - 1,
			"completion_ticks": layout.witness.size() - 1 + int(layout.has_item),
			"detour_steps": layout.witness.size() - layout.shortest.size(),
			"start": [layout.start.x, layout.start.y], "goal": [layout.goal.x, layout.goal.y],
			"item": [layout.item.x, layout.item.y] if layout.has_item else null,
			"camera_frame_cells": layout.cameras.reduce(func(counts: Array, camera: Dictionary) -> Array:
				for frame: Dictionary in camera.frames: counts.append(frame.cells.size())
				return counts, []),
			"detection_cells": layout.detections.map(func(cells: Dictionary) -> int: return cells.size()),
			"obstacle_density": float(layout.walls.size() - (side * 4 - 4)) / ((side - 2) * (side - 2)),
			"guards": roles.blue.size(), "cameras": spec.cameras if family == "intrusion" else 0,
			"detectors": spec.detectors if family == "intrusion" else 0}
		return {"ok": true, "document": doc, "retry": attempt, "statistics": stats, "roles": roles,
			"layout_sha256": layout_sha256, "witness": layout.witness}
	return {"ok": false, "error": "种子 %d 在 %d 次确定性尝试中未生成可解地图" % [seed, MAX_ATTEMPTS]}

static func _sources() -> Dictionary:
	var sources := {}
	for fixed: Dictionary in NodeTypes.FIXED_NODES:
		sources[fixed.id] = NodeCodec.text(NodeTypes.new_node(fixed.type, fixed.id, fixed.parent))
	return sources

static func layout_digest(exported: Dictionary) -> String:
	var nodes: Array = []
	for node: Dictionary in exported.nodes:
		var geometry := {}
		for key in ["position", "cells", "start", "end", "faction"]:
			if key in node.properties: geometry[key] = node.properties[key]
		if "route" in node.properties: geometry["route"] = node.properties.route.map(func(point: Dictionary) -> Array: return point.cell)
		if "detection_action" in node.properties: geometry["frames"] = node.properties.detection_action.map(func(frame: Dictionary) -> Array: return frame.cells)
		if not geometry.is_empty(): nodes.append({"type": node.type, "geometry": geometry})
	return StrictJson.stringify({"grid": exported.grid, "nodes": nodes}).sha256_text()

static func save_project(doc: SceneDocument, folder: String) -> String:
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK: return "无法创建项目目录：" + error_string(error)
	var image := Image.create(doc.grid_size().x * 32, doc.grid_size().y * 32, false, Image.FORMAT_RGBA8)
	image.fill(Color("718db4"))
	var source := folder.path_join("source.png")
	error = image.save_png(source)
	if error != OK: return "无法写底图：" + error_string(error)
	var imported := ProjectStorage.import_asset(folder, source)
	if not imported.ok: return str(imported.diagnostics)
	var tx := SceneTransaction.new(doc, "导入生成项目底图")
	tx.set_value("image", "path", imported.relative_path)
	var issues := tx.validate()
	if not issues.is_empty(): return str(issues)
	var edit := tx.commit()
	if edit != null: edit.apply(doc)
	var snapshot := SceneSnapshot.new()
	snapshot.uid = doc.uid
	snapshot.document = doc
	var result := ProjectStorage.save_project(folder, [snapshot], doc.uid, ProjectStorage.fingerprint(folder))
	return "" if result.ok else str(result.diagnostics)

static func generate(family: String, tier: String, split: String, first: int, count: int, output: String, projects := false, variant := "patrol") -> Dictionary:
	if count < 1: return {"ok": false, "error": "count 必须为正整数"}
	for seed in [first, first + count - 1]:
		var error := validate(family, tier, split, seed, variant)
		if not error.is_empty(): return {"ok": false, "error": error}
	if not output.is_absolute_path(): return {"ok": false, "error": "output 必须为绝对路径"}
	if DirAccess.dir_exists_absolute(output) and (not DirAccess.get_files_at(output).is_empty() or not DirAccess.get_directories_at(output).is_empty()):
		return {"ok": false, "error": "输出目录必须为空，不覆盖既有地图集"}
	var io_error := DirAccess.make_dir_recursive_absolute(output.path_join("maps"))
	if io_error != OK: return {"ok": false, "error": "无法创建输出目录：" + error_string(io_error)}
	var entries: Array = []
	var layouts := {}
	var distributions := {"shortest_path": {}, "safe_path": {}, "completion_ticks": {}, "detour_steps": {},
		"obstacle_density": {}, "guards": {}, "cameras": {}, "detectors": {}, "retry": {},
		"start": {}, "goal": {}, "item": {}, "camera_frame_cells": {}, "detection_cells": {}}
	var combinations := {}
	var detours := 0
	for seed in range(first, first + count):
		var result := create(family, tier, split, seed, variant)
		if not result.ok: return result
		if result.layout_sha256 in layouts: return {"ok": false, "error": "布局重复：%d 与 %d；请选其他种子范围" % [seed, layouts[result.layout_sha256]]}
		layouts[result.layout_sha256] = seed
		var relative := "maps/%07d.simscene.json" % seed
		var error := SceneExport.save(result.document, output.path_join(relative))
		if not error.is_empty(): return {"ok": false, "error": error}
		var entry := {"generator_version": VERSION, "family": family, "tier": tier, "split": split, "seed": seed,
			"retry": result.retry, "file": relative, "sha256": FileAccess.get_sha256(output.path_join(relative)),
			"layout_sha256": result.layout_sha256, "statistics": result.statistics, "roles": result.roles}
		if variant != "patrol": entry["variant"] = variant
		if projects:
			var project := "projects/%07d" % seed
			error = save_project(result.document, output.path_join(project))
			if not error.is_empty(): return {"ok": false, "error": error}
			entry["project"] = project
		entries.append(entry)
		combinations[StrictJson.stringify([result.statistics.start, result.statistics.goal, result.statistics.item])] = true
		if result.statistics.detour_steps > 0: detours += 1
		for key in distributions:
			var values: Array = [result.retry] if key == "retry" else [result.statistics[key]]
			if key in ["camera_frame_cells", "detection_cells"]: values = result.statistics[key]
			for value in values:
				var bucket := "%.2f" % value if key == "obstacle_density" else StrictJson.stringify(value)
				distributions[key][bucket] = distributions[key].get(bucket, 0) + 1
	var spec: Dictionary = RedblueLayout.TIERS[tier]
	var manifest := {"format": "redblue-mapset", "version": 1, "generator_version": VERSION, "family": family, "tier": tier,
		"split": split, "seed_start": first, "count": count, "grid": {"columns": spec.side, "rows": spec.side},
		"limit_ticks": spec.limit_ticks, "min_separation": spec.min_separation, "path_range": [spec.path_min, spec.path_max], "maps": entries,
		"summary": {"unique_layouts": layouts.size(), "unique_ratio": float(layouts.size()) / count, "position_combinations": combinations.size(),
			"detour_ratio": float(detours) / count, "distributions": distributions}}
	if variant != "patrol": manifest["variant"] = variant
	var file := FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	if file == null: return {"ok": false, "error": "无法写 manifest.json：" + error_string(FileAccess.get_open_error())}
	file.store_string(NodeCodec.write(manifest))
	file.flush()
	io_error = file.get_error()
	file.close()
	return {"ok": io_error == OK, "error": error_string(io_error), "manifest": manifest}
