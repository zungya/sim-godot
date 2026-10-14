# 检查点 4a 验收

审查范围：`54096fb..refactor-p4a`（`d0ca3b8`、`1b97c2c`）。验收方本地运行：

- `./tools/verify.sh`：25 组中 9 组 PASS、16 组旧 UI 套件失败，与报告的清单一致。检查点允许这些失败。
- `./tools/verify.sh --native workspace_slice`：headless 与原生各 45 项，全部通过。

## 结论：通过

检查点的目的是用一条真实路径检验状态层接口，这一点已经达到：

- 竖切测试在真实的 `application.tscn` 上，用真实的鼠标与键盘事件走完了：打开项目 → 树显示节点 → 选择 → Inspector 改名 → 撤销 / 重做 → 保存 → 关闭 → 重开后深度相等。
- `workspace.gd` 148 行，不持有文档状态；旧的地图列表、修改标记与 `mark_map_changed` 全部删除，没有新旧模型之间的桥接。
- `ProjectController` 按 design.md 9.1 实现了除导出之外的全部方法，不引用任何面板。
- 状态层没有为此改动。实施方的结论是接口够用，验收方核对代码后同意；`reveal`、`project_saved`、`output_requested`、`commit_pending_requested` 都被实际用上了。
- 阶段 3b 遗留的 U1 已修复，两条失败路径都有回归测试。
- 新代码没有 1.1 节禁止的写法，没有跨模块的私有访问；测试只使用公共成员与真实输入。

### 已接受的偏差

- Output 的活动日志用 `Diagnostic` 对象保存，severity 为 `info`。日志没有进入 `DiagnosticStore`，「日志不是诊断」的界限仍在。
- 开发入口（阶段 4 第 8 步的一部分）提前改为经 `ProjectController` 创建 v2 地图，因为它依赖的旧接口已删除。
- Workspace 暂时直接操作菜单项的可用状态（`_sync_menu`）。菜单在阶段 7 改为由动作驱动，届时删除。

### 需要处理

在阶段 4 的后续步骤中完成，最终验收时检查。

**W1　同一份外部修改在每次窗口获得焦点时重复报告**

- **复现**：项目有未保存修改，磁盘上的节点文件被外部改动。连续调用三次 `check_external_changes()`，日志、`notice`、`output_requested` 各发出三次。验收方已用探针脚本确认。
- **影响**：只要这份外部修改还在，用户每次切回编辑器，底部都会被切到 Output 页，并多一条相同的日志。旧实现会记住已经报告过的指纹。
- **修复**：记住已报告的指纹，指纹再次变化才重新报告。design.md 9.1 已注明。
- **测试**：同一份外部修改连续检查两次，日志与 `output_requested` 各只有一次；磁盘再次变化后重新报告。

**W2　状态栏在每次编辑后重置消息与悬停坐标**

- `StatusBarPanel._refresh_document` 在每次 `documents_changed`（即每次编辑）都调用 `set_map_active`，它会停掉消息计时、把消息换回空闲文字，并把悬停坐标清空。
- 画布接入后，每画一笔，状态栏的坐标都会闪回 `(—,—)`。
- **修复**：`documents_changed` 只更新修改标记与尺寸；只有「是否有当前文档」变化时才调用 `set_map_active`。

**W3　场景树、页签与信息窗口的显示内容要恢复现状**

- 固定节点现在显示原始 id（`image`、`grid`、`entity`…），图标与提示也是统一的；页签提示只有名称，信息窗口只有名称。
- 设计要求界面外观保持现状：底图、`Grid (n × m)`、Entity、Semantic、Trigger、Signal 的标题、图标与提示，页签提示中的尺寸与格长，信息窗口的内容，都要在阶段 4 结束前恢复。这不是 4a 的缺陷，列在这里以免遗漏。

**W4　FileSystem 的刷新与文件定位应归位到面板**

- 现在由 Workspace 监听 `project_saved` 重新扫描，并在 `_resource_selected` 中查找节点文件再 `reveal`。
- design.md 10.2 把这两件事放在 `FileSystemPanel`（`bind(context)`）。迁移其余面板时一并移入；状态栏提示改用 `context.notice`。

**W5　保存失败的两处提示**

- 清单损坏时 `save()` 只切到 Output 页，没有任何提示文字。与损坏场景的分支一样给出 `notice`。
- `create_map` 导入失败时，错误被写入 `project` 诊断通道，会一直留到下次保存或读取。导入失败不是项目的状态，只写日志与 `notice`。design.md 9.1 已注明。

**W6　Inspector 的刷新次数与属性转字符串**

- 一次编辑会触发 `document_edited`、`documents_changed`，有时还有 `diagnostics.changed`，Inspector 对每个信号都整体刷新一次，每次都把全部属性转成字符串，包括 terrain 的整个 `cells`。
- 这是过渡写法。改为注册表驱动的属性行时：一次编辑只刷新一次；`cells` 只显示数量，展开时才生成列表。

## 验证流程的调整

本次验收中，9 组旧套件在脚本出错后停不下来，整轮验证卡住，需要手动结束进程。验收方给 `tools/verify.sh` 加了单个套件的时间上限（默认 120 秒，`SIM_FRONT_TIMEOUT` 可调），超时的套件被终止并记为失败。用 20 秒上限重跑全量，结果与手动结束时相同，结束后没有残留进程。

## 下一步

继续阶段 4 的其余步骤。本次验收对 `design.md`、`phases.md`、`docs/development.md`、`tools/verify.sh` 的修改以及本文件，随下一次提交一起提交。
