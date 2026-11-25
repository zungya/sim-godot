## Chunked immutable ancestry: no large PackedArray reallocation can monopolize a frame.
## A future (not expanded yet) slot may overwrite its parent when a better label arrives.
class_name AnalysisLabelPool extends RefCounted
const CHUNK := 262144
var size := 0
var states: Array[PackedInt32Array] = []
var parents: Array[PackedInt32Array] = []
var codes: Array[PackedByteArray] = []

func add(state: int, parent: int, code: int) -> int:
	var offset := size % CHUNK
	if offset == 0:
		var s := PackedInt32Array()
		s.resize(CHUNK)
		states.append(s)
		var p := PackedInt32Array()
		p.resize(CHUNK)
		parents.append(p)
		var c := PackedByteArray()
		c.resize(CHUNK)
		codes.append(c)
	var id := size
	size += 1
	replace(id, state, parent, code)
	return id

func replace(id: int, state: int, parent: int, code: int) -> void:
	var chunk := id / CHUNK
	var offset := id % CHUNK
	states[chunk][offset] = state
	parents[chunk][offset] = parent
	codes[chunk][offset] = code

func state(id: int) -> int:
	return states[id / CHUNK][id % CHUNK]

func parent(id: int) -> int:
	return parents[id / CHUNK][id % CHUNK]

func code(id: int) -> int:
	return codes[id / CHUNK][id % CHUNK]
