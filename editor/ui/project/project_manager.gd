## Create/open folder dialogs and validation; the application owns workspace navigation.
class_name ProjectManager
extends Control

signal project_opened(project: Dictionary)
signal quit_requested
signal settings_requested

@onready var create_dialog: ConfirmationDialog = %CreateDialog
@onready var name_edit: LineEdit = %ProjectName
@onready var parent_edit: LineEdit = %ParentPath
@onready var target_label: Label = %TargetPath
@onready var create_error_label: Label = %CreateError
@onready var parent_dialog: FileDialog = %ParentFolderDialog
@onready var open_dialog: FileDialog = %OpenFolderDialog
@onready var error_dialog: AcceptDialog = %ErrorDialog
var _parent_path := ""

func _ready() -> void:
	%CreateButton.pressed.connect(show_create_dialog)
	%OpenButton.pressed.connect(show_open_dialog)
	%QuitButton.pressed.connect(func() -> void: quit_requested.emit())
	%SettingsButton.pressed.connect(func() -> void: settings_requested.emit())
	%BrowseButton.pressed.connect(func() -> void:
		parent_dialog.current_dir = _parent_path if not _parent_path.is_empty() else _default_directory()
		parent_dialog.popup_centered_ratio(0.72))
	parent_dialog.dir_selected.connect(set_parent_folder)
	open_dialog.dir_selected.connect(open_project)
	name_edit.text_changed.connect(func(_text: String) -> void: _update_create_form())
	name_edit.text_submitted.connect(func(_text: String) -> void:
		if not create_dialog.get_ok_button().disabled:
			_create_project())
	create_dialog.confirmed.connect(_create_project)
	create_dialog.get_ok_button().text = UiText.t("Create & open")
	create_dialog.get_cancel_button().text = UiText.t("Cancel")
	open_dialog.get_ok_button().text = UiText.t("Open project")
	parent_dialog.get_ok_button().text = UiText.t("Choose folder")
	_update_create_form()

func show_create_dialog() -> void:
	_parent_path = ""
	parent_edit.text = ""
	name_edit.text = ""
	_update_create_form()
	create_dialog.popup_centered(Vector2i(580, 360))
	name_edit.grab_focus()

func show_open_dialog() -> void:
	open_dialog.current_dir = _default_directory()
	open_dialog.popup_centered_ratio(0.72)

func set_parent_folder(path: String) -> void:
	_parent_path = path
	parent_edit.text = path
	parent_edit.tooltip_text = path
	_update_create_form()

func _update_create_form() -> void:
	var error := ProjectFolders.create_error(_parent_path, name_edit.text)
	create_error_label.text = UiText.core(error)
	create_dialog.get_ok_button().disabled = not error.is_empty()
	var name := name_edit.text.strip_edges()
	target_label.text = _parent_path.path_join(name) if not _parent_path.is_empty() and ProjectFolders.name_error(name).is_empty() else UiText.t("Choose a parent folder and enter a project name.")
	target_label.tooltip_text = target_label.text

func _create_project() -> void:
	var project := ProjectFolders.create(_parent_path, name_edit.text)
	if not project.ok:
		create_error_label.text = UiText.core(project.error)
		return
	create_dialog.hide()
	project_opened.emit(project)

func open_project(path: String) -> bool:
	var project := ProjectFolders.open(path)
	if not project.ok:
		error_dialog.dialog_text = UiText.core(project.error)
		error_dialog.popup_centered()
		return false
	var version_error := ProjectStorage.version_diagnostic(project.path)
	if version_error != null:
		error_dialog.dialog_text = UiText.render(version_error.text)
		error_dialog.popup_centered()
		return false
	project_opened.emit(project)
	return true

func dismiss_dialogs() -> void:
	parent_dialog.hide()
	open_dialog.hide()
	create_dialog.hide()
	error_dialog.hide()

func _default_directory() -> String:
	var documents := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	return documents if DirAccess.dir_exists_absolute(documents) else OS.get_environment("HOME")
