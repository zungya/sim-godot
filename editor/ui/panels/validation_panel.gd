## The grouped, navigable diagnostics view is added in phase 5.
class_name ValidationPanel extends VBoxContainer

var _context: EditorContext

func bind(context: EditorContext) -> void:
	_context = context
	context.active_document_changed.connect(_refresh)
	context.diagnostics.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	$Summary.text = "Map validation"
	$Details.text = "No map open." if _context.active == null else "诊断请查看 Output。"
