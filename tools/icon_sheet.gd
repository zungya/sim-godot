## headless 生成图标总览图：godot --headless --path . -s res://tools/icon_sheet.gd
extends SceneTree


func _init() -> void:
	var keys: PackedStringArray = PackedStringArray(EIcons.IDS)
	var cols := 7
	var cell := 40
	var pad := 8
	var rows := int(ceil(float(keys.size()) / cols))
	var img := Image.create(cols * (cell + pad) + pad, rows * (cell + pad) + pad, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.12, 0.12, 0.14))
	for i in keys.size():
		var tex := EIcons.tex(keys[i], 32)
		if tex == null:
			continue
		var ic: Image = tex.get_image()
		var x := pad + (i % cols) * (cell + pad)
		var y := pad + int(i / float(cols)) * (cell + pad)
		img.blend_rect(ic, Rect2i(Vector2i.ZERO, ic.get_size()), Vector2i(x + (cell - ic.get_width()) / 2, y + (cell - ic.get_height()) / 2))
	DirAccess.make_dir_recursive_absolute("user://previews")
	var result := img.save_png("user://previews/icons.png")
	print("Icon sheet: user://previews/icons.png · ", error_string(result))
	quit(0 if result == OK else 1)
