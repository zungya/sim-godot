# object-placement：阶段 2 验收

- 任务 ID：object-placement
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过；R1、R2 为非阻塞问题，转入阶段 3 首个提交修复
- 依据：[计划](../2026-10-14/018-object-placement-plan.md)（交接时的提交 de7ba3d）；[阶段 1 验收单](001-object-placement-review.md)；[Codex 阶段 2 执行汇报](002-object-placement-execution.md)
- Git 基线：9c7580cbbc3f00502be058e8cab54a7e1b9a95cd
- 审查目标：94cd3b44247a678cd557d8111679eecfeaee4750
- 下一接手者：用户（向 Codex 下达阶段 3 执行指令，并要求先修复 R1、R2）

## 审查范围

9c7580c..94cd3b4 的 46 个文件：

- core：类型登记、cell kind、占位、规则、事务、SceneOps、地形预设。
- state：EditorContext 的待创建、删除和表单拒绝。
- 画布与工具：CellMarkers、CellRenderers、MapScene、MapView、PlacementTool、CellMoveTool、SelectTool、CanvasTools、move 图标。
- 面板与组装：Inspector 单格控件、树菜单、Workspace、ViewportWorkspace。
- 测试：新增 object_placement 套件，修改 8 个现有套件和 verify.sh。
- 文档：README、scene_format、architecture、development、交接索引和执行汇报。

逐个文件阅读差异，并对照计划的属性表、用户流程和 AC。疑点用 `.godot/object-placement-review/probe_phase2.gd` 实测。

## 结论

通过。AC2.1–AC2.13 全部满足，阶段 1 验收单的后续注意 1–3 已处理。R1、R2 是删除对象的使用体验问题，不影响数据、格式和既有行为，要求在阶段 3 的首个提交中修复，阶段 3 验收时复核。

| AC | 核对结果 |
| --- | --- |
| AC2.1 | terrain 登记 independent_occupy（Collision 组，位于 Priority 之后，requires=kind，默认 true），三种预设都写入 true；占位要求双方勾选且 Layer 有交集；真实勾选框重新勾选冲突会被拒绝并恢复控件；旧文件补 true 并报 warning |
| AC2.2 | laser 从登记中移除，菜单和 schema 随之同步；磁盘上的 laser 节点报 NODE_TYPE，整场景保留原文，改为 character 后可修复（node_codec 与 project_storage 均有用例）；版本保持 2 / 1 |
| AC2.3 | detection 的 8 项属性、默认值、分组与计划逐项一致；导出只含 name、cells、collision_mask、priority、detect_event_trigger |
| AC2.4 | detection 复用六个选区工具与绘制登记，可与 terrain 重叠；native 像素检查确认使用自身颜色和不透明度；显隐禁用工具 |
| AC2.5 | cell kind 严格要求两个整数并检查上下界；jump 的 start / end / cost 与计划一致，S 与 E 可同格；越界诊断定位到字段和行号 |
| AC2.6 | 待创建状态只由 EditorContext.placement 持有；树菜单发起时先切回 2D，第一次点击只记录 S，第二次以一个事务创建并选中；Esc、工具按钮、选择、地图、Script、编辑、撤销 / 重做、关闭项目都会取消，且不留下节点或历史 |
| AC2.7 | 移动工具只拖动命中的端点，松开提交一次；同格时命中 E，其他格无效果；Esc 和隐藏都会阻止移动 |
| AC2.8 | CellMarkers 登记 S / E，MapScene 绘制标记与选中高亮，同格合并显示为「S/E」；自身或父层隐藏时不绘制、不可点选 |
| AC2.9 | 缩小网格时裁剪 terrain 和 detection 的格子；jump 端点越界时整次拒绝（CELL_RANGE，定位到 start / end），模型对象和历史不变 |
| AC2.10 | 选择工具点击可见的 S 或 E 时选中 jump；区域填充不参与点选；点击其他位置保持原行为 |
| AC2.11 | 树菜单的「删除」与 Delete 键共用 node.delete 动作，一次撤销即可恢复；固定节点由事务拒绝，菜单和动作也不提供；有草稿或仍被引用时拒绝，Output 说明原因。交互细节见 R1、R2 |
| AC2.12 | 四份正式文档与实现一致，包括 cell kind、对象表、IndependentOccupy 规则、导出校验、laser 修复方式和新的用户操作 |
| AC2.13 | 新套件已登记到 verify.sh 的 headless 与 native；带新类型的项目往返完整，未变节点再次保存复用文件；失败时节点对象身份与历史不变 |

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R1 | `editor/workspace.gd` 的 node.delete 只绑定 KEY_DELETE。Mac 键盘上标着「delete」的键发出的是 Backspace，要按 fn+delete 才产生 KEY_DELETE。探针：树焦点下按 Backspace，对象不被删除；按 KEY_DELETE 才删除。用户在 macOS 上按「Delete 键」时没有反应 | node.delete 同时接受 Delete 与 Backspace，文本焦点下仍不触发；README 输入表和菜单显示同步更新。object_placement 增加树焦点下按 Backspace 删除、文本框内 Backspace 只删字两条检查。如果用户改选 Cmd+⌫（Finder 和 Godot 编辑器在 macOS 上的习惯），按用户选择实现 | Codex | 转入阶段 3 首个提交 |
| R2 | `EditorContext.delete_selected` 在 edit() 内部已调用 _reject，状态栏和画布提示显示的是原始规则消息。探针：删除被 detection 引用的 eventTrigger 时，两处都显示「引用必须指向已存在的目标节点，允许的类型为：eventTrigger」，只有 Output 显示「不能删除「eventTrigger」：对象「detection」仍引用它。」 | 删除被拒绝时，状态栏、画布提示与 Output 显示同一条清楚的原因，并指出引用者；草稿拒绝保持现有的清楚文案。实现方式由执行者决定，不在 UI 重写引用规则。object_placement 检查状态栏与画布提示的文字 | Codex | 转入阶段 3 首个提交 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 94cd3b4）：29 个 headless 套件 5691 项、18 个 native 套件 1141 项，共 6832 项检查全部通过；本次日志中没有 SCRIPT ERROR / ERROR。总数与汇报一致。
- 探针 `.godot/object-placement-review/probe_phase2.gd`（不纳入 Git）的输出：Backspace 不删除、KEY_DELETE 删除；删除被拒绝时状态栏与画布提示显示原始引用消息；Inspector 重名报错同时出现在画布提示栏。
- 本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. MapView 现在把所有被拒绝的编辑都显示在画布提示栏，原来只有占位冲突才显示，Inspector 的报错因此也会出现在画布上。行为一致、无害，可以保留；但执行汇报写的是「无范围偏差」，以后此类行为变化应在汇报中列明。
2. 阶段 1 的「多个占用者时按文档顺序提示第一个」检查，随临时登记用例一起删除了。阶段 3 camera 加入占位后，可以用 terrain 与 camera 两种真实类型补回。
3. 阶段 3 注意：CellMoveTool 的提示文字（「拖动 S 或 E 标记」）和必须按在标记上才能拖动的规则是按 jump 写的。计划 AC3.4 要求 camera 点击或拖到任意目标格即可移动，需要按单格对象区分处理。
