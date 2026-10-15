## Registry creation menus, row/column boundaries and deletion lifecycles.
extends VerifySuite

func _init() -> void: call_deferred("_run")

func _actions(menu: PopupMenu) -> PackedStringArray:
	var values := PackedStringArray()
	for index in menu.item_count: values.append(menu.get_item_metadata(index))
	return values

func _run() -> void:
	var f := UIFixture.new(self)
	await f.start()
	var menu := f.workspace.tree_panel.context_menu
	var valid := true
	for parent in ["staticEntity", "dynamicEntity", "semantic", "trigger", "event", "signal"]:
		await f.tree_click(parent, MOUSE_BUTTON_RIGHT)
		var types := NodeTypes.item_types_for(parent)
		valid = valid and menu.visible and _actions(menu) == types
		for type in types:
			await f.tree_click(parent, MOUSE_BUTTON_RIGHT)
			await f.menu_pick(menu, Array(types).find(type))
			if f.context.placement != null:
				await f.pointer(f.cell_point(f.workspace.map_view, Vector2i.ONE))
				if f.context.placement != null: await f.pointer(f.cell_point(f.workspace.map_view, Vector2i(2, 2)))
			var id := f.context.selected_id()
			valid = valid and f.context.selected_node().type == StringName(type) and f.row(id).get_parent().get_metadata(0) == parent
			valid = valid and ((f.row(id).get_button_by_id(0, 0) >= 0) == f.context.active.document.supports_visibility(id))
	check(valid, "Real context menus create every registered type in its parent, with correct selection and eye policy")
	await f.tree_click("image", MOUSE_BUTTON_RIGHT)
	check(not menu.visible, "Unsupported nodes have no context menu")
	await f.tree_click("staticEntity", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(menu, 0)
	check(f.context.selected_id() == "terrain_2" and f.context.selected_node().props.name == "terrain (2)", "Repeated types receive stable unique IDs and names")
	await f.type_text(f.workspace.tree_panel.filter_edit, "terrain")
	f.add_node(&"object")
	check(f.workspace.tree_panel.filter_edit.text.is_empty() and f.row(f.context.selected_id()).visible, "Selecting a filtered creation reveals its row")
	f.context.edit("Hide parent", SceneOps.set_visible.bind("staticEntity", false))
	var child := f.add_node(&"object")
	check(not f.context.active.document.is_visible(child) and f.context.selected_node().props.visible, "Creation preserves inherited hiding and the local flag")
	var first := f.context.active
	f.context.edit("Border cells", func(tx: SceneTransaction) -> void: tx.set_value("terrain", "cells", {Vector2i(2, 2): true, Vector2i(30, 20): true}))
	await f.tree_click("grid", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(menu, 0)
	var dialog := f.workspace.grid_size_dialog
	check(dialog.visible and dialog.columns_edit.text == "32" and dialog.rows_edit.text == "24", "Grid actions open the current document dimensions")
	var rejected := true
	for value in ["", "0", "-1", "2.5", "abc", "10001"]:
		await f.type_text(dialog.columns_edit, value)
		rejected = rejected and dialog.get_ok_button().disabled
	check(rejected, "Invalid row/column text cannot confirm")
	await f.type_text(dialog.columns_edit, "100")
	await f.type_text(dialog.rows_edit, "100")
	check(not dialog.get_ok_button().disabled, "Exactly 10,000 cells is accepted")
	await f.type_text(dialog.rows_edit, "101")
	check(dialog.get_ok_button().disabled, "One cell-dimension beyond the total limit is rejected")
	await f.dialog_click(dialog, dialog.get_cancel_button())
	check(first.document.grid_size() == Vector2i(32, 24), "Cancel preserves the dimensions")
	dialog.begin(first.document)
	await f.type_text(dialog.columns_edit, "8")
	await f.type_text(dialog.rows_edit, "6")
	var before_image := first.document.node("image")
	await f.dialog_click(dialog, dialog.get_ok_button())
	check(first.document.grid_size() == Vector2i(8, 6) and first.document.node("terrain").props.cells.size() == 1 and first.document.node("image") == before_image, "Resize clips border cells in one edit and preserves calibration")
	check(f.row("grid").get_text(0) == "Grid (8 × 6)" and f.workspace.toolbar.map_size_lbl.text == "8 × 6" and f.workspace.status_bar.map_lbl.text == "8 × 6", "Tree, Toolbar and status dimensions follow the edit")
	f.context.undo()
	check(first.document.grid_size() == Vector2i(32, 24) and first.document.node("terrain").props.cells.size() == 2, "One undo restores dimensions and all cropped cells")
	dialog.begin(first.document)
	var second := f.add_map("Second")
	check(not dialog.visible and not menu.visible, "Switching documents dismisses pending dialogs and context menus")
	f.context.activate(first)
	await f.tree_click("map", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(menu, 0)
	check(f.workspace.delete_map_dialog.visible and f.context.documents.size() == 2, "Delete opens a decision before changing membership")
	await f.dialog_click(f.workspace.delete_map_dialog, f.workspace.delete_map_dialog.get_cancel_button())
	check(f.context.documents.size() == 2, "Cancel retains the map")
	await f.tree_click("map", MOUSE_BUTTON_RIGHT)
	await f.menu_pick(menu, 0)
	await f.dialog_click(f.workspace.delete_map_dialog, f.workspace.delete_map_dialog.get_ok_button())
	check(f.context.active == second and f.context.documents.size() == 1, "Confirmed deletion activates the neighboring document")
	f.workspace.project_controller.delete_map(second)
	check(f.context.active == null and f.workspace.map_view.document == null and f.workspace.tree_panel.tree.get_root() == null and not f.workspace.map_view.create_map_button.disabled, "Deleting the last map clears the canvas and leaves creation available")
	await f.finish("Scene context")
