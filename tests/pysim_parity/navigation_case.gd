## Scattered routes, occupant barriers and timed terrain changes in one default parity case.
class_name NavigationParityCase extends RefCounted

static func create(asset: String, seed: int) -> SceneDocument:
	var doc := SceneDocument.create("寻路缓存失效", asset, Vector2i(160, 160), Vector2.ZERO, Vector2(80, 0), 80, 1, 16, 16)
	doc.uid = "00000000-0000-4000-8000-%012x" % (seed + 100001)
	var tx := SceneTransaction.new(doc, "Navigation parity")
	_actor(tx, Vector2i(8, 8), {}, [])
	# These two guards target each other's cell: the occupied target exemption must remain.
	_actor(tx, Vector2i(1, 1), {"type": "patrol"}, [Vector2i(2, 1)])
	_actor(tx, Vector2i(2, 1), {"type": "patrol"}, [Vector2i(1, 1)])
	_actor(tx, Vector2i(14, 1), {"type": "patrol"}, [Vector2i(14, 14), Vector2i(1, 14), Vector2i(1, 2), Vector2i(14, 1)], 3, 24)
	_actor(tx, Vector2i(7, 8), BehaviorTemplates.patrol_guard(), [Vector2i(1, 8)], 1, 3)
	_actor(tx, Vector2i(9, 8), BehaviorTemplates.all()["Fleeing actor"], [Vector2i(9, 8)], 1, 3)
	var door := SimulationFixture.terrain(tx, "entrance_preset", {Vector2i(14, 7): true})
	SimulationFixture.logic(tx, [{"type": "every", "ticks": 3}], [{"type": "open", "terrain": door}])
	SimulationFixture.logic(tx, [{"type": "every", "ticks": 5}], [{"type": "close", "terrain": door}])
	assert(tx.validate().is_empty())
	tx.commit().apply(doc)
	return doc

static func _actor(tx: SceneTransaction, position: Vector2i, tree: Dictionary, route_cells: Array, quota := 1, vision_range := 4) -> void:
	var id := SimulationFixture.node(tx, &"character")
	tx.set_value(id, "position", position)
	tx.set_value(id, "faction", "red" if tree.is_empty() else "blue")
	tx.set_value(id, "actions", SimulationFixture.ACTIONS)
	tx.set_value(id, "independent_occupy", true)
	tx.set_value(id, "quota", quota)
	tx.set_value(id, "vision_angle", 360)
	tx.set_value(id, "vision_range", vision_range)
	tx.set_value(id, "awareness_range", 0)
	tx.set_value(id, "observation_level", "map")
	var route: Array = []
	for cell: Vector2i in route_cells: route.append({"cell": cell, "wait": 0})
	tx.set_value(id, "route", route)
	if not tree.is_empty():
		var behavior := SimulationFixture.node(tx, &"behaviorTree")
		tx.set_value(behavior, "root", tree)
		tx.set_value(id, "behavior", behavior)
		tx.set_value(id, "controller", "behaviorTree")
	else: tx.set_value(id, "controller", "formatInput")
