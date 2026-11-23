## Shared transaction operations; no runtime or editor UI dependency.
class_name RedblueBuild extends RefCounted

static func node(tx: SceneTransaction, type: StringName, name: String) -> String:
	var id := tx.add_node(NodeTypes.item_parent(type), type).id
	tx.set_value(id, "name", name)
	return id

static func signal_rule(tx: SceneTransaction, name: String, when: Array, conditions: Array = [], max_runs := 1) -> String:
	var channel := node(tx, &"signalFormatOut", name)
	var rule := node(tx, &"rule", name + "规则")
	tx.set_value(rule, "when", when)
	tx.set_value(rule, "conditions", conditions)
	tx.set_value(rule, "max_runs", max_runs)
	tx.set_value(rule, "actions", [{"type": "signal", "target": channel, "payload": {"fields": []}}])
	return channel

static func goal(tx: SceneTransaction, layout: Dictionary, name: String, conditions: Array) -> Dictionary:
	var area := node(tx, &"area", name + "区")
	tx.set_value(area, "cells", {layout.goal: true})
	return {"goal": area, "success": signal_rule(tx, name, [{"type": "area_enter", "area": area}], conditions)}

static func guards(tx: SceneTransaction, layout: Dictionary, spec: Dictionary, root: Dictionary) -> Array[String]:
	var tree := node(tx, &"behaviorTree", "蓝方行为")
	tx.set_value(tree, "root", root)
	var ids: Array[String] = []
	for index in layout.guards.size():
		var guard: Dictionary = layout.guards[index]
		var id := node(tx, &"character", "蓝方守卫 %d" % (index + 1))
		tx.set_value(id, "position", guard.spawn)
		tx.set_value(id, "faction", "blue")
		tx.set_value(id, "color", Color("4388e8"))
		tx.set_value(id, "controller", "behaviorTree")
		tx.set_value(id, "behavior", tree)
		tx.set_value(id, "observation_level", "map")
		tx.set_value(id, "vision_range", spec.vision)
		tx.set_value(id, "facing", "up")
		tx.set_value(id, "route", guard.route)
		tx.set_value(id, "route_mode", "pingpong")
		ids.append(id)
	return ids

static func guard_variant(tx: SceneTransaction, layout: Dictionary, roles: Dictionary, family: String, variant: String, rng: RandomNumberGenerator) -> void:
	var tree: String = tx.node(roles.blue[0]).props.behavior
	var root: Dictionary = tx.node(tree).props.root.duplicate(true)
	root.children[-1] = {"type": "patrol"} if variant == "loop" else BehaviorTemplates.all()["游走守卫"].children[-1]
	tx.set_value(tree, "root", root)
	roles["variant"] = variant
	roles["wander_areas"] = {}
	for index in roles.blue.size():
		var id: String = roles.blue[index]
		var spawn: Vector2i = layout.guards[index].spawn
		var center: Vector2i = layout.goal if family == "assault" else spawn
		tx.set_value(id, "route_mode", "loop")
		if variant == "loop":
			tx.set_value(id, "route", RedblueLayout.loop_route(layout, center, rng))
		else:
			var area := node(tx, &"area", "蓝方游走区 %d" % (index + 1))
			tx.set_value(area, "cells", RedblueLayout.wander_cells(layout, spawn, center, 4 if family == "assault" else 3, rng))
			tx.set_value(id, "route", [])
			tx.set_value(id, "wander_area", area)
			tx.set_value(id, "wander_inertia", 65)
			roles.wander_areas[id] = area
