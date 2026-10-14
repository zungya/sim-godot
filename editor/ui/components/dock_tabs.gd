## Native TabBar and authored Body pages; script only switches and collapses pages.
@tool
class_name DockTabs
extends VBoxContainer
signal tab_changed(index: int)
signal collapsed_changed(collapsed: bool)
@export var collapsible := false
@export var current_index := 0:
	set(i):
		current_index = maxi(i, 0) if _pages.is_empty() else clampi(i, 0, _pages.size() - 1)
		_apply_visibility.call_deferred()
var collapsed := false
var _pages: Array[Control] = []
var _refresh_pending := false
@onready var _body: PanelContainer = $Body
@onready var _tabs: TabBar = $Strip/HBox/Tabs
@onready var _menu_btn: MenuButton = $Strip/HBox/MenuBtn

func _ready() -> void:
	_menu_btn.about_to_popup.connect(_build_menu)
	_menu_btn.get_popup().id_pressed.connect(set_current_index)
	_tabs.tab_clicked.connect(_on_tab_clicked)
	_body.child_entered_tree.connect(_queue_refresh)
	_body.child_exiting_tree.connect(_page_exiting)
	_refresh_pages()

func _queue_refresh(_child: Node) -> void:
	if not _refresh_pending:
		_refresh_pending = true
		_refresh_pages.call_deferred()

func _page_exiting(child: Node) -> void:
	var index := _pages.find(child)
	if index >= 0:
		# Remove cached references before the child can be freed; deferred refresh sees live pages only.
		_pages.remove_at(index)
		_tabs.remove_tab(index)
		if index < current_index: current_index -= 1
		current_index = clampi(current_index, 0, maxi(_pages.size() - 1, 0))
	_queue_refresh(child)

func _refresh_pages() -> void:
	_refresh_pending = false
	var previous := _pages.duplicate()
	var selected_page: Control = null
	if current_index < previous.size():
		selected_page = previous[current_index]
	var titles := {}
	for i in mini(previous.size(), _tabs.tab_count):
		titles[previous[i]] = _tabs.get_tab_title(i)
	_pages.clear()
	for child in _body.get_children():
		if child is Control:
			if child.get_meta("dock_enabled", true):
				_pages.append(child)
			else:
				child.visible = false
	# Initial titles are serialized in each dock scene. Preserve them on live page changes.
	if not previous.is_empty():
		_tabs.set_block_signals(true)
		_tabs.clear_tabs()
		for page in _pages:
			_tabs.add_tab(str(page.get_meta("dock_title", titles.get(page, str(page.name)))))
		_tabs.set_block_signals(false)
	else:
		while _tabs.tab_count < _pages.size():
			_tabs.add_tab(str(_pages[_tabs.tab_count].name))
		while _tabs.tab_count > _pages.size():
			_tabs.remove_tab(_tabs.tab_count - 1)
	current_index = _pages.find(selected_page) if selected_page != null and selected_page in _pages else clampi(current_index, 0, maxi(_pages.size() - 1, 0))
	_apply_visibility()

func set_page_enabled(page: Control, enabled: bool) -> void:
	if page.get_parent() != _body or bool(page.get_meta("dock_enabled", true)) == enabled:
		return
	page.set_meta("dock_enabled", enabled)
	_refresh_pages()

func _on_tab_clicked(i: int) -> void:
	if collapsible and i == current_index and not collapsed:
		set_collapsed(true)
	else:
		set_current_index(i)

func set_current_index(i: int) -> void:
	current_index = i
	set_collapsed(false)
	_apply_visibility()
	tab_changed.emit(current_index)

func set_collapsed(value: bool) -> void:
	var next := value and collapsible
	if next == collapsed:
		return
	collapsed = next
	_apply_visibility()
	collapsed_changed.emit(collapsed)

func get_page(i: int) -> Control:
	return _pages[i]

func get_page_count() -> int:
	return _pages.size()

func get_page_index(page: Control) -> int:
	return _pages.find(page)

func _apply_visibility() -> void:
	for i in _pages.size():
		_pages[i].visible = i == current_index and not collapsed
	# Export setters run while PackedScene is being assembled; defer and resolve authored children then.
	$Body.visible = not collapsed
	var tabs: TabBar = $Strip/HBox/Tabs
	if tabs.tab_count > 0:
		tabs.set_block_signals(true)
		tabs.current_tab = -1 if collapsed else current_index
		tabs.set_block_signals(false)

func _build_menu() -> void:
	var popup := _menu_btn.get_popup()
	popup.clear()
	for i in _pages.size():
		popup.add_check_item(_tabs.get_tab_title(i), i)
		popup.set_item_checked(i, i == current_index and not collapsed)
