## A selectable terrain-kind swatch, with no canvas placement behavior.
@tool
class_name TerrainPresetCard
extends Button

@export var preset_id := "ground_preset":
	set(value):
		preset_id = value
		_sync.call_deferred()
@export var preset_color := Color("c7cbd2"):
	set(value):
		preset_color = value
		_sync.call_deferred()

func _ready() -> void:
	_sync()

func _sync() -> void:
	$Margin/Content/Name.text = preset_id
	$Margin/Content/SwatchCenter/Swatch.color = preset_color
