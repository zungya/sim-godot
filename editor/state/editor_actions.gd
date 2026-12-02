class_name EditorActions extends Node

signal state_changed
signal triggered(id: StringName)

class Action extends RefCounted:
	var title: String
	var execute: Callable
	var shortcut: Shortcut
	var scope: StringName
	var enabled: Callable
	var checked: Callable
	var text_safe: bool
	var edits_scene: bool

var scene_read_only: Callable = func() -> bool: return false
var scope_active: Callable = func(scope: StringName) -> bool: return scope == &"global"
var blocked: Callable = func() -> bool: return false
var _actions: Dictionary = {}

func add(id: StringName, callable: Callable, shortcut: Shortcut = null, scope := &"global",
		enabled := Callable(), checked := Callable(), text_safe := false, title := "", edits_scene := false) -> void:
	var action := Action.new()
	action.title = title
	action.execute = callable
	action.shortcut = shortcut
	action.scope = scope
	action.enabled = enabled
	action.checked = checked
	action.text_safe = text_safe
	action.edits_scene = edits_scene
	_actions[id] = action

func has(id: StringName) -> bool:
	return _actions.has(id)

func title(id: StringName) -> String:
	return UiText.t(_actions[id].title)

func shortcut_for(id: StringName) -> Shortcut:
	return _actions[id].shortcut

static func key_shortcut(key: Key, primary := false, shift := false, alternates: Array[Key] = []) -> Shortcut:
	var shortcut := Shortcut.new()
	for candidate in [key] + alternates:
		var event := InputEventKey.new()
		event.keycode = candidate
		event.meta_pressed = primary and OS.get_name() == "macOS"
		event.ctrl_pressed = primary and OS.get_name() != "macOS"
		event.shift_pressed = shift
		shortcut.events.append(event)
	return shortcut

func trigger(id: StringName) -> bool:
	if blocked.call() or not is_enabled(id): return false
	_execute(id)
	return true

func is_enabled(id: StringName) -> bool:
	var action: Action = _actions[id]
	return not (action.edits_scene and scene_read_only.call()) and (action.enabled.is_null() or action.enabled.call())

func is_checked(id: StringName) -> bool:
	var action: Action = _actions[id]
	return not action.checked.is_null() and action.checked.call()

func shortcut_text(id: StringName) -> String:
	var shortcut: Shortcut = _actions[id].shortcut
	if shortcut == null: return ""
	var labels := PackedStringArray()
	for event in shortcut.events: labels.append(event.as_text())
	return " / ".join(labels)

func refresh() -> void:
	state_changed.emit()

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or blocked.call(): return
	for id in _actions:
		var action: Action = _actions[id]
		if action.shortcut == null or not action.shortcut.matches_event(event): continue
		var focus := get_viewport().gui_get_focus_owner()
		if (focus is LineEdit or focus is TextEdit) and not action.text_safe: continue
		if not scope_active.call(action.scope) or not is_enabled(id): continue
		get_viewport().set_input_as_handled()
		_execute(id)
		return

func _execute(id: StringName) -> void:
	triggered.emit(id)
	_actions[id].execute.call()
	refresh()
