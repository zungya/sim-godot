## Shows actual validation results instead of a fixed success placeholder.
class_name ValidationPanel
extends VBoxContainer

var issues := PackedStringArray()
@onready var _summary: Label = $Summary
@onready var _details: RichTextLabel = $Details

func validate(m: Dictionary) -> void:
	if m.is_empty():
		issues.clear()
		_summary.text = "Map validation"
		_summary.add_theme_color_override("font_color", EditorStyle.TEXT_DIM)
		_details.text = "No map open."
		return
	issues = MapValidation.check(m)
	_summary.text = "Map validation · %d issue%s" % [issues.size(), "" if issues.size() == 1 else "s"]
	_summary.add_theme_color_override("font_color", EditorStyle.GREEN if issues.is_empty() else Color("e6b47c"))
	_details.text = "底图比例与网格尺寸有效。" if issues.is_empty() else "\n".join(issues)
