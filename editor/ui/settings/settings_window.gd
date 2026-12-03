## The single application settings window: categories and rows come from the LocalSettings registry,
## and every change is saved at once through EditorContext, so there is no confirm button.
class_name SettingsWindow extends Window
signal restart_requested

const ROW := preload("res://editor/ui/settings/settings_row.tscn")
@onready var category_list: ItemList = %Categories
@onready var page_title: Label = %PageTitle
@onready var program_dialog: FileDialog = %ProgramDialog
var _rows: Array[SettingsRow] = []
var _category: StringName
var _browsing: SettingsRow
var _context: EditorContext

func _ready() -> void:
	%Restart/Now.pressed.connect(restart_requested.emit)
	close_requested.connect(hide)
	# Closing the window is a focus loss, so text still being typed is committed like any other field.
	visibility_changed.connect(func() -> void: if not visible: gui_release_focus())
	category_list.item_selected.connect(func(index: int) -> void: show_category(LocalSettings.categories()[index]))
	program_dialog.file_selected.connect(func(path: String) -> void: _browsing.submit(path))

func bind(context: EditorContext) -> void:
	_context = context
	for category in LocalSettings.categories():
		category_list.add_item(LocalSettings.category_label(category))
		for setting in LocalSettings.specs(category):
			var row: SettingsRow = ROW.instantiate()
			%Rows.add_child(row)
			row.configure(context, category, setting)
			row.browse_requested.connect(_browse)
			_rows.append(row)
	context.settings_changed.connect(func(_category: StringName, _key: StringName) -> void: _refresh())
	context.simulation_changed.connect(_refresh)
	show_category(LocalSettings.categories()[0])

## Opens the window or raises it when already open; a fresh open starts without earlier results.
func open(category: StringName = &"") -> void:
	if not category.is_empty(): show_category(category)
	if visible:
		grab_focus()
		return
	for row in _rows: row.clear_result()
	popup_centered(size)

func show_category(category: StringName) -> void:
	_category = category
	category_list.select(LocalSettings.categories().find(category))
	page_title.text = LocalSettings.category_label(category)
	for row in _rows: row.visible = row.category == category
	%Restart.visible = category == &"interface" and _context.settings.value(&"interface", &"language") != EditorLocale.current

func current_category() -> StringName:
	return _category

func row(category: StringName, key: StringName) -> SettingsRow:
	for candidate in _rows:
		if candidate.category == category and candidate.spec.key == key: return candidate
	return null

func _refresh() -> void:
	for candidate in _rows: candidate.refresh()
	%Restart.visible = _category == &"interface" and _context.settings.value(&"interface", &"language") != EditorLocale.current

func _browse(source: SettingsRow) -> void:
	_browsing = source
	var current := source.stored_text()
	program_dialog.current_dir = current.get_base_dir() if not current.is_empty() else RuntimePaths.user_directory()
	program_dialog.current_file = current.get_file()
	program_dialog.popup_centered(program_dialog.size)
