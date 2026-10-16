# behavior-tree：阶段 3 验收

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 3；behavior-tree 阶段 1–3 全部验收通过，任务完成）
- 依据：[计划](013-behavior-tree-plan.md)（交接时的提交 c07ca36）的阶段 3；[阶段 3 计划增补](021-behavior-tree-phase-3-plan.md)（提交 2817af0）；[Codex 阶段 3 执行汇报](022-behavior-tree-phase-3-execution.md)
- Git 基线：2817af0c8c5528d55aa573c670dd884f77eca111
- 审查目标：1210b1ae984caf86b8c2065e0f303adea2e5bc82（behavior-tree 阶段 3 执行提交）
- 下一接手者：用户（任务完成；新需求从 PM 讨论开始）

## 审查范围

2817af0..1210b1a 的 37 个文件：

- 界面：新增 BehaviorTreeEditor（树形列表、分组菜单、参数表单、模板菜单）、BehaviorTreePresentation（中文名称、参数摘要、界面默认值）、RouteEditor 与路线行、RouteTool；InspectorPropertyRow 用两个新控件替换阶段 1 的只读摘要；MapScene 绘制路线并提供命中；CanvasTools 按节点类型限定路线工具；SimulationPanel 显示行为树状态。
- core / state：CellTarget 增加派生的 node_type；BehaviorRuntime.snapshot 与 Simulation.behavior_state 两个只读查询；EditorContext 构造帧目标时带上类型。
- 测试：新增 behavior_tree_ui、route_ui；behavior_runtime 增加 AC3.6 的两项检查；behavior_format_ui、character 更新预期；verify.sh 登记新套件。
- 文档：README、behavior_tree、architecture、development、roadmap。

逐行阅读差异，对照计划阶段 3 的实现要点、AC3.1–AC3.5 与增补的 AC3.6。另做五项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 把内核临时改成增补列出的两种另一读法，确认 AC3.6 的两项检查分别失败，随后还原。
3. 用阶段 2 的参考模型在新 head 重跑 100 个命令行会话，确认内核决策没有变化。
4. 两个真实输入探针（headless 与 native），覆盖套件没有走到的组合操作。
5. native 截图人工查看树形编辑器、路线列表与画布绘制的布局。

## 结论

通过。AC3.1–AC3.6 全部满足，没有需要返工的问题。连同阶段 1、2 的验收，behavior-tree 任务完成。

| AC | 核对结果 |
| --- | --- |
| AC3.1 | 满足。树形列表显示全部 17 类节点的中文名称和参数摘要；添加、套父节点、删除子树、上移下移、更换类型、修改参数都通过完整 root 的一次事务提交，各一个撤销步骤；根不能删除；不允许的类型更换、非法整数、越界格子、超过 16 层或 200 个节点都被拒绝，模型、节点身份和历史不变，显示恢复；运行中仍可选节点查看，全部编辑入口禁用。套件以真实菜单与表单覆盖；探针另外核对：输入非法 tick 后直接点击另一节点，诊断定位正确、模型和历史不变、选中移到所点节点；只有一个子节点的组合换成装饰节点时保留子节点；重新选择当前的 target 不改变数据 |
| AC3.2 | 满足。模板菜单按计划顺序列出四个模板，每个都整棵替换为独立容器，一个撤销步骤 |
| AC3.3 | 满足。路线工具只对角色提供：点击追加、拖动移动、松开一次提交、Esc 或切到 Script 取消；Inspector 修改坐标与停留、删除、上移下移、清空，各一个撤销步骤；越界、非整数、第 101 个点被拒绝；画布绘制编号点与连线，循环模式连回起点、往返不连；角色或父层隐藏时不画且工具禁用。探针另外核对：点击已有点而不移动不产生修改和历史；在一行输入非法停留后直接删除另一行，先拒绝、再删除，撤销一步恢复。截图中编号、连线、闭合线与列表布局正常 |
| AC3.4 | 满足。运行中选中行为树角色时显示树名、中文进行中路径（「选择 › 顺序 › 追击」）与记忆；选其他角色时隐藏；快照是复制品，修改它不影响内核；画布继续显示路线 |
| AC3.5 | 满足。README、behavior_tree、architecture、development、roadmap 已同步，本地链接与锚点有效；新套件登记 verify.sh；全量验证见「验收证据」 |
| AC3.6 | 满足。behavior_runtime 新增恰好两项检查，结果与增补描述一致。把内核改成「再评估前重新记录敌人」时，前 72 项通过、R5 检查失败；改成「扫描检查全部路线点」时，前 71 项通过、R4 检查失败（套件在第一个失败处停止）。两次都在运行后还原内核，工作区无改动 |

### 内核未变的核对

阶段 3 对内核只增加两个只读查询。用阶段 2 的参考模型在 head 1210b1a 重跑 A 批 100 个命令行会话：12,012 条消息与参考模型逐字节一致，100 份记录与阶段 2 时逐字节相同。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 1210b1a）：52 个 headless、32 个 native 共 84 个套件，10,395 项检查全部通过，总数与汇报一致；日志中没有 SCRIPT ERROR / ERROR；结束后用户数据目录只有引擎目录和 workspace_preview_v7。日志在 `.godot/behavior-tree-review/p3/full-native.log`。
- AC3.6 变异：`.godot/behavior-tree-review/p3/ac36_mutants.sh` 与 `ac36-*.log`。
- 探针、截图与重跑记录在 `.godot/behavior-tree-review/p3/`，不纳入 Git。
- `git diff --check 2817af0..1210b1a` 通过；7 份变更文档的 167 个本地链接与锚点有效。

## 非阻塞说明

1. 在「更换类型」菜单中选当前类型，也会按「参数取新类型的默认值」重置参数并产生一个撤销步骤，例如 timeout 的 7 tick 变回 10。这与计划字面一致，可以撤销；以后整理界面时，可以让选当前类型不产生修改，或在菜单中禁用当前类型。
2. 添加子节点因超过 200 个节点被拒绝后，树中的选中会回到根节点，而不是停在原节点。模型与历史不受影响。
3. 画布上点击已有路线点总是拖动它，所以不能用点击在同一格再追加一个点（例如 A→B→A 的循环）。可以先在别处追加，再在 Inspector 改坐标，或改用往返模式。这是计划「点击添加、拖动已有点」的合理取舍。
4. 汇报记录了第二轮全量中 native_terrain_editing 一次未获得窗口焦点，单独复跑与最终全量都通过；我的全量运行中它也通过。如果再次出现，应单独排查该套件的焦点获取。
5. 阶段 2 验收单非阻塞说明 1 中 global 等级观测的耗时问题仍然存在，留待以后需要时处理。

## 交接

阶段 3 验收通过，behavior-tree 任务完成。上述非阻塞说明不要求本任务处理；交互规则（捕获、攻击等）与 Python 仿真环境按计划另立任务，从 PM 讨论开始。
