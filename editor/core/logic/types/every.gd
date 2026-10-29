extends LogicType

func _init() -> void:
	id = "every"
	category = "when"
	label = "每隔 N tick"

func parameters() -> Array[PropertySpec]:
	var ticks := PropertySpec.new("ticks", &"int", 1)
	ticks.label = "间隔 tick"
	ticks.min_value = 1
	ticks.max_value = 2147483647
	return [ticks]

func matches(row: Dictionary, occurrence: Dictionary) -> bool:
	return occurrence.type == id and (occurrence.time / 60) % row.ticks == 0
