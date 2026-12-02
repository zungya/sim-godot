## Black basemaps use the normal asset, storage, calibration and grid editing paths.
extends VerifySuite
func _init() -> void: call_deferred("_run")

func _temporary_sources() -> PackedStringArray:
	var result := PackedStringArray()
	for file in DirAccess.get_files_at("user://"):
		if file.begins_with("black_basemap_"): result.append(file)
	return result

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var w := f.workspace
	var dialog := w.new_map_dialog
	var before := _temporary_sources()
	await f.click(w.viewport_workspace.map_tabs.add_button)
	# Keep the chooser inside Godot so the real Import button can be exercised without an OS dialog.
	dialog.image_dialog.use_native_dialog = false
	await f.dialog_click(dialog, dialog.import_button)
	check(dialog.image_dialog.visible, "R7 the styled Import action still opens the image chooser")
	await f.dialog_click(dialog.image_dialog, dialog.image_dialog.get_cancel_button())
	check(dialog.visible and f.context.documents.is_empty(), "Cancelling image selection returns to the two map choices without creating a map")
	for pair in [["0", "2", "1"], ["2.5", "2", "1"], ["2", "false", "1"], ["101", "100", "1"], ["2", "2", "0"], ["2", "2", "NaN"], ["2", "2", "1e300"]]:
		await f.type_text(dialog.columns, pair[0])
		await f.type_text(dialog.rows, pair[1])
		await f.type_text(dialog.cell_m, pair[2])
		await f.dialog_click(dialog, dialog.create_button)
		check(f.context.documents.is_empty() and dialog.visible and not dialog.error_label.text.is_empty() and not DirAccess.dir_exists_absolute(f.folder.path_join("assets")), "Illegal black-map form is rejected inline without an asset: " + str(pair))
	await f.type_text(dialog.columns, "8")
	await f.type_text(dialog.rows, "6")
	await f.type_text(dialog.cell_m, "2.5")
	await f.dialog_click(dialog, dialog.create_button)
	await frames()
	var doc := f.context.active.document
	var image_node := doc.node("image")
	var image := Image.load_from_file(f.folder.path_join(image_node.props.path))
	check(not dialog.visible and not w.grid_init_window.visible and doc.grid_size() == Vector2i(8, 6) and doc.node("grid").props.cell_m == 2.5, "Black map creation directly establishes the grid without calibration")
	check(image.get_size() == Vector2i(256, 192) and image.get_pixel(0, 0) == Color.BLACK and image.get_pixel(255, 191) == Color.BLACK, "PNG is black with 32 pixels per cell")
	check(image_node.props.measure_start == Vector2.ZERO and image_node.props.measure_end == Vector2(256, 0) and image_node.props.real_length_m == 20 and image_node.props.offset == Vector2.ZERO, "Calibration is the whole upper edge, correct real length and zero offset")
	check(image_node.props.path == "assets/" + FileAccess.get_sha256(f.folder.path_join(image_node.props.path)) + ".png" and _temporary_sources() == before, "Imported asset is content-addressed and the owned temporary PNG is deleted")
	check(w.map_view.texture != null and w.map_view.show_grid, "Retained canvas receives the black texture and visible grid")
	if f.native:
		await RenderingServer.frame_post_draw
		var view := w.map_view
		var point := view.global_position + MapView.ORIGIN + view.cam + Vector2(16, 16) * view.zoom
		var pixels := root.get_texture().get_image()
		check(pixels.get_pixelv(Vector2i(root.get_final_transform() * point)).is_equal_approx(Color.BLACK), "Native canvas visibly renders black inside a grid cell")
	var exported := SceneExport.text(doc)
	f.context.edit("Resize black grid", SceneOps.resize_grid.bind(10, 7))
	check(w.project_controller.save(), "Black map saves through ProjectStorage")
	var saved := ProjectStorage.fingerprint(f.folder)
	check(w.project_controller.save() and ProjectStorage.fingerprint(f.folder) == saved, "Second save is byte-stable")
	w.project_controller.revert()
	check(f.context.active.document.grid_size() == Vector2i(10, 7) and f.context.active.document.node("image").props == image_node.props and w.map_view.texture != null, "Saved black map reopens with resized grid and identical calibration")
	check(not exported.contains("basemap") and not exported.contains(image_node.props.path), "Basemap creation does not enter simulation exports")
	check(w.project_controller.create_black_map(8, 6, 2.5).is_empty() and f.context.active.document.node("image").props.path == image_node.props.path and DirAccess.get_files_at(f.folder.path_join("assets")).size() == 1, "Identical black images reuse the content-addressed asset")
	check(w.project_controller.create_black_map(10000, 1, 1.0).is_empty(), "Longest-edge pixel scaling accepts 10000 columns")
	check(f.context.active.document.node("image").props.size == Vector2i(10000, 1) and _temporary_sources() == before, "Longest edge stays below 16384 with at least one pixel per cell")
	check(w.project_controller.create_black_map(1, 1, INF).contains("finite") and w.project_controller.create_black_map(10001, 1, 1).contains("10000"), "Direct form boundary rejects non-finite and out-of-range values")
	await f.finish("New map")
