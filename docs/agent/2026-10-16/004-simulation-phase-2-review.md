# simulation：阶段 2 验收

- 任务 ID：simulation
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2；本计划的两个阶段全部完成）
- 依据：[计划](../2026-10-15/019-simulation-plan.md)（交接时的提交 4bc0a36）；[阶段 1 验收单](002-simulation-phase-1-review.md)；[Codex 阶段 2 执行汇报](003-simulation-phase-2-execution.md)
- Git 基线：be181dabed351754186bde77aebf8ffa52eb234e
- 审查目标：3b8a97d（simulation 阶段 2 执行提交）
- 下一接手者：用户（阶段 3 外部接口按计划另行讨论）

## 审查范围

be181da..3b8a97d 的 16 个文件：

- core：Simulation 增加 camera 帧循环、检测进入 / 离开状态、eventTrigger / passEvent / signalEvent、timer、pick / destroy / jump 的目标锁定与完成判定、对象移除和纯数据日志。
- state：EditorContext 在运行开始和每次推进后，把内核日志加上 tick 输出到 Output。
- UI：MapScene 按运行状态绘制所有 camera 的当前帧、打开的门、移除的对象与地形格；「运行」页签显示目标耗时、不可用原因和携带物品名称。
- 测试：新增 simulation_phase_2 与 simulation_phase_2_ui，调整阶段 1 的一处期望；verify.sh 登记。
- 文档：scene_format、README、architecture、development。

逐行阅读内核的阶段 2 逻辑，对照计划的阶段 2 规则、P5–P10 与 AC2.1–AC2.7。另做两项独立核对：把阶段 1 的 Python 参考模型扩展到阶段 2 的全部规则，与内核逐条比对事件日志和最终状态；在原生窗口跑一遍完整交互并截图。

## 结论

通过。AC2.1–AC2.7 全部满足。simulation 计划的两个阶段都已验收；阶段 3（外部接口）按计划另行讨论并立计划。

| AC | 核对结果 |
| --- | --- |
| AC2.1 | camera 从 tick 0 的第 0 帧开始，在整数时刻按「tick 对总周期取余」定位当前帧，周期用 64 位整数累加；画布绘制每个未被摧毁、可见的 camera 的当前帧，与是否选中无关。截图中 tick 0 显示第 0 帧，tick 8 循环回第 0 帧 |
| AC2.2 | 检测按检测源的文档顺序、角色的 Priority 处理，只记录敌方角色；状态变化才触发进入 / 离开，停留不重复；运行开始先检测一次；每结算一个动作后都更新检测；被摧毁的 camera 退出检测且不补离开事件。探针中角色在 tick 6 走到第 0 帧的格子时 camera 正处于第 1 帧，未触发；tick 8 切回第 0 帧后立即触发进入和警报 |
| AC2.3 | eventTrigger 按 events 顺序立即执行；passEvent 打开所有绑定且已加载的地形，之后不占位、不挡视线，画布以较淡填充加绿色轮廓显示；signalEvent 按 signals 顺序输出。探针 Output：拾取钥匙 → 执行「开门」→ 打开门 → 输出「广播 → noticeCli：钥匙已拾取」 |
| AC2.4 | timer 只在 interval 的正整数倍 tick 执行，同一时刻按文档顺序；整数时刻的顺序为切帧并检测、timer、逐个结算动作，最后请求 |
| AC2.5 | pick 锁定脚下第一个可拾取物品；destroy 按 camera、物品、已加载地形格的顺序锁定面前的目标及其耗时；jump 锁定第一个起点匹配的 jump。完成时目标已消失或终点被占则失败，照样消耗耗时。探针中 destroy 按钮显示「2 quota（2 tick）」，即目标墙的耗时；完成后只移除面前那一格墙，上下两格保留 |
| AC2.6 | Output 按实际执行顺序、带精确 tick 记录检测、触发链、事件、timer、开门和交互结果；「运行」页签显示携带物品「钥匙」和上一个动作，后续的检测和文字输出不会覆盖上一个动作 |
| AC2.7 | scene_format 写明完整的时刻顺序、检测状态、触发链、timer 与三种交互的目标锁定和失败规则；架构与开发文档同步；新增套件已登记 |

### 独立核对：按计划规则重写阶段 2

- 编辑器侧：`.godot/simulation-review/phase2/dump_phase2.gd` 用固定种子生成 220 个随机场景，网格 5–9 格见方。场景包含：
  - 2–4 个角色，Quota、阵营、朝向随机，部分带 pick、destroy、jump。
  - 0–2 个 camera，帧和格子随机，可摧毁性、三个触发引用随机；0–2 个 detection。
  - 0–3 个物品，可拾取、可摧毁和触发引用随机。
  - 墙和绑定 passEvent 的门；1–3 个 eventTrigger 打乱引用的事件；0–2 个 timer；noticeCli 与 signalEvent；0–2 个 jump。
  - 每次决策从内核给出的可用动作中随机选择（有交互可选时一半概率选交互），运行到第 30 tick，记录决策、全部日志、各角色动作结果和最终状态。
- 参考模型：`.godot/simulation-review/phase2/check_phase2.py` 依据计划与 scene_format 的规则文字编写，不参考内核代码。它会复核每次决策在模型中确实可用，并自行计算耗时和锁定的目标。
- 结果：220 个场景全部一致，日志顺序、动作成败、最终位置 / 朝向 / 携带物品、对象存在性、camera 当前帧、地形剩余格子和门的状态都相同。样本包含进入 3,616 次、离开 3,502 次、eventTrigger 5,055 次、事件 11,194 次、noticeCli 输出 4,850 次、timer 2,055 次、开门 108 次、摧毁 1,193 次、jump 218 次、拾取 81 次。
- 有效性：分别把模型改成以下 9 种错误：
  - 能查出的 8 种（括号内为不一致的场景数）：timer 早于切帧（58）、动作早于切帧（154）、只在整数 tick 检测（176）、不发离开事件（178）、不区分阵营（180）、摧毁优先选地形（18）、tick 0 不做初始检测（91）、被摧毁的 camera 继续检测（54）。
  - 查不出的 1 种：「拾取 / 摧毁触发的事件挪到检测之后执行」。按现有规则，事件只会开门和输出文字，不会改变任何检测结果，这两种顺序在任何场景下结果都相同；文档已明确写为「事件当下执行，随后才更新检测」。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 3b8a97d）：64 个套件共 9108 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录只有引擎目录和 workspace_preview_v6。总数与汇报一致。日志在 `.godot/simulation-review/phase2/full-native.log`。
- 原生交互探针 `.godot/simulation-review/phase2/probe_phase2_ui.gd`：拾取钥匙开门、摧毁一格墙、穿过打开的门、等到 camera 切回第 0 帧被检测，Output 与页签结果见上表。截图为 `p2_start.png`、`p2_after_pick.png`、`p2_after_moves.png`、`p2_detected.png`，拼接图为 `p2_canvas_strip.png`。
- `git diff --check be181da..3b8a97d` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 角色和物品在同一格时，物品图标画在角色图标上面，把角色挡住了。拾取前角色必须站在物品上，所以这种情况在运行中很常见。以后可以让角色图标始终画在物品之上。
2. 阶段 1 验收单的两条说明仍然有效：运行前会应用所有地图的草稿；时间单位每 tick 60 份，Quota 放宽到 7 或以上时需要调整。
