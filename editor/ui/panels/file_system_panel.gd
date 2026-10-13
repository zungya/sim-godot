## Browse only an explicitly supplied project root, excluding generated files.
class_name FileSystemPanel
extends VBoxContainer
signal resource_selected(path: String)
@onready var tree: Tree = $Tree
@onready var path_edit: LineEdit = $PathEdit
@onready var filter_edit: LineEdit = $FilterEdit
var _collapsed := {}
var _filter_active := false
var _context: EditorContext

func _ready() -> void:
	path_edit.editable = false
	set_project_root("")
	filter_edit.text_changed.connect(_on_filter_changed)
	tree.item_selected.connect(func() -> void:
		var it := tree.get_selected()
		if it != null:
			var path: String = it.get_metadata(0)
			path_edit.text = path
			path_edit.tooltip_text = path
			resource_selected.emit(path)
			_context.notice.emit(path)
			for session in _context.documents:
				for id in session.files:
					if _context.project_root.path_join(session.files[id]) == path:
						_context.reveal(session.uid, id)
						return)

func set_project_root(path: String) -> void:
	tree.clear()
	_collapsed.clear()
	_filter_active = false
	filter_edit.text = ""
	filter_edit.editable = not path.is_empty()
	path_edit.text = path
	path_edit.tooltip_text = path
	tree.visible = not path.is_empty()
	$EmptyState.visible = path.is_empty()
	if not path.is_empty():
		var title := path.get_file() if not path.get_file().is_empty() else path
		var root := _item(null, title, path, true)
		_scan(root, path, 0)

func _scan(parent: TreeItem, path: String, depth: int) -> void:
	if depth > 5:
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for dir in DirAccess.get_directories_at(path):
		if dir.begins_with("."):
			continue
		var child_path := path.path_join(dir)
		var child := _item(parent, dir, child_path, true)
		child.collapsed = dir != "editor"
		if not directory.is_link(dir):
			_scan(child, child_path, depth + 1)
	for file in DirAccess.get_files_at(path):
		if file.begins_with(".") or file.get_extension() in ["uid", "import"]:
			continue
		_item(parent, file, path.path_join(file), false)

func _item(parent: TreeItem, title: String, path: String, folder: bool) -> TreeItem:
	var it := tree.create_item(parent)
	it.set_text(0, title)
	var icon_id := "folder" if folder else "file_cfg"
	if not folder:
		if path.get_extension() == "gd" or path.ends_with(".simnode.json"):
			icon_id = "file_script"
		elif path.get_extension() == "tscn":
			icon_id = "file_scene"
	it.set_icon(0, EIcons.tex(icon_id, 16))
	it.set_icon_modulate(0, Color("dcc28e") if folder else EditorStyle.GREEN)
	it.set_metadata(0, path)
	it.set_tooltip_text(0, path)
	it.set_custom_minimum_height(25)
	return it

func _on_filter_changed(query: String) -> void:
	var active := not query.strip_edges().is_empty()
	if active and not _filter_active:
		_remember(tree.get_root())
	_filter_active = active
	_filter(tree.get_root(), false)
	if not active:
		_restore(tree.get_root())

func _remember(it: TreeItem) -> void:
	if it == null:
		return
	_collapsed[it.get_metadata(0)] = it.collapsed
	for child in it.get_children():
		_remember(child)

func _restore(it: TreeItem) -> void:
	if it == null:
		return
	it.collapsed = _collapsed.get(it.get_metadata(0), it.collapsed)
	for child in it.get_children():
		_restore(child)

func _filter(it: TreeItem, parent_matches: bool) -> bool:
	if it == null:
		return false
	var query := filter_edit.text.strip_edges().to_lower()
	var matched := parent_matches or query.is_empty() or query in it.get_text(0).to_lower()
	var match_found := matched
	for child in it.get_children():
		match_found = _filter(child, matched) or match_found
	it.visible = match_found
	if not query.is_empty() and match_found:
		it.collapsed = false
	return match_found

func bind(context: EditorContext) -> void:
	_context = context
	context.project_changed.connect(func() -> void: set_project_root(context.project_root))
	context.project_saved.connect(func() -> void: set_project_root(context.project_root))
	set_project_root(context.project_root)
