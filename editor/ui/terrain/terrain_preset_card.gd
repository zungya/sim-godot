## A selectable terrain-kind swatch, with no canvas placement behavior.
@tool
class_name TerrainPresetCard
extends Button

@export var preset_id := "ground_preset":
	set(value):
		preset_id = value
		if is_node_ready():
			$Margin/Content/Name.text = value
@export var preset_color := Color("c7cbd2"):
	set(value):
		preset_color = value
		if is_node_ready():
			$Margin/Content/SwatchCenter/Swatch.color = value

func _ready() -> void:
	$Margin/Content/Name.text = preset_id
	$Margin/Content/SwatchCenter/Swatch.color = preset_color
