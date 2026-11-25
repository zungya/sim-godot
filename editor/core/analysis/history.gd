## Persistent sets of fully breached cells. Fingerprints accelerate exact set comparisons.
class_name AnalysisBreachHistory extends RefCounted
var cells := PackedInt32Array()
var parents := PackedInt32Array()
var fingerprints := PackedInt64Array()
var counts := PackedInt32Array()
var _intern := {}

func contains(history: int, cell: int) -> bool:
	while history >= 0:
		if cells[history] == cell: return true
		history = parents[history]
	return false

func push(history: int, cell: int) -> int:
	if contains(history, cell): return history
	var key := ((history + 1) << 14) | cell
	if _intern.has(key): return _intern[key]
	var id := cells.size()
	cells.append(cell)
	parents.append(history)
	fingerprints.append((fingerprints[history] if history >= 0 else 0) ^ hash(cell))
	counts.append((counts[history] if history >= 0 else 0) + 1)
	_intern[key] = id
	return id

func same(a: int, b: int) -> bool:
	if a == b: return true
	if a < 0 or b < 0 or fingerprints[a] != fingerprints[b] or counts[a] != counts[b]: return false
	while a >= 0:
		if not contains(b, cells[a]): return false
		a = parents[a]
	return true
