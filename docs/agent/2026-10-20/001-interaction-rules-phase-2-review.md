# interaction-rules：阶段 2 验收

- 任务 ID：interaction-rules
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2；任务完成）
- 依据：[计划](../2026-10-19/001-interaction-rules-plan.md)（交接时的提交 7e4087e）；[阶段 1 验收单](../2026-10-19/003-interaction-rules-phase-1-review.md)（106396b）；[Codex 阶段 2 执行汇报](../2026-10-19/004-interaction-rules-phase-2-execution.md)
- Git 基线：106396b6deee193f45a264e342a4d68f24404756
- 审查目标：7a5fb56b75964be29b488b792e7b19deae1c9337（interaction-rules 阶段 2 执行提交）
- 下一接手者：用户（任务完成；新需求从 PM 讨论开始）

## 审查范围

106396b..7a5fb56 的 18 个文件：

- Inspector：ActionListEditor 增加静态只读 attack 行与 bind_rule，InspectorPropertyRow 传入文档；InspectorPanel 在 Map 变化时只刷新已打开角色的 attack 行，不重绑标准动作。
- 运行页签：SimulationPanel 优先展示所选角色，所选不是角色时取 focus_actor；新增 health 与出局说明两个静态 Label。Simulation 新增 elimination 查询，在 eliminate 时记录。
- 测试：新增 interaction_rules_phase_2_ui，登记 verify.sh 的 headless 与 native 清单。
- 文档：README、interaction_rules（含阶段 1 非阻塞说明 1 的措辞）、scene_format、architecture、development、roadmap。

逐行阅读差异，对照计划的 D8、D11、P1、P6 与 AC2.1–AC2.3。另做四项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 写 native 探针，用真实下拉、键入、快捷键、树点击、运行与动作按钮和 TCP 客户端核对 attack 行与运行页签，并截图人工查看。
3. 在新 head 上重跑阶段 1 的随机项目与定点场景，与阶段 1 的消息记录逐字节比对，确认内核与协议没有变化。
4. 检查文档链接。

## 结论

通过。AC2.1–AC2.3 全部满足，没有需要返工的问题。interaction-rules 两个阶段全部验收通过，任务完成。

| AC | 核对结果 |
| --- | --- |
| AC2.1 | 满足。fps 场景中两个角色的 Action 栏都在标准动作之后、「+ 添加动作」之前显示只读 attack 行：「3 quota · 1 health」，下方提示「共享动作 · 在地图的 fps 设置中修改耗时和伤害」。行内没有输入框或按钮，添加菜单不含 attack，保存的节点文件不含 attack。探针保持角色选中，按真实 Cmd+Z 一次恢复原耗时，再一次撤销规则切换、隐藏该行，Cmd+Shift+Z 依次恢复；地图切到追逃后隐藏，撤销一次恢复且保留原设置；改伤害后第二个角色同步；960×600 与 1440×900 下不溢出。套件中的撤销 / 重做调用 c.undo / c.redo，真实快捷键由探针补核 |
| AC2.2 | 满足。探针用真实运行、动作按钮与树点击核对：开始时选中当前输入角色，显示 health 4 与「状态：在场」；选中另一角色时显示它自己的 health（被攻击后 4 → 2），它的按钮禁用且点击不提交；选中地图回到当前输入角色；再次攻击后，被击倒者显示 health 0、「「character (2)」被「character」击倒，已出局（tick 2）」，没有动作按钮。两个行为树角色互相射击时，选中其中一个，不需要输入，health 也随时钟依次变为 3、2、1、0；两人同刻出局后，各自显示击倒自己的对方；逃方撞上捕方时显示「……被……抓捕，已出局（tick 1）」，追逃不显示 health；外部 reset 后不点击也刷新为 health 4。停止后两项清空，模型与历史不变 |
| AC2.3 | 满足。README「地图交互规则」写明两种规则的设置、Action 栏 attack 行与运行页签表现，其他文档同步，没有遗留「留待阶段 2」的说法；新套件登记两份清单；全量验证见「验收证据」 |

### 截图

人工查看了 attack 行（两种窗口尺寸）、运行开始、查看被攻击的另一角色、击倒出局、抓捕出局和 960×600 整窗截图：文字完整换行，没有截断或重叠；画布不画出局角色，选中它时也不画视野。

### 内核与协议回归

Simulation 只增加 elimination 字段与查询，不进入观测、协议或日志。新 head 上用相同种子重跑阶段 1 的 120 个随机会话与 10 个定点场景，130 份消息记录与阶段 1 逐字节相同，也与参考模型一致；随机会话仍为 13,877 条消息，抓捕、击倒、attack 与自动结束的次数与阶段 1 相同。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 7a5fb56）：56 个 headless、34 个 native 共 90 个套件，10,799 项检查全部通过，与汇报一致；interaction_rules_phase_2_ui 为 headless 43 项、native 44 项。日志中没有 SCRIPT ERROR / ERROR；结束后用户数据目录只有引擎目录和 workspace_preview_v7。日志在 `.godot/interaction-rules-review/p2/full-native.log`。
- 探针 41 项观察全部符合预期，日志与截图在 `.godot/interaction-rules-review/p2/`，不纳入 Git。
- `git diff --check 106396b..7a5fb56` 通过；8 份变更文档的 186 个本地链接与锚点有效。

## 阶段 1 非阻塞说明的处置

1. interaction_rules.md 已改为「先是自身 actions 中的标准动作」，关闭。
2. 规则钩子没有新增对 Simulation 的类型声明，关闭。
3. global 等级观测的耗时问题不属于本任务，仍留待以后需要时处理。

## 交接

阶段 2 验收通过，interaction-rules 任务完成。后续如做 Python 原生仿真等新需求，从 PM 讨论开始。
