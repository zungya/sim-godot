## Exact forecast entry costs, including camera checks on the old cell at integer arrivals.
## Forecasts are only candidate heuristics; measured events always come from the native review.
class_name AnalysisDynamicCosts extends RefCounted
var quantum: int
var layers: int
var count: int
var storage_count: int
var locations := PackedInt32Array()
var slots := PackedInt32Array()
var detector: Array[PackedInt32Array] = []
var settled: Array[PackedInt32Array] = []
var before_settled: Array[PackedInt32Array] = []
var prefix: Array[PackedInt64Array] = []
var boundary: Array[PackedInt64Array] = []
var settled_boundary: Array[PackedInt64Array] = []
var occupied_prefix: Array[PackedInt32Array] = []
var occupied: Array = []
var _sources: Array
var _sets: Array[PackedInt32Array] = [PackedInt32Array()]
var _set_ids := {}
var _masks := {0: 0}
var _deltas := {}
var _size: Vector2i
var _blockers := {}
var sparse := false
var _timeline: AnalysisTimeline
var _last_cells: Array = []
var _last_pair: Array = []

func build(document: SceneDocument, settings: Dictionary, sources: AnalysisDynamicRules, timeline: AnalysisTimeline, task, sparse_mode := false, allowed_cells: Dictionary = {}) -> void:
	sparse = sparse_mode
	_timeline = timeline
	_sources = sources.sources
	_size = document.grid_size()
	count = _size.x * _size.y
	slots.resize(count)
	slots.fill(-1)
	for cell in count:
		if allowed_cells.is_empty() or allowed_cells.has(cell):
			slots[cell] = locations.size()
			locations.append(cell)
		if cell % 256 == 0 and not await task.checkpoint(): return
	storage_count = locations.size()
	var actor := document.node(settings.intruder).props
	quantum = 60 / actor.quota
	layers = settings.time_limit * 60 / quantum
	var bits := CellOccupancy.occupancy_bits(actor.independent_occupy, actor.collision_layer)
	for id in document.ids():
		var node := document.node(id)
		if node.type != &"character" or id == settings.intruder: continue
		if CellOccupancy.shared_bits(bits, CellOccupancy.occupancy_bits(node.props.independent_occupy, node.props.collision_layer)) != 0 or (document.node("map").props.interaction_rule == "capture" and node.props.faction != actor.faction): _blockers[id] = true
	if sparse: return
	var previous: Array = await _coverage(timeline.frames[0], task)
	if task.cancelled: return
	var at := _occupied(timeline.frames[0])
	var accumulated := PackedInt64Array()
	accumulated.resize(storage_count)
	var hits := PackedInt32Array()
	hits.resize(storage_count)
	var zero := PackedInt64Array()
	zero.resize(storage_count)
	var cursor := 1
	for layer in layers + 1:
		var time := layer * quantum
		var pre: PackedInt32Array = previous[1]
		var delta := zero
		var last_delta := zero
		var end_at := at
		while cursor < timeline.times.size() and timeline.times[cursor] <= time:
			var next: Array = await _coverage(timeline.frames[cursor], task)
			if task.cancelled: return
			var next_at := _occupied(timeline.frames[cursor])
			var union_at := at.duplicate()
			union_at.merge(next_at)
			if not union_at.is_empty():
				hits = hits.duplicate()
				for location: int in union_at: hits[slots[location]] += 1
			if previous[0] != next[0] or previous[1] != next[1]:
				accumulated = accumulated.duplicate()
				if timeline.times[cursor] == time:
					delta = PackedInt64Array()
					delta.resize(storage_count)
					last_delta = PackedInt64Array()
					last_delta.resize(storage_count)
				for cell in storage_count:
					if cell % 256 == 0 and not await task.checkpoint(): return
					var d := enter(previous[0][cell], next[0][cell])
					var v := enter(previous[1][cell], next[1][cell])
					accumulated[cell] += d + v
					if timeline.times[cursor] == time:
						delta[cell] = d + v
						last_delta[cell] = v
			if timeline.times[cursor] == time:
				pre = previous[1]
				end_at = union_at
			else:
				pre = next[1]
				end_at = next_at
			previous = next
			at = next_at
			cursor += 1
		detector.append(previous[0])
		settled.append(previous[1])
		before_settled.append(pre)
		prefix.append(accumulated)
		boundary.append(delta)
		settled_boundary.append(last_delta)
		occupied_prefix.append(hits)
		occupied.append(end_at)
		task.update_progress(float(layer + 1) / (layers + 1))
		if not await task.checkpoint(): return

func opening(location: int) -> int:
	if sparse:
		var value := 0
		var cell := Vector2i(location % _size.x, location / _size.x)
		for source: Dictionary in _sources:
			if source.type.coverage(_timeline.frames[0], source.node).has(cell): value += source.risk
		return value
	return enter(0, detector[0][slots[location]]) + enter(0, settled[0][slots[location]])

## Negative means a forecast occupancy conflict. The union forbids simultaneous hand-offs.
func edge(start: int, finish: int, from: int, to: int) -> int:
	if sparse: return _sparse_edge(start * quantum, finish * quantum, from, to, false)
	if occupied_prefix[finish][slots[from]] != occupied_prefix[start][slots[from]] or occupied[finish].has(to): return -1
	var a := slots[from]
	var b := slots[to]
	return prefix[finish][a] - prefix[start][a] - settled_boundary[finish][a] \
		+ enter(detector[finish][a], detector[finish][b]) + enter(before_settled[finish][a], settled[finish][b])

func before_cut(start: int, cut: int, location: int) -> int:
	if sparse: return _sparse_edge(start * quantum, cut * quantum, location, location, true)
	if cut <= start: return 0
	var slot := slots[location]
	return prefix[cut][slot] - boundary[cut][slot] - prefix[start][slot]

func enter(before: int, after: int) -> int:
	if before == after or after == 0: return 0
	var key := (before << 32) | after
	if _deltas.has(key): return _deltas[key]
	var value := 0
	for index: int in _sets[after]:
		if index not in _sets[before]: value += _sources[index].risk
	_deltas[key] = value
	return value

func _coverage(frame: Dictionary, task) -> Array:
	var geometries: Array = []
	for source: Dictionary in _sources: geometries.append(source.type.coverage(frame, source.node))
	if not _last_pair.is_empty() and geometries == _last_cells: return _last_pair
	var result: Array = []
	for phase in ["detector", "settled"]:
		var masks := PackedInt64Array()
		masks.resize(storage_count)
		var sparse := {}
		for index in _sources.size():
			var source: Dictionary = _sources[index]
			if source.type.phase != phase: continue
			var cells: Dictionary = geometries[index]
			var seen := 0
			for cell: Vector2i in cells:
				seen += 1
				if seen % 128 == 0 and not await task.checkpoint(): return []
				var location := slots[cell.y * _size.x + cell.x]
				if location < 0: continue
				if _sources.size() <= 63: masks[location] |= 1 << index
				else:
					if not sparse.has(location): sparse[location] = PackedInt32Array()
					sparse[location].append(index)
		var ids := PackedInt32Array()
		ids.resize(storage_count)
		for cell in storage_count:
			if cell % 256 == 0 and not await task.checkpoint(): return []
			if _sources.size() <= 63:
				var mask := masks[cell]
				if not _masks.has(mask):
					var indices := PackedInt32Array()
					for index in _sources.size():
						if mask & (1 << index): indices.append(index)
					_masks[mask] = _intern(indices)
				ids[cell] = _masks[mask]
			elif sparse.has(cell): ids[cell] = _intern(sparse[cell])
		result.append(ids)
	_last_cells = geometries
	_last_pair = result
	return result

func _intern(indices: PackedInt32Array) -> int:
	var key := str(indices)
	if _set_ids.has(key): return _set_ids[key]
	var index := _sets.size()
	_sets.append(indices)
	_set_ids[key] = index
	return index

func _occupied(frame: Dictionary) -> Dictionary:
	var result := {}
	for id: String in frame.characters:
		if _blockers.has(id):
			var cell: Vector2i = frame.characters[id].position
			var location := cell.y * _size.x + cell.x
			if slots[location] >= 0: result[location] = id
	return result

func _sparse_edge(start: int, finish: int, from: int, to: int, strict: bool) -> int:
	var a := Vector2i(from % _size.x, from / _size.x)
	var b := Vector2i(to % _size.x, to / _size.x)
	var frame := _timeline.sample(start)
	var inside := PackedByteArray()
	inside.resize(_sources.size())
	for index in _sources.size(): inside[index] = 1 if _sources[index].type.coverage(frame, _sources[index].node).has(a) else 0
	var value := 0
	for index in range(_frame_index(start) + 1, _timeline.times.size()):
		var time := _timeline.times[index]
		if time > finish or (strict and time == finish): break
		var next: Dictionary = _timeline.frames[index]
		var occupied := _occupied(frame)
		occupied.merge(_occupied(next))
		if not strict and occupied.has(from): return -1
		for source_index in _sources.size():
			var source: Dictionary = _sources[source_index]
			if time == finish and source.type.phase != "detector": continue
			var now: bool = source.type.coverage(next, source.node).has(a)
			if now and inside[source_index] == 0: value += source.risk
			inside[source_index] = 1 if now else 0
		frame = next
	if strict: return value
	var end := _timeline.sample(finish)
	var occupied := _occupied(_timeline.sample(maxi(start, finish - 1)))
	occupied.merge(_occupied(end))
	if occupied.has(to): return -1
	for index in _sources.size():
		var source: Dictionary = _sources[index]
		var now: bool = source.type.coverage(end, source.node).has(b)
		if now and inside[index] == 0: value += source.risk
	return value

func _frame_index(time: int) -> int:
	var low := 0
	var high := _timeline.times.size()
	while low + 1 < high:
		var mid := (low + high) / 2
		if _timeline.times[mid] <= time: low = mid
		else: high = mid
	return low
