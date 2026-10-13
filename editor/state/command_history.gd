class_name CommandHistory extends RefCounted

const LIMIT := 200

class Entry extends RefCounted:
	var edit: SceneEdit
	var state: int
	var merge_key: String

var _undo: Array[Entry] = []
var _redo: Array[Entry] = []
var _sequence := 0
var _floor_state := 0

func push(edit: SceneEdit, merge_key := "") -> void:
	_redo.clear()
	_sequence += 1
	if not merge_key.is_empty() and not _undo.is_empty() and _undo.back().merge_key == merge_key:
		_undo.back().edit.merge(edit)
		_undo.back().state = _sequence
		return
	var entry := Entry.new()
	entry.edit = edit
	entry.state = _sequence
	entry.merge_key = merge_key
	_undo.append(entry)
	if _undo.size() > LIMIT:
		# Undo can only reach this retained boundary, never the original empty state.
		_floor_state = _undo.pop_front().state

func seal() -> void:
	if not _undo.is_empty(): _undo.back().merge_key = ""

func next_undo() -> SceneEdit:
	return null if _undo.is_empty() else _undo.back().edit

func next_redo() -> SceneEdit:
	return null if _redo.is_empty() else _redo.back().edit

func undo(doc: SceneDocument) -> SceneEdit:
	if not can_undo(): return null
	seal()
	var entry: Entry = _undo.pop_back()
	entry.edit.revert(doc)
	_redo.append(entry)
	seal()
	return entry.edit

func redo(doc: SceneDocument) -> SceneEdit:
	if not can_redo(): return null
	seal()
	var entry: Entry = _redo.pop_back()
	entry.edit.apply(doc)
	_undo.append(entry)
	seal()
	return entry.edit

func can_undo() -> bool:
	return not _undo.is_empty()

func can_redo() -> bool:
	return not _redo.is_empty()

func state_id() -> int:
	return _floor_state if _undo.is_empty() else _undo.back().state

func clear() -> void:
	_undo.clear()
	_redo.clear()
	_floor_state = 0
