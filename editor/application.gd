## Application navigation and unsaved-change decisions; document controller owns saving.
class_name EditorApplication
extends Control

@onready var project_manager: ProjectManager = %ProjectManager
@onready var project_area: VBoxContainer = %ProjectArea
@onready var workspace: EditorWorkspace = %EditorWorkspace
@onready var window_controller: EditorWindowController = %WindowController
@onready var unsaved_dialog: ConfirmationDialog = $UnsavedDialog
@onready var revert_dialog: ConfirmationDialog = $RevertDialog
@onready var settings_window: SettingsWindow = $SettingsWindow
var current_project := {}
var _pending_action := ""
var settings_path := LocalSettings.PATH
var restart_application: Callable = func() -> void:
	OS.set_restart_on_exit(true)
	get_tree().quit()

func _enter_tree() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var settings := LocalSettings.new()
	settings.path = settings_path
	settings.load_file()
	EditorLocale.initialize(settings)
	get_node("%EditorWorkspace/EditorContext").settings.path = settings_path

func _ready() -> void:
	var actions := workspace.actions
	actions.add(&"project.close", request_project_manager, null, &"global",
		func() -> bool: return not workspace.context.project_root.is_empty(), Callable(), false, UiText.t("Close Project"))
	actions.add(&"app.quit", request_quit, EditorActions.key_shortcut(KEY_Q, true), &"global", Callable(), Callable(), true, UiText.t("Quit"))
	actions.add(&"app.settings", func() -> void: settings_window.open(), EditorActions.key_shortcut(KEY_COMMA, true), &"global", Callable(), Callable(), true, UiText.t("Settings..."))
	actions.refresh()
	settings_window.bind(workspace.context)
	settings_window.restart_requested.connect(func() -> void: _request_transition("restart"))
	workspace.settings_requested.connect(settings_window.open)
	project_manager.quit_requested.connect(func() -> void: actions.trigger(&"app.quit"))
	project_manager.settings_requested.connect(func() -> void: actions.trigger(&"app.settings"))
	project_manager.project_opened.connect(_enter_project)
	%BackButton.pressed.connect(func() -> void: actions.trigger(&"project.close"))
	%SaveButton.pressed.connect(func() -> void: actions.trigger(&"project.save"))
	workspace.discard_project_requested.connect(request_revert)
	workspace.context.documents_changed.connect(func() -> void:
		var dirty := workspace.context.is_project_dirty()
		%SaveButton.text = UiText.t("Save project *") if dirty else UiText.t("Save project")
		%SaveButton.tooltip_text = UiText.t("Save all scenes and node files - Command/Ctrl+S"))
	unsaved_dialog.add_button(UiText.t("Discard changes and continue"), false, "discard")
	unsaved_dialog.confirmed.connect(func() -> void:
		if workspace.project_controller.save(): _continue_pending())
	unsaved_dialog.custom_action.connect(func(action: StringName) -> void:
		if action == &"discard":
			unsaved_dialog.hide()
			_continue_pending())
	unsaved_dialog.canceled.connect(func() -> void: _pending_action = "")
	revert_dialog.confirmed.connect(workspace.project_controller.revert)
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(request_quit)
	show_project_manager()

func _enter_project(project: Dictionary) -> void:
	current_project = project.duplicate()
	project_manager.dismiss_dialogs()
	project_manager.hide()
	project_manager.process_mode = Node.PROCESS_MODE_DISABLED
	project_area.process_mode = Node.PROCESS_MODE_INHERIT
	project_area.show()
	workspace.open_project(project.path)
	%ProjectTitle.text = project.name
	%ProjectPath.text = project.path
	%ProjectPath.tooltip_text = project.path
	get_window().title = "%s — sim-front" % project.name
	get_viewport().gui_release_focus()

func request_project_manager() -> void:
	_request_transition("close")

func request_quit() -> void:
	_request_transition("quit")

func _request_transition(action: String) -> void:
	workspace.context.commit_pending_requested.emit()
	if not current_project.is_empty() and workspace.context.is_project_dirty():
		_pending_action = action
		unsaved_dialog.dialog_text = UiText.t("This project has unsaved scene, text or analysis settings changes.\nSave and continue, discard changes, or cancel.")
		unsaved_dialog.popup_centered()
	else:
		_pending_action = action
		_continue_pending()

func _continue_pending() -> void:
	var action := _pending_action
	_pending_action = ""
	if action == "quit":
		get_tree().quit()
	elif action == "restart":
		restart_application.call()
	elif action == "close":
		show_project_manager()

func request_revert() -> void:
	if current_project.is_empty(): return
	workspace.context.commit_pending_requested.emit()
	if workspace.context.is_project_dirty():
		revert_dialog.dialog_text = UiText.t("Discard all unsaved changes and reload this project from disk?\nNew unsaved scenes will also be removed.")
		revert_dialog.popup_centered()
	else:
		workspace.project_controller.revert()

func show_project_manager() -> void:
	unsaved_dialog.hide()
	revert_dialog.hide()
	workspace.clear_workspace()
	current_project.clear()
	project_area.hide()
	project_area.process_mode = Node.PROCESS_MODE_DISABLED
	project_manager.process_mode = Node.PROCESS_MODE_INHERIT
	project_manager.show()
	get_window().title = UiText.t("sim-front — Project Manager")
	project_manager.get_node("%CreateButton").grab_focus()
