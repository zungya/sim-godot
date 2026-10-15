# object-placement：阶段 3 验收（含 R1、R2 复核）

- 任务 ID：object-placement
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过；R3 为纯文案问题，由 Claude Code 直接修复后关闭（见 [007 修复记录](007-object-placement-claude-fix.md)）
- 依据：[计划](../2026-10-14/018-object-placement-plan.md)（交接时的提交 de7ba3d）；[阶段 2 验收单](003-object-placement-review.md)；[Codex 前置返工汇报](004-object-placement-rework.md)；[Codex 阶段 3 执行汇报](005-object-placement-execution.md)
- Git 基线：b13cd2f137d9a76eadf554498235adb4a9a0f8d0
- 审查目标：6c9d9f178e83ae86ce3d06a5d53f07d329e230b2（R1、R2 返工）与 ec787e5a1ebc2736a747a4aef850bd75c3e2db40（阶段 3）
- 下一接手者：用户

## 审查范围

- 6c9d9f1 的 9 个文件：EditorActions 多键快捷键、node.delete 增加 Backspace、事务内补充删除引用的诊断文案、树菜单显示快捷键、README 和测试。
- ec787e5 的 41 个文件：
  - core：camera 登记、cell_frames kind、冻结、事务深复制、帧目标、网格裁剪、占位排除帧。
  - state：DocumentSession.selected_frame 与 EditorContext 的帧选择、帧操作。
  - UI：CellFramesEditor 与帧行、Inspector 映射、摄像头标记与帧选区绘制、移动工具区分单格与端点。
  - 测试：新增 camera_placement 套件并补充其他套件；正式文档与 roadmap。

逐个文件阅读差异，对照计划的 camera 属性表和 AC3.1–AC3.12。R1、R2 用 `.godot/object-placement-review/probe_phase3.gd` 实测。

## 结论

通过。AC3.1–AC3.12 全部满足；阶段 2 的 R1、R2 已修复，非阻塞说明 2、3 已处理。对象放置计划的三个阶段全部完成。

| 项 | 核对结果 |
| --- | --- |
| R1 | node.delete 同时接受 Delete 与 Backspace，文本焦点下不触发；探针确认树焦点下按 Backspace 可删除，菜单显示「删除（Delete / Backspace）」 |
| R2 | 删除仍被引用的对象时，事务把原 NODE_REFERENCE 诊断改为指出被删对象和引用者；探针确认状态栏、画布提示与 Output 都显示「不能删除「eventTrigger」：对象「detection」仍引用它。」；没有在 UI 重写引用规则 |
| AC3.1 | camera 的 14 项属性、顺序、默认值、分组、标签和 sim 与计划逐项一致；节点文本、项目存储、导出和 schema 自动接入；旧 camera 逐项补默认值并报 warning |
| AC3.2 | cell_frames 严格校验 1–100 帧、恰好 ticks / cells 两个字段、整数 tick 范围和每帧 cells 规则；诊断路径精确到 `properties.detection_action[2].cells[3]` 并有行号；冻结覆盖数组、帧字典和 cells，事务深复制不共享容器 |
| AC3.3 | 单击放置 camera，一个撤销步骤；占位冲突时提示占用者并保持待创建；取消规则沿用阶段 2 |
| AC3.4 | 未选帧时工具栏为选择 + 移动；camera 点击或从任意格拖到目标格即移动，冲突拒绝；帧格子保持绝对坐标 |
| AC3.5 | 帧行显示序号、格数和 tick；新增、删除（至少 1 帧）、上移、下移、100 帧上限；tick 文本严格校验不夹取，按住加减连续调整合并为一个撤销步骤 |
| AC3.6 | 帧选择由 DocumentSession 持有、context 统一修改；选中帧后切换为六种选区工具并默认涂选，选区只改该帧；再点取消；删除、排序、切节点 / 地图、撤销后的清除与跟随都正确 |
| AC3.7 | 摄像头形状标记使用自身颜色和不透明度，选中时高亮；只画选中 camera 的选中帧；隐藏时不画、工具禁用（native 像素检查） |
| AC3.8 | 缩小网格在一个事务内裁剪全部帧，position 越界整次拒绝，撤销恢复 |
| AC3.9 | position 与 terrain、其他 camera 按 Layer 和 IndependentOccupy 占位；检测帧不参与占位；默认 Layer 3 不与三种地形预设冲突 |
| AC3.10 | 选择工具点击可见摄像头标记可选中 camera |
| AC3.11 | README、scene_format、architecture、development 与实现一致；roadmap 改为剩余工作 |
| AC3.12 | camera_placement 已登记到 headless 与 native；带非默认 camera 的项目再次保存字节稳定 |
| 阶段 2 说明 2 | 已用真实 terrain 与 camera 补回「多个占用者按文档顺序提示第一个」的检查 |
| 阶段 2 说明 3 | 移动工具区分单格位置（任意目标格）与多端点（必须命中 S / E），提示文字随之区分 |

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R3 | `editor/ui/components/cell_frame_row.tscn`：同一帧行里「减少 tick」（TickDown）和「删除帧」（Delete）两个按钮都显示「−」，只有悬停提示不同，用户想减 tick 时可能误删帧 | 删除按钮改用不同的符号「×」，提示文字不变；只改显示文字，不改行为 | Claude Code | 直接修复（纯文案），见 007 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head ec787e5）：30 个 headless 套件 5917 项、19 个 native 套件 1196 项，共 7113 项检查全部通过；本次日志中没有 SCRIPT ERROR / ERROR。总数与汇报最终数字一致。
- 探针 `.godot/object-placement-review/probe_phase3.gd`（不纳入 Git）：Backspace 删除生效；删除被拒绝时状态栏与画布提示显示具名原因；树菜单显示两个快捷键。
- 本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. EditorContext 的帧选择和帧操作、CellFramesEditor 的绑定都写死了属性名 `detection_action`。目前只有 camera 有 cell_frames 属性，结果正确；以后再有类型使用 cell_frames 时，应改为从登记中找到该属性。
2. MapScene 和 PlacementTool 通过标签文字等于 "camera" 来决定画摄像头图标。以后增加其他图标类标记时，建议在 CellMarkers 登记中声明形状，而不是比较标签文字。
