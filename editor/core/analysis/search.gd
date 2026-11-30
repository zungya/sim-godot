## Shared heap and path reconstruction for the cooperative searches.
class_name AnalysisSearch extends RefCounted

const UNREACHED := 1 << 60

class Heap extends RefCounted:
	var keys := PackedFloat64Array()
	var ties := PackedInt64Array()
	var items := PackedInt32Array()

	func is_empty() -> bool:
		return items.is_empty()

	func _before(a: int, b: int) -> bool:
		return keys[a] < keys[b] or (keys[a] == keys[b] and ties[a] < ties[b])

	func _swap(a: int, b: int) -> void:
		var key := keys[a]
		keys[a] = keys[b]
		keys[b] = key
		var tie := ties[a]
		ties[a] = ties[b]
		ties[b] = tie
		var item := items[a]
		items[a] = items[b]
		items[b] = item

	func push(key: float, tie: int, item: int) -> void:
		keys.append(key)
		ties.append(tie)
		items.append(item)
		var index := items.size() - 1
		while index > 0:
			var parent := (index - 1) / 2
			if not _before(index, parent): break
			_swap(index, parent)
			index = parent

	func pop() -> int:
		var top := items[0]
		var last := items.size() - 1
		_swap(0, last)
		keys.resize(last)
		ties.resize(last)
		items.resize(last)
		var index := 0
		while true:
			var left := 2 * index + 1
			if left >= last: break
			var child := left
			if left + 1 < last and _before(left + 1, left): child = left + 1
			if not _before(child, index): break
			_swap(child, index)
			index = child
		return top

static func steps(graph: AnalysisGraph, inbound: PackedInt32Array, state: int) -> Array:
	var steps: Array = []
	while inbound[state] >= 0:
		var edge := inbound[state]
		if graph.via[edge] <= AnalysisGraph.JUMP: steps.append([graph.cell_of[graph.to[edge]], int(graph.via[edge])])
		state = graph.from[edge]
	steps.reverse()
	return steps

static func follow(graph: AnalysisGraph, next: PackedInt32Array, state: int) -> Array:
	var steps: Array = []
	while next[state] >= 0:
		var edge := next[state]
		if graph.via[edge] <= AnalysisGraph.JUMP: steps.append([graph.cell_of[graph.to[edge]], int(graph.via[edge])])
		state = graph.to[edge]
	return steps

static func loopless(start: int, steps: Array) -> Array:
	var result: Array = []
	var kept := {start: 0}
	for step: Array in steps:
		var cell: int = step[0]
		if kept.has(cell):
			var size: int = kept[cell]
			while result.size() > size: kept.erase(result.pop_back()[0])
		else:
			result.append(step)
			kept[cell] = result.size()
	return result
