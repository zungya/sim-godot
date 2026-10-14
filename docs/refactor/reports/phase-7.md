# 阶段 7：动作与快捷键、撤销 / 重做入口

## 首个提交：阶段 6 验收小项 Z1–Z4

此提交先于动作与快捷键的改动，包含阶段 6 验收文件及其 design.md / phases.md 修订。

- Z1：数值 / vec2 仅对 is_editing() 为真的输入框提交。现有同帧撤销 / 保存用例保留焦点，并检查焦点确实仍在数值框；模型、历史、redo 和磁盘值不变。
- Z2：MeasureTool 只在进行中的测量被取消时发出 canceled，先结束手势再通知窗口；窗口重新计算尚未测量的提示，不恢复旧测量。Esc 回归核对草稿不变及提示恢复。
- Z3：工具登记增加 requires_visible，CanvasTools.is_enabled_for 统一查询可用范围与显隐；Toolbar 不再按工具 id 判断是否禁用。
- Z4：删除只被测试调用的 MapScene.terrain_selection_cell_count，三个套件直接使用 tool.selection_count。

## 首个提交验证

受影响的 terrain_inspector、grid_calibration、terrain_editing、terrain_shapes、terrain_occupancy 全部 headless / native 通过，检查数分别为 40/40、24/27、26/31、18/18、14/14。开发中的失败套件立即退出；一次原生预览失败后补充手势 / 草稿 / 像素定位信息，局部重跑通过。git diff --check 通过。

## 本阶段主体

待实施动作注册、菜单与工具栏绑定、单一快捷键入口，以及完整 headless / native / display 验证。
