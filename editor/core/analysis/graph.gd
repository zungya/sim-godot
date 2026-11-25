## Static action graph. Breaching a cell advances through its targets before entry.
class_name AnalysisGraph extends RefCounted

const MOVES := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const NAMES := ["up", "down", "left", "right"]
const JUMP := 4
const TURN := 5
const BREAK := 6
# Quantize each event once, so risk addition is independent of visitation order.
const RISK_SCALE := 1000000000
var size: Vector2i
var blocked := {}
var breach := {}
var moves := PackedInt32Array([0, 0, 0, 0])
var jumps := {}
var facing: int
var entry_rules := {}
var source_cells := {}
var ignored_rules: Array = []
var base := PackedInt32Array()
var cell_of := PackedInt32Array()
var face_of := PackedByteArray()
var stage_of := PackedInt32Array()
var first := PackedInt32Array()
var from := PackedInt32Array()
var to := PackedInt32Array()
var cost := PackedInt32Array()
var risks := PackedInt64Array()
var via := PackedByteArray()
var rfirst := PackedInt32Array()
var redge := PackedInt32Array()
var actor: Dictionary
var destroy_rules := {}

func _init(document: SceneDocument = null, intruder := "", rules: Array = [], registry: AnalysisRules = null, removed: Dictionary = {}, build_states := true) -> void:
	if document != null: build(document, intruder, rules, registry, removed, build_states)

## The optional checkpoint yields only in dynamic tasks; the static constructor stays synchronous.
func build(document: SceneDocument, intruder: String, rules: Array, registry: AnalysisRules, removed: Dictionary = {}, build_states := true, checkpoint := Callable()) -> void:
	size = document.grid_size()
	actor = document.node(intruder).props
	facing = NAMES.find(actor.facing)
	var can_destroy := false
	var can_jump := false
	for action: Dictionary in actor.actions:
		var direction := NAMES.find(action.name)
		if direction >= 0: moves[direction] = action.quota * 60 / actor.quota
		if action.name == "destroy": can_destroy = true
		if action.name == "jump": can_jump = true
	var operations := 0
	var blockers := {}
	var destroyable := {}
	for id in document.ids():
		if checkpoint.is_valid() and not await checkpoint.call(): return
		var node := document.node(id)
		var props := node.props
		var cells: Dictionary = {}
		if node.type in [&"terrain", &"area", &"detection"]:
			if node.type == &"terrain" and props.kind.is_empty(): continue
			cells = props.cells.duplicate()
		elif node.type in [&"camera", &"object"]:
			cells[props.position] = true
		elif node.type == &"jump" and can_jump:
			var start := index(props.start)
			if not jumps.has(start): jumps[start] = [index(props.end), props.quota_cost * 60 / actor.quota]
			continue
		else: continue
		for cell: Vector2i in cells.keys():
			operations += 1
			if operations % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
			if removed.has([id, cell]): cells.erase(cell)
		source_cells[id] = cells
		var matched := registry.resolve(node, rules)
		if node.type == &"detection" and props.faction == actor.faction:
			for rule: int in matched: ignored_rules.append({"rule": rule, "source": id, "reason": "same_faction"})
			matched = []
		for rule: int in matched:
			var row: Dictionary = rules[rule]
			var type := registry.find(row.type)
			if type.dynamic:
				if node.type == &"camera" and props.faction != actor.faction: destroy_rules[id] = []
				continue
			var event := {"rule": rule, "source": id, "kind": type.event, "pd": float(row.pd), "type": type}
			if type.event == "destroy":
				if not destroy_rules.has(id): destroy_rules[id] = []
				destroy_rules[id].append(event)
			else:
				for cell: Vector2i in cells:
					operations += 1
					if operations % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
					var location := index(cell)
					if not entry_rules.has(location): entry_rules[location] = []
					entry_rules[location].append(event)
		if node.type in [&"terrain", &"camera"] and _blocks(props):
			for cell: Vector2i in cells:
				operations += 1
				if operations % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
				var location := index(cell)
				blocked[location] = true
				if not blockers.has(location): blockers[location] = {}
				blockers[location][id] = true
	# Preserve the kernel's camera, object, terrain target order and document order.
	for type in [&"camera", &"object", &"terrain"]:
		for id in document.ids():
			if checkpoint.is_valid() and not await checkpoint.call(): return
			var node := document.node(id)
			if node.type != type or not source_cells.has(id) or not node.props.can_be_destroyed: continue
			for cell: Vector2i in source_cells[id]:
				operations += 1
				if operations % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
				var location := index(cell)
				if not blocked.has(location): continue
				if not destroyable.has(location): destroyable[location] = []
				destroyable[location].append({"source": id, "cost": node.props.destroy_quota_cost * 60 / actor.quota,
					"events": destroy_rules.get(id, [])})
	if can_destroy:
		for location: int in blockers:
			operations += 1
			if operations % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
			var waiting: Dictionary = blockers[location].duplicate()
			var sequence: Array = []
			var allowed := true
			for target: Dictionary in destroyable.get(location, []):
				sequence.append(target)
				if waiting.has(target.source):
					allowed = allowed and destroy_rules.has(target.source)
					waiting.erase(target.source)
					if waiting.is_empty(): break
			if allowed and waiting.is_empty(): breach[location] = sequence
	if build_states: await _build(checkpoint)

func _blocks(props: Dictionary) -> bool:
	return CellOccupancy.shared_bits(CellOccupancy.occupancy_bits(actor.independent_occupy, actor.collision_layer), CellOccupancy.occupancy_bits(props.independent_occupy, props.collision_layer)) != 0

func index(cell: Vector2i) -> int:
	return cell.y * size.x + cell.x

func cell(location: int) -> Vector2i:
	return Vector2i(location % size.x, location / size.x)

func front(location: int, direction: int) -> int:
	var next: Vector2i = cell(location) + MOVES[direction]
	if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y: return -1
	return index(next)

func entered(previous: int, location: int, removed: Dictionary = {}) -> Array:
	var result: Array = []
	for event: Dictionary in entry_rules.get(location, []):
		if removed.has([event.source, cell(location)]): continue
		var inside: bool = previous >= 0 and source_cells[event.source].has(cell(previous))
		if event.type.accepts_entry(inside): result.append(event)
	return result

static func risk_units(events: Array) -> int:
	var result := 0
	for event: Dictionary in events: result += roundi(-log(1.0 - minf(event.pd, 1.0 - 1e-9)) * RISK_SCALE)
	return result

func _link(source: int, target: int, duration: int, events: Array, action: int) -> void:
	from.append(source)
	to.append(target)
	cost.append(duration)
	risks.append(risk_units(events))
	via.append(action)

func _build(checkpoint := Callable()) -> void:
	var count := size.x * size.y
	base.resize(count * 4)
	for location in count:
		if location % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
		for face in 4:
			base[location * 4 + face] = cell_of.size()
			var ahead := front(location, face)
			var enters: bool = moves[face] > 0 or (jumps.has(location) and jumps[location][0] == ahead)
			var stages: int = breach[ahead].size() if breach.has(ahead) and enters else 0
			for stage in stages + 1:
				cell_of.append(location)
				face_of.append(face)
				stage_of.append(stage)
	for state in cell_of.size():
		if state % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
		first.append(to.size())
		var location := cell_of[state]
		var face := face_of[state]
		var stage := stage_of[state]
		var ahead := front(location, face)
		var enters: bool = moves[face] > 0 or (jumps.has(location) and jumps[location][0] == ahead)
		var sequence: Array = breach.get(ahead, []) if enters else []
		if stage > 0:
			if stage < sequence.size(): _link(state, state + 1, sequence[stage].cost, sequence[stage].events, BREAK)
			else:
				var removed := {}
				for target: Dictionary in sequence: removed[[target.source, cell(ahead)]] = true
				if moves[face] > 0: _link(state, base[ahead * 4 + face], moves[face], entered(location, ahead, removed), face)
				if jumps.has(location) and jumps[location][0] == ahead:
					_link(state, base[ahead * 4 + face], jumps[location][1], entered(location, ahead, removed), JUMP)
			continue
		for direction in 4:
			if moves[direction] == 0: continue
			var next := front(location, direction)
			if next < 0: continue
			if not blocked.has(next): _link(state, base[next * 4 + direction], moves[direction], entered(location, next), direction)
			elif breach.has(next) and direction != face: _link(state, base[location * 4 + direction], moves[direction], [], TURN)
		if jumps.has(location) and not blocked.has(jumps[location][0]):
			var end: int = jumps[location][0]
			_link(state, base[end * 4 + face], jumps[location][1], entered(location, end), JUMP)
		if not sequence.is_empty(): _link(state, state + 1, sequence[0].cost, sequence[0].events, BREAK)
	first.append(to.size())
	rfirst.resize(cell_of.size() + 1)
	for edge in to.size():
		if edge % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
		rfirst[to[edge] + 1] += 1
	for state in cell_of.size():
		if state % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
		rfirst[state + 1] += rfirst[state]
	redge.resize(to.size())
	var cursor := rfirst.duplicate()
	for edge in to.size():
		if edge % 128 == 0 and checkpoint.is_valid() and not await checkpoint.call(): return
		var target := to[edge]
		redge[cursor[target]] = edge
		cursor[target] += 1
