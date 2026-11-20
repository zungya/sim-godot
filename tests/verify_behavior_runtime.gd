extends VerifySuite

func _init() -> void: call_deferred("_run")

func _fixture(tree: Dictionary, changes: Dictionary = {}, terrain: Array[Dictionary] = []) -> Dictionary:
	var props: Dictionary = NodeCodec.encode(NodeTypes.new_node(&"character", "actor", "dynamicEntity")).properties
	props.position = [2, 2]
	props.actions = SimulationFixture.ACTIONS.duplicate(true)
	props.merge(changes, true)
	var observation := {"time": 0, "self": {"position": [2, 2], "carried": [], "last_action": {}},
		"visible_cells": [], "seen": {"characters": [], "cameras": [], "terrain": []}, "actions": []}
	for action: Dictionary in props.actions: observation.actions.append({"name": action.name, "enabled": true})
	if props.observation_level == "global": observation["global"] = {"characters": [], "cameras": [], "terrain": {"destroyed": [], "open": []}}
	return {"runtime": BehaviorRuntime.new(Vector2i(7, 7), props, tree, terrain), "observation": observation, "properties": props}

func _choose(f: Dictionary, time := 0, position := Vector2i(-1, -1)) -> String:
	f.observation.time = time
	if position.x >= 0: f.observation.self.position = [position.x, position.y]
	var action: String = f.runtime.choose(f.observation)
	f.observation.self.last_action = {"action": action, "success": true}
	return action

func _gate(node: Dictionary) -> Dictionary:
	return {"type": "selector", "children": [{"type": "sequence", "children": [node, {"type": "act", "action": "right"}]}, {"type": "act", "action": "left"}]}

func _enemies(f: Dictionary, positions: Array) -> void:
	var entries: Array = []
	for position: Array in positions: entries.append({"id": "enemy_%d" % entries.size(), "faction": "blue", "position": position, "blocked": true})
	if f.observation.has("global"): f.observation.global.characters = entries
	else: f.observation.seen.characters = entries

func _composites() -> void:
	check(_choose(_fixture({"type": "selector", "children": []})) == "wait" and _choose(_fixture({"type": "sequence", "children": []})) == "wait", "Root success/failure without actions retries once and falls back to wait")
	check(_choose(_fixture(_gate({"type": "invert", "children": [{"type": "selector", "children": []}]}))) == "right" and _choose(_fixture(_gate({"type": "invert", "children": [{"type": "sequence", "children": []}]}))) == "left", "Empty selector fails while empty sequence succeeds")
	for type in ["invert", "force_success", "timeout", "cooldown"]:
		var node := {"type": type, "children": []}
		if type in ["timeout", "cooldown"]: node["ticks"] = 1
		check(_choose(_fixture(_gate(node))) == "left", "An empty decorator fails: " + type)
	for type in ["invert", "force_success"]:
		check(_choose(_fixture({"type": type, "children": [{"type": "act", "action": "up"}]})) == "up", "Decorators preserve running actions: " + type)
	check(_choose(_fixture(_gate({"type": "force_success", "children": [{"type": "at", "target": "cell", "cell": [0, 0]}]}))) == "right", "Force success converts child failure")
	var f := _fixture({"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 1}, {"type": "act", "action": "up"}]},
		{"type": "sequence", "children": [{"type": "act", "action": "right"}, {"type": "act", "action": "down"}]}]})
	check(_choose(f) == "right", "Selector picks the first available branch")
	_enemies(f, [[2, 3]])
	check(_choose(f, 60) == "up", "Selector rechecks higher-priority conditions and interrupts a running branch")
	_enemies(f, [])
	check(_choose(f, 120) == "right" and _choose(f, 180) == "down", "Interrupted sequence and act reset, then sequence resumes from its running child")
	f.observation.self.last_action.success = false
	check(_choose(f, 240) == "right", "Failed act resets the sequence; a finished root restarts within the same decision")
	f = _fixture({"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 1}, {"type": "act", "action": "up"}]},
		{"type": "sequence", "children": [{"type": "wait", "ticks": 2}, {"type": "act", "action": "right"}]}]})
	check(_choose(f) == "wait", "Wait begins in the lower-priority branch")
	_enemies(f, [[2, 3]])
	check(_choose(f, 60) == "up", "Higher priority action interrupts a wait")
	_enemies(f, [])
	check(_choose(f, 120) == "wait" and _choose(f, 239) == "wait" and _choose(f, 240) == "right", "Interrupted wait restarts its deadline; tick parameters use sixty time units")
	f = _fixture({"type": "selector", "children": [{"type": "timeout", "ticks": 1, "children": [{"type": "wait", "ticks": 3}]}, {"type": "act", "action": "right"}]})
	check(_choose(f) == "wait" and _choose(f, 60) == "right" and _choose(f, 120) == "wait", "Timeout interrupts at its exact deadline and clears child and own timers")
	f = _fixture({"type": "selector", "children": [{"type": "cooldown", "ticks": 2, "children": [{"type": "act", "action": "up"}]}, {"type": "act", "action": "right"}]})
	check(_choose(f) == "up" and _choose(f, 60) == "right" and _choose(f, 120) == "right" and _choose(f, 180) == "up", "Cooldown starts on child success and survives branch/root resets until the exact deadline")

func _leaves() -> void:
	var f := _fixture(_gate({"type": "see_enemy", "max_distance": 1}))
	_enemies(f, [[4, 2]])
	check(_choose(f) == "left" and f.runtime.memory.last_enemy == Vector2i(4, 2), "Enemy distance condition can fail while the nearest observed enemy updates memory")
	f = _fixture(_gate({"type": "see_enemy", "max_distance": 0}))
	_enemies(f, [[6, 6]])
	check(_choose(f) == "right", "Zero maximum distance means unlimited")
	f = _fixture(_gate({"type": "has_memory", "key": "last_enemy"}))
	check(_choose(f) == "left", "Missing memory fails")
	_enemies(f, [[3, 2], [1, 2]])
	check(_choose(f, 60) == "right" and f.runtime.memory.last_enemy == Vector2i(3, 2), "Nearest-enemy memory ties follow observation order")
	_enemies(f, [])
	_choose(f, 120)
	check(f.runtime.memory.last_enemy == Vector2i(3, 2), "Enemy memory persists after the enemy leaves observation")
	f = _fixture(_gate({"type": "sequence", "children": [{"type": "forget", "key": "last_enemy"}, {"type": "has_memory", "key": "last_enemy"}]}))
	_enemies(f, [[3, 2]])
	check(_choose(f) == "left" and f.runtime.memory.is_empty(), "Forget clears the named memory immediately without selecting an action")
	for target in ["home", "cell", "last_enemy"]:
		var node := {"type": "at", "target": target}
		if target == "cell": node["cell"] = [2, 2]
		f = _fixture(_gate(node))
		if target == "last_enemy": _enemies(f, [[2, 2]])
		check(_choose(f) == "right", "At resolves the target source: " + target)
	check(_choose(_fixture(_gate({"type": "at", "target": "last_enemy"}))) == "left", "At fails when target memory is empty")
	f = _fixture({"type": "move_to", "target": "home"})
	check(_choose(f, 0, Vector2i(3, 2)) == "left", "Home stays at the actor's initial position")
	check(_choose(_fixture(_gate({"type": "move_to", "target": "cell", "cell": [2, 2]}))) == "right", "Move-to at its destination succeeds without consuming an action")
	check(_choose(_fixture(_gate({"type": "move_to", "target": "last_enemy"}))) == "left", "Move-to fails without target memory")
	f = _fixture(_gate({"type": "carrying"}))
	check(_choose(f) == "left", "Carrying fails with an empty inventory")
	f.observation.self.carried = ["item"]
	check(_choose(f, 60) == "right", "Carrying succeeds with at least one item")
	f = _fixture({"type": "selector", "children": [{"type": "act", "action": "pick"}, {"type": "act", "action": "left"}]})
	for action: Dictionary in f.observation.actions:
		if action.name == "pick": action.enabled = false
	check(_choose(f) == "left", "Act rejects a currently unavailable action")
	f = _fixture({"type": "selector", "children": [{"type": "act", "action": "jump"}, {"type": "act", "action": "left"}]})
	f.observation.actions = f.observation.actions.filter(func(action: Dictionary) -> bool: return action.name != "jump")
	check(_choose(f) == "left", "A shared tree's act can be absent from this actor's Action list")
	f = _fixture({"type": "selector", "children": [{"type": "sequence", "children": [{"type": "act", "action": "pick"}, {"type": "act", "action": "up"}]}, {"type": "act", "action": "left"}]})
	check(_choose(f) == "pick" and _choose(f, 60) == "up", "Act returns the previous action's success without selecting twice")
	f = _fixture({"type": "selector", "children": [{"type": "sequence", "children": [{"type": "act", "action": "pick"}, {"type": "act", "action": "up"}]}, {"type": "act", "action": "left"}]})
	_choose(f)
	f.observation.self.last_action.success = false
	check(_choose(f, 60) == "left", "Act propagates the previous action's failure")
	var shared := _gate({"type": "see_enemy", "max_distance": 0})
	f = _fixture(shared)
	f.properties.faction = "blue"
	shared.children[0].children[1].action = "down"
	_enemies(f, [[3, 2]])
	check(_choose(f) == "right", "Runtime owns independent static-property and tree snapshots after construction")

func _paths() -> void:
	var size := Vector2i(7, 7)
	var origin := Vector2i(2, 2)
	var nav := BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, {}, {})
	check(nav.path(Vector2i(3, 1)) == {"distance": 2, "action": "up"} and nav.path(Vector2i(3, 3)).action == "down", "Shortest paths break first-step ties by up/down/left/right")
	var costly := SimulationFixture.ACTIONS.duplicate(true)
	costly[0].quota = 100
	check(BehaviorNavigation.new(size, origin, costly, {}, {}).path(Vector2i(3, 1)).action == "up", "Path lengths ignore action quota costs")
	var no_up := SimulationFixture.ACTIONS.filter(func(action: Dictionary) -> bool: return action.name != "up")
	check(BehaviorNavigation.new(size, origin, no_up, {}, {}).path(Vector2i(2, 0)).distance == -1, "Paths use only directions present in Action; jump is not a path edge")
	var wall := {}
	for y in 7: wall[Vector2i(3, y)] = true
	check(BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, wall, {}).path(Vector2i(4, 2)).distance == -1, "A terrain barrier can make the destination unreachable")
	check(BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, {}, wall).path(Vector2i(4, 2)) == {"distance": 2, "action": "right"}, "A sensed-occupant barrier retries with terrain alone")
	check(BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, {Vector2i(3, 2): true}, {}).path(Vector2i(3, 2)).action == "right", "The target cell itself is excluded from obstacles")
	check(nav.flee([Vector2i(2, 3)]) == "up", "Flee scores nearest-enemy path distance and breaks ties by direction order")
	check(BehaviorNavigation.new(size, origin, no_up, {}, {}).flee([Vector2i(2, 3)]) == "left", "Flee candidates and distance paths use only listed directions")
	var barrier := {}
	for x in 7: barrier[Vector2i(x, 1)] = true
	check(BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, barrier, {}).flee([Vector2i(2, 0)]) == "down", "Unreachable enemies score infinity; equal infinite scores keep the first legal candidate")
	var maze := {}
	for y in range(1, 7): maze[Vector2i(3, y)] = true
	check(BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, maze, {}).flee([Vector2i(4, 2)]) == "down", "Flee uses terrain path distance rather than Manhattan distance")
	var adjacent := {Vector2i(2, 1): true, Vector2i(2, 3): true, Vector2i(1, 2): true, Vector2i(3, 2): true}
	check(BehaviorNavigation.new(size, origin, SimulationFixture.ACTIONS, adjacent, {}).flee([Vector2i(6, 6)]) == "wait", "Flee keeps the current cell when all neighboring choices are blocked")
	var f := _fixture({"type": "chase"})
	_enemies(f, [[3, 2], [2, 3]])
	check(_choose(f) == "right", "Chase's target-distance ties use observation order")
	f = _fixture({"type": "chase"})
	_enemies(f, [[6, 2], [2, 3]])
	check(_choose(f) == "down", "Chase chooses the reachable enemy with shortest path")
	check(_choose(_fixture(_gate({"type": "chase"}))) == "left" and _choose(_fixture(_gate({"type": "flee"}))) == "left", "Chase and flee fail when no enemies are perceived")
	f = _fixture(_gate({"type": "chase"}))
	_enemies(f, [[4, 2]])
	for cell: Vector2i in wall:
		f.observation.visible_cells.append([cell.x, cell.y])
		f.observation.seen.terrain.append({"terrain": "wall", "cell": [cell.x, cell.y], "blocked": true})
	check(_choose(f) == "left", "Chase fails when every perceived enemy is unreachable through terrain")

func _maps() -> void:
	var terrain: Array[Dictionary] = [{"id": "wall", "properties": {"independent_occupy": true, "collision_layer": 2, "cells": [[3, 2]]}}]
	var tree := {"type": "move_to", "target": "cell", "cell": [4, 2]}
	var local := _fixture(tree, {}, terrain)
	var map := _fixture(tree, {"observation_level": "map"}, terrain)
	check(_choose(local) == "right" and _choose(map) == "up", "Local starts unknown; map knows unseen initial terrain")
	local.observation.visible_cells = [[3, 2]]
	local.observation.seen.terrain = [{"terrain": "wall", "cell": [3, 2], "blocked": true}]
	check(_choose(local, 60) == "up", "Local learns a visible blocking cell")
	local.observation.visible_cells = []
	local.observation.seen.terrain = []
	check(_choose(local, 120) == "up", "Terrain knowledge persists outside vision")
	local.observation.visible_cells = [[3, 2]]
	check(_choose(local, 180) == "right", "A visible cell without blocking terrain clears its previous knowledge")
	var global := _fixture(tree, {"observation_level": "global"}, terrain)
	check(_choose(global) == "up", "Global reconstructs initial terrain even outside vision")
	global.observation.global.terrain.open = [{"terrain": "wall", "cell": [3, 2]}]
	check(_choose(global, 60) == "right" and _choose(map, 60) == "up", "Only global immediately learns an unseen opened door")
	var unoccupied := _fixture(tree, {"observation_level": "map", "independent_occupy": false}, terrain)
	check(_choose(unoccupied) == "right", "Initial terrain blocking honors the observer's IndependentOccupy")

func _patrols() -> void:
	var route := [{"cell": [2, 2], "wait": 0}, {"cell": [4, 2], "wait": 0}, {"cell": [4, 4], "wait": 0}]
	var loop := _fixture({"type": "patrol"}, {"route": route})
	check(_choose(loop) == "right" and _choose(loop, 60, Vector2i(4, 2)) == "down" and _choose(loop, 120, Vector2i(4, 4)) == "up", "Loop patrol advances in order and returns toward the first point")
	var pingpong := _fixture({"type": "patrol"}, {"route": route, "route_mode": "pingpong"})
	check(_choose(pingpong) == "right" and _choose(pingpong, 60, Vector2i(4, 2)) == "down" and _choose(pingpong, 120, Vector2i(4, 4)) == "up" and _choose(pingpong, 180, Vector2i(4, 2)) == "left" and _choose(pingpong, 240, Vector2i(2, 2)) == "right", "Pingpong patrol reverses at both ends and preserves direction")
	var f := _fixture({"type": "patrol"}, {"route": [{"cell": [2, 2], "wait": 2}, {"cell": [4, 2], "wait": 0}]})
	check(_choose(f) == "wait" and _choose(f, 119) == "wait" and _choose(f, 120) == "right", "Patrol dwell uses an exact tick deadline")
	check(_choose(_fixture(_gate({"type": "patrol"}))) == "left", "An empty route fails")
	f = _fixture({"type": "patrol"}, {"route": [{"cell": [2, 2], "wait": 0}]})
	check(_choose(f) == "wait" and _choose(f, 60) == "wait", "A one-point route stays in place without an evaluation loop")
	f = _fixture({"type": "selector", "children": [{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 1}, {"type": "act", "action": "up"}]}, {"type": "patrol"}]}, {"route": [{"cell": [2, 2], "wait": 0}, {"cell": [4, 2], "wait": 2}]})
	check(_choose(f) == "right" and _choose(f, 60, Vector2i(4, 2)) == "wait", "Patrol reaches its second point and begins dwelling")
	_enemies(f, [[4, 3]])
	check(_choose(f, 120) == "up", "Enemy branch interrupts patrol dwell")
	_enemies(f, [])
	check(_choose(f, 180) == "wait" and _choose(f, 299) == "wait" and _choose(f, 300) == "left", "Patrol retains its route index after interruption and restarts dwell")
	var one_way := [{"name": "right", "quota": 1}, {"name": "wait", "quota": 1}]
	f = _fixture({"type": "patrol"}, {"actions": one_way, "route": [{"cell": [1, 2], "wait": 0}, {"cell": [4, 2], "wait": 0}]})
	check(_choose(f) == "right", "Patrol skips an unreachable point and tries the next within this decision")
	f = _fixture({"type": "sequence", "children": [{"type": "invert", "children": [{"type": "patrol"}]}, {"type": "act", "action": "right"}]}, {"actions": one_way, "route": [{"cell": [1, 2], "wait": 0}]})
	check(_choose(f) == "right", "Patrol fails when every route point is unreachable")
	f = _fixture({"type": "patrol"}, {"actions": one_way, "route": [{"cell": [2, 2], "wait": 0}, {"cell": [1, 2], "wait": 0}]})
	check(_choose(f) == "wait", "A patrol that reached a point but cannot move after its bounded scan stays in place")

func _contract_regressions() -> void:
	var no_right := SimulationFixture.ACTIONS.filter(func(action: Dictionary) -> bool: return action.name != "right")
	var patrol := _fixture({"type": "selector", "children": [{"type": "patrol"}, {"type": "act", "action": "down"}]},
		{"actions": no_right, "route_mode": "pingpong", "route": [{"cell": [2, 2], "wait": 0}, {"cell": [3, 2], "wait": 0}, {"cell": [4, 2], "wait": 0}]})
	var decisions: Array[String] = []
	for time in [0, 60, 120, 180]: decisions.append(_choose(patrol, time))
	decisions.append(_choose(patrol, 240, Vector2i(2, 3)))
	check(decisions == ["wait", "wait", "wait", "down", "up"], "AC3.6 / R4: pingpong scans three entries (1,2,1) on decision four, fails, then keeps its index and returns toward point zero")
	var memory := _fixture({"type": "selector", "children": [
		{"type": "sequence", "children": [{"type": "cooldown", "ticks": 5, "children": [{"type": "forget", "key": "last_enemy"}]}, {"type": "act", "action": "pick"}]},
		{"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "act", "action": "up"}]}]})
	_enemies(memory, [[3, 2]])
	for action: Dictionary in memory.observation.actions:
		if action.name == "pick": action.enabled = false
	var first := _choose(memory)
	var first_memory: Dictionary = memory.runtime.memory.duplicate()
	var second := _choose(memory, 60)
	check(first == "wait" and first_memory.is_empty() and second == "up" and memory.runtime.memory.last_enemy == Vector2i(3, 2), "AC3.6 / R5: a root retry preserves forget; only the next action opportunity records the enemy again during cooldown")

func _random_vectors() -> void:
	var fixture := StrictJson.parse(FileAccess.get_file_as_string("res://tests/fixtures/splitmix64.json"))
	check(fixture.ok, "Shared SplitMix64 vectors parse")
	for sample: Dictionary in fixture.value:
		var state: int = sample.seed
		if sample.has("action_priority"):
			state = SplitMix64.actor_state(sample.seed, sample.action_priority)
			check(state == sample.state, "The seed and Priority select the reference initial state")
		var stream := SplitMix64.new(state)
		var indexed := SplitMix64.new(state)
		for words: Array in sample.words:
			var value := stream.next_word()
			check([value >> 32 & 0xffffffff, value & 0xffffffff] == words and indexed.index(7) == words[0] % 7,
				"SplitMix64 produces the reference 64-bit word and selects using its high half")

func _distinct_actor_streams() -> void:
	var states := {}
	for seed in range(21):
		for priority in range(1, 11):
			states[SplitMix64.actor_state(seed, priority)] = true
	check(states.size() == 210, "All 210 seed and Priority pairs have distinct initial states")
	var first := SplitMix64.new(SplitMix64.actor_state(5, 2))
	var second := SplitMix64.new(SplitMix64.actor_state(6, 1))
	for index in 5:
		check(first.next_word() != second.next_word(), "(5, 2) and (6, 1) differ at word %d" % index)

func _wander() -> void:
	var area := {Vector2i(2, 2): true, Vector2i(2, 1): true, Vector2i(3, 2): true, Vector2i(2, 3): true}
	var tree := {"type": "wander"}
	var f := _fixture(tree, {"wander_area": "area", "wander_inertia": 100})
	var props: Dictionary = f.properties
	f.runtime = BehaviorRuntime.new(Vector2i(7, 7), props, tree, [], area, 0)
	f.observation.self.last_action = {"action": "right", "success": true}
	check(_choose(f) == "right" and f.runtime.snapshot().path == ["wander"], "A 100 percent inertia keeps the previous allowed direction and remains running")
	f.observation.seen.cameras = [{"blocked": true, "position": [3, 2]}]
	f.observation.seen.terrain = [{"blocked": true, "cell": [2, 1]}]
	check(_choose(f) == "down", "Wander ignores known terrain, seen occupants and cells outside the area")
	f.observation.seen.terrain.append({"blocked": true, "cell": [2, 3]})
	check(_choose(f) == "wait", "No candidate waits")
	f = _fixture(tree, {"wander_area": "area"})
	f.runtime = BehaviorRuntime.new(Vector2i(7, 7), f.properties, tree, [], area, 0)
	check(_choose(f, 0, Vector2i(1, 1)) == "right", "Outside uses the nearest reachable cell")
	f.observation.self.last_action = {}
	var moves := ["up", "down", "right"]
	check(_choose(f, 60, Vector2i(2, 2)) == moves[SplitMix64.new(0).index(3)], "Returning to the area did not consume a random word")
	f = _fixture(_gate(tree))
	check(_choose(f) == "left", "Missing wander reference fails the branch")

func _run() -> void:
	_composites()
	_leaves()
	_paths()
	_maps()
	_patrols()
	_contract_regressions()
	_random_vectors()
	_distinct_actor_streams()
	_wander()
	finish("Behavior runtime")
