## Read-only summary of the active map.
class_name MapOverviewPanel
extends VBoxContainer

func refresh(m: Dictionary) -> void:
	$EmptyState.visible = m.is_empty()
	$Body.visible = not m.is_empty()
	if m.is_empty():
		return
	$Body/Summary.text = "%d × %d 个单元格 · 每格 %s m" % [m.w, m.h, str(m.cell_m)]
	$Body/Image.text = "底图：" + str(m.image_path).get_file()
