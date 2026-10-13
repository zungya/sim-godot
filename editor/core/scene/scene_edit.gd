class_name SceneEdit extends RefCounted

var label: String
var before: Dictionary = {}
var after: Dictionary = {}
var structural := false
var positions: Dictionary = {}

func apply(doc: SceneDocument) -> void:
	for id in after:
		if after[id] == null: doc.remove_node(id)
		else: doc.put_node(after[id])

func revert(doc: SceneDocument) -> void:
	for id in before:
		if before[id] == null: doc.remove_node(id)
		elif not positions.has(id): doc.put_node(before[id])
	var deleted: Array = positions.keys()
	deleted.sort_custom(func(a: String, b: String) -> bool: return positions[a] < positions[b])
	for id in deleted: doc.put_node(before[id], positions[id])

func changed_ids() -> PackedStringArray:
	return PackedStringArray(after.keys())

func merge(next: SceneEdit) -> void:
	for id in next.before:
		if not before.has(id):
			before[id] = next.before[id]
		if not positions.has(id) and next.positions.has(id) and before[id] != null:
			positions[id] = next.positions[id]
		after[id] = next.after[id]
		if before[id] == null and after[id] == null:
			before.erase(id)
			after.erase(id)
	structural = structural or next.structural
