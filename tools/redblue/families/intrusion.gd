class_name RedblueIntrusion extends RefCounted

static func build(tx: SceneTransaction, layout: Dictionary, spec: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	tx.set_value("map", "interaction_rule", "capture")
	tx.set_value("map", "capture_catcher", "blue")
	var roles := {"blue": RedblueBuild.guards(tx, layout, spec, BehaviorTemplates.patrol_guard()), "detectors": [], "cameras": []}
	var conditions: Array = [{"type": "actor_faction", "faction": "red"}]
	if layout.has_item:
		var item := RedblueBuild.node(tx, &"object", "目标物")
		tx.set_value(item, "position", layout.item)
		conditions.append({"type": "actor_carries", "object": item})
		roles["item"] = item
		roles["picked"] = RedblueBuild.signal_rule(tx, "目标物已拾取", [{"type": "picked_up", "object": item}], [{"type": "actor_faction", "faction": "red"}])
	roles.merge(RedblueBuild.goal(tx, layout, "红方撤离" if layout.has_item else "红方到达目标", conditions))
	var sources: Array = []
	for index in spec.cameras:
		var camera := RedblueBuild.node(tx, &"camera", "蓝方摄像头 %d" % (index + 1))
		var origin := RedblueLayout.choose(rng, layout.camera_spots)
		tx.set_value(camera, "position", origin)
		tx.set_value(camera, "independent_occupy", false)
		var scanned: Array[Vector2i] = []
		for cell: Vector2i in layout.off_path:
			if absi(cell.x - origin.x) + absi(cell.y - origin.y) <= 3: scanned.append(cell)
		var first := RedblueLayout.choose(rng, scanned)
		scanned.erase(first)
		var second := RedblueLayout.choose(rng, scanned)
		tx.set_value(camera, "detection_action", [{"ticks": 2, "cells": {first: true}}, {"ticks": 3, "cells": {second: true}}])
		roles.cameras.append(camera)
		sources.append({"type": "enemy_enter", "detector": camera})
	for index in spec.detectors:
		var detector := RedblueBuild.node(tx, &"detection", "蓝方检测区 %d" % (index + 1))
		var point := RedblueLayout.choose(rng, layout.off_path)
		tx.set_value(detector, "cells", {point: true})
		roles.detectors.append(detector)
		sources.append({"type": "enemy_enter", "detector": detector})
	roles["alarm"] = RedblueBuild.signal_rule(tx, "警报", sources, [{"type": "actor_faction", "faction": "red"}], 0)
	return roles
