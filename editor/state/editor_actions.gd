class_name EditorActions extends Node

signal state_changed

class Action extends RefCounted:
	var execute: Callable
	var shortcut: Shortcut
	var scope: StringName
	var enabled: Callable
	var checked: Callable
	var text_safe: bool

var scope_active: Callable = func(scope: StringName) -> bool: return scope == &"global"
var blocked: Callable = func() -> bool: return false
var _actions: Dictionary = {}

func add(id: StringName, callable: Callable, shortcut: Shortcut = null, scope := &"global",
		enabled := Callable(), checked := Callable(), text_safe := false) -> void:
	var action := Action.new()
	action.execute = callable
	action.shortcut = shortcut
	action.scope = scope
	action.enabled = enabled
	action.checked = checked
	action.text_safe = text_safe
	_actions[id] = action

func trigger(id: StringName) -> bool:
	if blocked.call() or not is_enabled(id): return false
	_execute(id)
	return true

func is_enabled(id: StringName) -> bool:
	var action: Action = _actions[id]
	return action.enabled.is_null() or action.enabled.call()

func is_checked(id: StringName) -> bool:
	var action: Action = _actions[id]
	return not action.checked.is_null() and action.checked.call()

func shortcut_text(id: StringName) -> String:
	var shortcut: Shortcut = _actions[id].shortcut
	return "" if shortcut == null else shortcut.get_as_text()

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
	_actions[id].execute.call()
	refresh()
