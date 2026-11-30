## Independent real-action state enumeration: cell, facing, removed targets and optional forced entry.
## Adapted from Claude Code's phase-2 review probe; never calls the production graph/search/path.
class_name AnalysisOracle extends RefCounted

const NAMES: Array[String] = ["up", "down", "left", "right"]
const MOVES: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const NEVER := 1 << 60
const SCALE := 1000000000.0

class Queue extends RefCounted:
	var a := PackedFloat64Array()
	var b := PackedInt64Array()
	var c := PackedInt32Array()

	func empty() -> bool:
		return c.is_empty()

	func _less(i: int, j: int) -> bool:
		return a[i] < a[j] or (a[i] == a[j] and b[i] < b[j])

	func _swap(i: int, j: int) -> void:
		var x := a[i]
		a[i] = a[j]
		a[j] = x
		var y := b[i]
		b[i] = b[j]
		b[j] = y
		var z := c[i]
		c[i] = c[j]
		c[j] = z

	func push(x: float, y: int, z: int) -> void:
		a.append(x)
		b.append(y)
		c.append(z)
		var at := c.size() - 1
		while at > 0:
			var up := (at - 1) / 2
			if not _less(at, up): break
			_swap(at, up)
			at = up

	func pop() -> int:
		var top := c[0]
		var last := c.size() - 1
		_swap(0, last)
		a.resize(last)
		b.resize(last)
		c.resize(last)
		var at := 0
		while true:
			var low := 2 * at + 1
			if low >= last: break
			if low + 1 < last and _less(low + 1, low): low += 1
			if not _less(low, at): break
			_swap(low, at)
			at = low
		return top

class Truth extends RefCounted:
	var w := 0
	var h := 0
	var facing := 0
	var can_destroy := false
	var moves := PackedInt32Array([0, 0, 0, 0])
	var jumps := {}
	var items := {}
	var entries := {}
	var inside := {}
	var weights := PackedInt64Array()
	var bits := 0

func _pick(node: SceneNode, rules: Array, type: String) -> int:
	var best := -1
	var rank := -1
	for index in rules.size():
		var rule: Dictionary = rules[index]
		if rule.type != type or rule.node_type != String(node.type): continue
		var level := -1
		if rule.target == "node:" + node.id: level = 2
		elif node.type == &"terrain" and rule.target == "kind:" + node.props.kind: level = 1
		elif rule.target == "all": level = 0
		if level > rank:
			rank = level
			best = index
	return best

func _shares(actor: Dictionary, other: Dictionary) -> bool:
	var mine: int = actor.collision_layer if actor.independent_occupy else 0
	var theirs: int = other.collision_layer if other.independent_occupy else 0
	return (mine & theirs) != 0

func model(doc: SceneDocument, intruder: String, rules: Array) -> Truth:
	var t := Truth.new()
	t.w = doc.grid_size().x
	t.h = doc.grid_size().y
	var actor: Dictionary = doc.node(intruder).props
	t.facing = NAMES.find(actor.facing)
	var step: int = 60 / int(actor.quota)
	var can_jump := false
	for row: Dictionary in actor.actions:
		var direction := NAMES.find(row.name)
		if direction >= 0: t.moves[direction] = int(row.quota) * step
		if row.name == "destroy": t.can_destroy = true
		if row.name == "jump": can_jump = true
	for rule: Dictionary in rules:
		t.weights.append(int(round(-log(1.0 - minf(float(rule.pd), 1.0 - 1e-9)) * SCALE)))
	for type: StringName in [&"camera", &"object", &"terrain"]:
		for id in doc.ids():
			var node := doc.node(id)
			if node.type != type: continue
			var props: Dictionary = node.props
			if type == &"terrain" and props.kind.is_empty(): continue
			var cells: Array = props.cells.keys() if type == &"terrain" else [props.position]
			for cell: Vector2i in cells:
				var at := cell.y * t.w + cell.x
				if not t.items.has(at): t.items[at] = []
				t.items[at].append({"id": id, "blocks": type != &"object" and _shares(actor, props), "can": props.can_be_destroyed,
					"units": int(props.destroy_quota_cost) * step, "rule": _pick(node, rules, "destroy"), "bit": -1})
	for at: int in t.items:
		if not t.items[at].any(func(item: Dictionary) -> bool: return item.blocks): continue
		for item: Dictionary in t.items[at]:
			if item.can:
				item.bit = t.bits
				t.bits += 1
	for id in doc.ids():
		var node := doc.node(id)
		if node.type == &"jump" and can_jump:
			var from: int = node.props.start.y * t.w + node.props.start.x
			if not t.jumps.has(from): t.jumps[from] = [int(node.props.end.y) * t.w + int(node.props.end.x), int(node.props.quota_cost) * step]
		if node.type not in [&"terrain", &"area", &"detection"]: continue
		if node.type == &"terrain" and node.props.kind.is_empty(): continue
		if node.type == &"detection" and node.props.faction == actor.faction: continue
		t.inside[id] = node.props.cells
		for kind in ["pass", "enter"]:
			var rule := _pick(node, rules, kind)
			if rule < 0: continue
			for cell: Vector2i in node.props.cells:
				var at := cell.y * t.w + cell.x
				if not t.entries.has(at): t.entries[at] = []
				t.entries[at].append([rule, id, kind])
	return t

func _front(t: Truth, at: int, direction: int) -> int:
	var next: Vector2i = Vector2i(at % t.w, at / t.w) + MOVES[direction]
	if next.x < 0 or next.y < 0 or next.x >= t.w or next.y >= t.h: return -1
	return next.y * t.w + next.x

func _down(item: Dictionary, mask: int) -> bool:
	return item.bit >= 0 and ((mask >> int(item.bit)) & 1) == 1

func _blocked(t: Truth, at: int, mask: int) -> bool:
	for item: Dictionary in t.items.get(at, []):
		if item.blocks and not _down(item, mask): return true
	return false

## The next kernel target, only when every remaining blocker is destroyable and carries a destroy rule.
func _target(t: Truth, at: int, mask: int) -> Dictionary:
	for item: Dictionary in t.items.get(at, []):
		if item.blocks and not _down(item, mask) and (not item.can or item.rule < 0): return {}
	for item: Dictionary in t.items.get(at, []):
		if item.can and not _down(item, mask): return item
	return {}

func _entered(t: Truth, before: int, at: int, mask: int) -> Array:
	var result: Array = []
	for entry: Array in t.entries.get(at, []):
		var source: String = entry[1]
		if entry[2] == "pass":
			var removed := false
			for item: Dictionary in t.items.get(at, []):
				if item.id == source and _down(item, mask): removed = true
			if not removed: result.append(entry)
		elif before < 0 or not t.inside[source].has(Vector2i(before % t.w, before / t.w)):
			result.append(entry)
	return result

func _cost(t: Truth, events: Array) -> int:
	var total := 0
	for event: Array in events: total += t.weights[event[0]]
	return total

## Every state reachable by real actions: cell, facing and the exact set of destroyed targets.
func explore(t: Truth, c0: int, f0: int, m0: int, goal: int, restricted: bool) -> Dictionary:
	var ids := {[c0, f0, m0, -1]: 0}
	var cells := PackedInt32Array([c0])
	var faces := PackedByteArray([f0])
	var masks := PackedInt64Array([m0])
	var locks := PackedInt32Array([-1])
	var first := PackedInt32Array()
	var to := PackedInt32Array()
	var units := PackedInt32Array()
	var risks := PackedInt64Array()
	var cursor := 0
	while cursor < cells.size():
		if cells.size() > 12000: return {"ok": false}
		first.append(to.size())
		var c := cells[cursor]
		var f: int = faces[cursor]
		var m := masks[cursor]
		var locked := locks[cursor]
		cursor += 1
		if c == goal: continue
		var out: Array = []
		for d in 4:
			if t.moves[d] == 0: continue
			var n := _front(t, c, d)
			if n < 0 or _blocked(t, n, m):
				if locked < 0 and d != f: out.append([c, d, m, t.moves[d], 0, -1])
			elif locked < 0 or n == locked:
				out.append([n, d, m, t.moves[d], _cost(t, _entered(t, c, n, m)), -1])
		if t.jumps.has(c) and not _blocked(t, t.jumps[c][0], m):
			var e: int = t.jumps[c][0]
			if locked < 0 or e == locked: out.append([e, f, m, t.jumps[c][1], _cost(t, _entered(t, c, e, m)), -1])
		if t.can_destroy:
			var ahead := _front(t, c, f)
			if ahead >= 0 and _blocked(t, ahead, m) and (locked < 0 or ahead == locked):
				var item := _target(t, ahead, m)
				if not item.is_empty():
					out.append([c, f, m | (1 << int(item.bit)), item.units, t.weights[item.rule] if item.rule >= 0 else 0, ahead if restricted else -1])
		for row: Array in out:
			var key: Array = [row[0], row[1], row[2], row[5]]
			if not ids.has(key):
				ids[key] = cells.size()
				cells.append(row[0])
				faces.append(row[1])
				masks.append(row[2])
				locks.append(row[5])
			to.append(ids[key])
			units.append(row[3])
			risks.append(row[4])
	first.append(to.size())
	return {"ok": true, "cells": cells, "first": first, "to": to, "units": units, "risks": risks}

func solve(g: Dictionary, mode: int, opening: int, risk_cost := 10.0) -> Dictionary:
	var n: int = g.cells.size()
	var main := PackedFloat64Array()
	main.resize(n)
	main.fill(INF)
	var time := PackedInt64Array()
	time.resize(n)
	time.fill(NEVER)
	var done := PackedByteArray()
	done.resize(n)
	done.fill(0)
	var first: PackedInt32Array = g.first
	var to: PackedInt32Array = g.to
	var units: PackedInt32Array = g.units
	var risks: PackedInt64Array = g.risks
	main[0] = 0.0 if mode == 0 else (float(opening) if mode == 1 else opening / SCALE)
	time[0] = 0
	var q := Queue.new()
	q.push(main[0], 0, 0)
	while not q.empty():
		var u := q.pop()
		if done[u] != 0: continue
		done[u] = 1
		for e in range(first[u], first[u + 1]):
			var v := to[e]
			if done[v] != 0: continue
			var step: float = float(units[e]) if mode == 0 else (float(risks[e]) if mode == 1 else risks[e] / SCALE + units[e] / 60.0 / risk_cost)
			var value := main[u] + step
			var at := time[u] + units[e]
			if value < main[v] or (value == main[v] and at < time[v]):
				main[v] = value
				time[v] = at
				q.push(value, at, v)
	return {"main": main, "time": time}

func best(g: Dictionary, goal: int, solved: Dictionary) -> Array:
	var main := INF
	var time := NEVER
	for s in g.cells.size():
		if g.cells[s] != goal: continue
		if solved.main[s] < main or (solved.main[s] == main and solved.time[s] < time):
			main = solved.main[s]
			time = solved.time[s]
	return [main, time]

func _to_goal(g: Dictionary, goal: int) -> PackedInt64Array:
	var n: int = g.cells.size()
	var first: PackedInt32Array = g.first
	var to: PackedInt32Array = g.to
	var units: PackedInt32Array = g.units
	var incoming: Array = []
	incoming.resize(n)
	for s in n: incoming[s] = []
	for u in n:
		for e in range(first[u], first[u + 1]): incoming[to[e]].append([u, units[e]])
	var left := PackedInt64Array()
	left.resize(n)
	left.fill(NEVER)
	var q := Queue.new()
	for s in n:
		if g.cells[s] == goal:
			left[s] = 0
			q.push(0.0, 0, s)
	var done := PackedByteArray()
	done.resize(n)
	done.fill(0)
	while not q.empty():
		var v := q.pop()
		if done[v] != 0: continue
		done[v] = 1
		for row: Array in incoming[v]:
			var value: int = left[v] + int(row[1])
			if value < left[row[0]]:
				left[row[0]] = value
				q.push(float(value), 0, row[0])
	return left

func lowest_pi(g: Dictionary, goal: int, response: int, opening: int) -> float:
	var left := _to_goal(g, goal)
	if left[0] <= response: return 0.0
	var solved := solve(g, 1, opening)
	var first: PackedInt32Array = g.first
	var to: PackedInt32Array = g.to
	var main: PackedFloat64Array = solved.main
	var best := INF
	for u in g.cells.size():
		if main[u] == INF: continue
		for e in range(first[u], first[u + 1]):
			if left[to[e]] <= response: best = minf(best, main[u])
	return 1.0 - exp(-best / SCALE)

func opening(t: Truth, start: int) -> int:
	return _cost(t, _entered(t, -1, start, 0))

func path_risk(path: Dictionary) -> int:
	var result := 0
	for event: Dictionary in path.events: result += roundi(-log(1.0 - minf(event.pd, 1.0 - 1e-9)) * SCALE)
	return result
