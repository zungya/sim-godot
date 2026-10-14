extends SceneTree

func _init() -> void:
	print(NodeCodec.write(SceneExport.schema()).trim_suffix("\n"))
	quit()
