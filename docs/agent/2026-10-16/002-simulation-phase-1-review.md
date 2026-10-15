# simulation：阶段 1 验收

- 任务 ID：simulation
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1）
- 依据：[计划](../2026-10-15/019-simulation-plan.md)（交接时的提交 4bc0a36）；[Codex 阶段 1 执行汇报](001-simulation-phase-1-execution.md)
- Git 基线：4bc0a36f3831893401fb5278a3e93717977a72aa
- 审查目标：6a81670（simulation 阶段 1 执行提交）
- 下一接手者：用户（决定是否下达阶段 2 执行指令）

## 审查范围

4bc0a36..6a81670 的 59 个文件：

- 格式：character 删除 destory 组；camera、detection 改为进入、离开两个 eventTrigger；action_list 增加 jump；版本 6 / 6 / 5。
- core：新增 `editor/core/sim/simulation.gd`；CharacterVision 改为纯数值接口；CellOccupancy 提取占位位运算供仿真共用。
- state：SimulationSession（节奏、暂停、当前输入角色）；EditorContext 的运行生命周期、运行前校验与编辑锁定；损坏场景修复后的通知顺序调整。
- UI：右上角按钮与 Run 菜单、InspectorDock 的「运行」页签、MapScene 按运行状态绘制、Inspector / 场景树 / Script / 地形卡片 / 工具栏 / 地图页签的锁定、状态栏。
- 测试：新增 simulation 与 simulation_ui，修改 12 个现有套件、UIFixture、开发预览场景和 verify.sh。
- 文档：scene_format、README、architecture、development、fixture README。
- 本机清理：用户数据目录的删除结果与 v6 预览。

逐个文件阅读差异并对照 D1–D11、P1–P21 和 AC1.1–AC1.12。另做两项独立核对：按 scene_format 的阶段 1 规则用 Python 实现一个参考模型，与内核逐条比对决策时间线和动作结果；在原生窗口跑一遍运行流程并截图。

## 结论

通过。AC1.1–AC1.12 全部满足。阶段 2（AC2.1–AC2.7）尚未开始。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | character 的登记只保留显示与碰撞的前五项，不再有 destory 组；camera、detection 的两个引用标签为「敌人进入时 eventTrigger」「敌人离开时 eventTrigger」；ACTION_NAMES 末尾增加 jump，jump 与 destroy 一样只含 name，Inspector 显示「由 jump 决定」；版本 6 / 6 / 5，F5 预览目录为 v6 |
| AC1.2 | Simulation 只接收 SceneExport.encode 的结果并深拷贝，不引用 SceneDocument、state 或 UI；时间以每 tick 60 个整数单位表示（1–5 的最小公倍数），比较全部是整数。探针结束运行后，角色的节点文本和历史状态都没有变化 |
| AC1.3 | 决策只记录意图，到期时刻 = 决策时刻 + 耗时 × 60 / Quota；同一时刻先按 Priority 结算全部到期动作，再按 Priority 请求；有 directInput 角色待输入时，时间停在该时刻 |
| AC1.4 | 移动在完成时先转向，再判断越界和占位；占位与编辑器使用同一套位运算，物品不占位，打开的门不占位。探针中向墙移动的结果是「right · 被「terrain」挡住（tick 1/3）」，朝向变为右，位置不变 |
| AC1.5 | 运行期间选中角色的视野由内核按运行中的位置、朝向计算，CharacterVision 与编辑器预览共用。截图中角色紧贴墙朝右时只看到贴身一圈，转向朝上后视野扇形随之改变 |
| AC1.6 | 运行前，运行按钮可用、暂停和结束禁用；运行中，运行按钮禁用、暂停和结束可用；暂停后状态为「已暂停」、动作按钮禁用；结束后回到 Inspector 页签，「运行」页签移除。无地图、草稿格式错误、场景有错误时拒绝运行（simulation_ui） |
| AC1.7 | EditorContext 在事务、撤销 / 重做、放置、帧选择、地图增删和排序处统一拒绝，ProjectController 拒绝新建地图；界面侧锁定 Inspector、场景树显隐和右键菜单、Script、地形卡片、工具栏、新建地图页签。探针在运行中直接调用 edit 得到 SIMULATION_RUNNING；切换地图会先停止运行 |
| AC1.8 | 运行开始时「运行」页签切到前台，轮到的角色被选中；页签显示时间、状态、角色、阵营、Quota、携带物品、上一个动作和动作耗时，例如「up · 1 quota（1/3 tick）」。探针在提交动作后切到 Inspector，下一次请求时页签自动切回 |
| AC1.9 | 非 directInput 角色每次都选 wait；探针中设为 formatInput 的蓝方角色始终原地不动，也没有被请求输入；没有待输入时按每秒 4 tick 推进，状态栏和页签同步显示时间 |
| AC1.10 | scene_format 写明时间、意图与完成、移动与失败、同一时刻的顺序（含阶段 2 的完整顺序）、耗时来源、控制方式与运行锁；README、architecture、development 与实现一致 |
| AC1.11 | simulation、simulation_ui 已登记到 headless 与 native；回归数据包含进入 / 离开引用与 jump |
| AC1.12 | 复查用户数据目录：只剩 logs、objectdb_snapshots、shader_cache、vulkan 和 workspace_preview_v6。汇报记录只删除了 workspace_preview_v5（12 个文件），引擎目录的 device / inode 未变，F5 入口探针确认 v6 项目与节点版本 |

### 独立核对：按文档重写调度与移动

- 编辑器侧：`.godot/simulation-review/phase1/dump_timeline.gd` 用固定种子生成 200 个随机场景，网格 3–8 格见方。每个场景有 2–5 个角色：Quota 1–5，各动作耗时 1–3，Priority 经编辑器的交换操作打乱，Layer 与 IndependentOccupy 随机。场景中还有墙、开或关的门、草地，以及可能与角色同层的 camera。每个角色按预先生成的随机动作序列提交动作，运行到第 24 tick，记录每次决策的时刻、每次结算的结果和最终位置。
- 参考模型：`.godot/simulation-review/phase1/check_timeline.py` 只依据 scene_format 的规则文字，用精确分数表示时间：在 k + i/q 时刻请求；完成时转向并判断越界与占位；同一时刻按 Priority 先结算、后请求。
- 结果：200 个场景全部一致，覆盖 26,177 次决策、25,477 次结算，其中 7,269 次移动失败，1,246 次是被其他角色挡住。
- 有效性：分别把参考模型改成「Priority 从大到小结算」「被挡住时不转向」「决策时立即生效」，各自出现 200、109、200 个场景不一致。
- 局限：动作序列是预先生成的，不依赖当时的状态，因此这项比对验证不了「同一时刻的决策基于同一份状态」；这一点由 simulation 套件中提交意图不改变世界、逆序提交结果相同的检查覆盖。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 6a81670）：61 个套件共 8907 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录只有引擎目录和 workspace_preview_v6。总数与汇报一致。日志在 `.godot/simulation-review/phase1/full-native.log`。
- 原生运行探针 `.godot/simulation-review/phase1/probe_run_ui.gd`：按钮状态、编辑被拒、向墙移动只转向、页签自动切回、暂停、结束后文本与历史不变，结果见上表。截图为 `run_waiting.png`、`run_after_moves.png`、`run_stopped.png`。
- `git diff --check 4bc0a36..6a81670` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 运行前会应用所有地图的草稿，而计划 P12 写的是「与导出一致」，导出只应用当前地图的草稿。这样一来，另一张地图里有格式错误的草稿也会阻止当前地图运行，那份草稿还会被顺带应用。目前通常只编辑当前地图，影响不大；以后可以改为只应用当前地图的草稿。
2. 时间单位取每 tick 60 份，依赖 Quota 不超过 6。以后如果放宽 Quota 范围到 7 或以上，需要同时调整时间单位（6 仍能整除 60），否则会出现除不尽的时刻。
