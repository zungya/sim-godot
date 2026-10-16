# behavior-tree：行为树、观测等级与巡逻路线

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-16 确认全部范围，含 D1–D5、默认处理 P1–P14 和三个阶段）
- 依据：用户 2026-10-16 对话中关于对抗规则切换与行为树的讨论及答复，逐条记录在「需求与决策」；[character 计划](../2026-10-15/014-character-plan.md)的 D6、P11（控制方式）；[sim-interface 计划](005-sim-interface-plan.md)的观测与协议 v1
- Git 基线：f841f699b709afd440dc25f720d73a69320f382b
- 下一接手者：用户向 Codex 下达阶段 1 执行指令后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 仿真分三层：内核（时间轴、移动、占位、视野、检测、事件，已完成）；交互规则（角色之间的对抗怎么判定，每个场景选一种）；控制方式（谁来出动作）。先做行为树，交互规则另立任务 |
| D2 | 每个角色单独设置观测等级，三选一：全局（任何时刻都知道全部信息，上帝视角）；开局地图 + 自身观测（开局知道全局地图，但不知道敌人）；仅自身观测。formatInput 与行为树角色使用同一套规则。例如驻守者一般知道自己家的布局，进攻者不一定知道 |
| D3 | 第一版做通用的行为树，加树形编辑面板和几个模板 |
| D4 | 行为树属于对外契约：随场景导出，文档写清每种节点的规则，以后的 Python 仿真可以据此精确复现 NPC |
| D5 | patrolNpc 并入行为树的「巡逻守卫」模板，Algorithm 改名为行为树。这是不兼容变更，需要升版本；升级后删掉没有用的旧版本测试，不保留 |

### 默认处理（用户已随计划一并确认）

| ID | 处理 |
| --- | --- |
| P1 | 分三个阶段、逐阶段验收：阶段 1 做格式、观测等级与协议 v2；阶段 2 做行为树的执行；阶段 3 做编辑界面 |
| P2 | 新增固定分类 `behavior`（LogicLayer，parent 为 map，排在 signal 之后），其下创建 `behaviorTree` 节点，属性为 name 和 root（整棵树）。角色通过 `behavior` 属性引用一棵树，多个角色可以共用。各角色不同的参数（巡逻路线）放在角色身上 |
| P3 | Controller 改为 directInput、formatInput、behaviorTree 三项，显示为 directInput、FormatInput(resp)、行为树。Controller 为行为树时，`behavior` 必须非空：否则场景校验报 REQUIRED_REFERENCE（定位 properties.behavior），修改被拒绝。所以要先在「行为树」一栏选好树，再切换 Controller。`behavior` 在其他控制方式下也保留和导出，只是不使用 |
| P4 | 观测等级是角色属性 `observation_level`，默认「仅自身观测」。各等级可以使用的信息见下文「观测等级」，formatInput 与行为树角色相同 |
| P5 | 「开局地图」不含任何其他角色，敌我都不含；队友的位置留给以后的阵营信息传递（警报箱等） |
| P6 | 协议升为 v2，观测改动见下文「协议 v2」。hello.scene 仍是完整初始场景，供外部程序计算奖励等；策略按角色的观测等级只使用相应的信息 |
| P7 | 行为树的评估、寻路和记忆规则见下文「行为树规格」，全部是确定性的，不含随机 |
| P8 | 行为树只读取该角色这一刻的观测（与协议发给同等级 formatInput 角色的观测由同一函数生成）、它自己的静态属性和自己的记忆，不读取其他运行状态。Python 仿真据此可以写成「观测 → 动作」的函数 |
| P9 | 行为树角色在所有宿主中都由内核在请求阶段自动出动作：编辑器运行、编辑器外部协议、命令行运行器。命令行中的 directInput 仍原地等待并提示。阶段 1 中行为树角色暂时原地等待，并在编辑器 Output 和命令行 stderr 各提示一次 |
| P10 | 限制：每棵树最多 200 个节点、深度最多 16 层；tick 参数为 1–10000；距离参数为 0–10000；路线最多 100 个点，每点停留 0–10000 tick。以后放宽不用升版本 |
| P11 | 模板放在 core/scene，作为 behaviorTree 新建时的默认值和编辑面板的模板菜单：巡逻、巡逻守卫（新建默认）、定点守卫、逃跑者，内容见下文 |
| P12 | 编辑界面（阶段 3）：选中 behaviorTree 时，Inspector 用树形列表编辑；选中角色时，工具栏出现「路线」工具，Inspector 列出路线点；「运行」页签显示选中的行为树角色当前进行中的节点和记忆。阶段 1、2 中 root 和 route 在 Inspector 显示只读摘要，可以在 Script 中编辑 |
| P13 | 版本：sim-node 7、sim-project 7（新增固定节点，旧清单不能用）、sim-scene 6（Controller 选项改变）、sim-protocol 2；F5 预览改用 `user://workspace_preview_v7`。阶段 1 全部验证通过后删除本机的 `workspace_preview_v6` 和届时存在的测试残留，范围限于 Godot 用户数据目录，不动 logs、shader_cache、vulkan、objectdb_snapshots 等引擎数据 |
| P14 | 旧版本测试清理（D5）：版本拒绝用例只保留上一版本（6）、下一版本（8）和类型错误的版本值（7.0、"7"、null），删除 1–5；删除只为证明旧字段或旧类型已经移除的用例，例如 terrain 的 priority、destroy_timecost、jump 的 cost、detect_event_trigger、character 的摧毁属性、entrance 类型、signalEvent 的单条信号字段、Collision Priority 一行。通用的未知属性拒绝用例保留。涉及 patrolNpc、algorithm 的用例改用新的选项。格式文档删除旧字段的改名历史，只描述当前格式 |

## 格式变化（阶段 1）

### 固定结构与类型

| 变化 | 内容 |
| --- | --- |
| 固定节点 | 新增 `{"id": "behavior", "type": "LogicLayer", "parent": "map"}`，排在 signal 之后；`behavior` 成为保留 id |
| behaviorTree | parent 为 behavior；属性 name（string，默认 behaviorTree）、root（behavior_tree，默认巡逻守卫模板，标签「行为树」）；不在画布绘制，没有 visible；导出 name、root；被角色引用时不能删除 |

### character 属性

在现有属性中插入或修改以下各项，其余不变：

| 属性 | 位置 | kind / 范围 | 默认值 | sim / 分组 / 标签 |
| --- | --- | --- | --- | --- |
| observation_level | awareness_range 之后 | enum local / map / global | local | true / vision / 观测（仅自身观测 / 开局地图 + 自身观测 / 全局（上帝视角）） |
| controller | 原位置 | enum directInput / formatInput / behaviorTree | directInput | true / controller / Controller（directInput / FormatInput(resp) / 行为树） |
| behavior | controller 之后 | node_ref → behaviorTree | 空 | true / controller / 行为树 |
| route | behavior 之后 | route | [] | true / patrol / 路线 |
| route_mode | route 之后 | enum loop / pingpong | loop | true / patrol / 路线模式（循环 / 往返） |

### 新 kind

| kind | JSON | 规则 |
| --- | --- | --- |
| route | `[{"cell": [3, 4], "wait": 2}, {"cell": [8, 4], "wait": 0}]` | 0–100 项，每项恰好包含 cell 和 wait；cell 为两个整数，必须在当前网格内；wait 为 0–10000 的整数（tick）。按原顺序保存。缩小网格时有点越界则整次拒绝。诊断定位到 `properties.route[i].cell` / `.wait` |
| behavior_tree | 嵌套对象，见下文「节点与参数」 | 每个节点恰好包含 type、该类型的参数，组合与装饰节点另有 children。最多 200 个节点、16 层。规范顺序：type、参数（按表中顺序）、children。cell 参数必须在当前网格内，缩小网格时越界则整次拒绝。诊断定位到完整路径，例如 `properties.root.children[1].children[0].ticks` |

两种 kind 的运行时值像其他容器一样冻结，往返与第二次保存字节稳定。schema 输出新类型、新 kind 和新属性。

## 观测等级

| 等级 | 可以使用的信息 | 行为树的地图知识 |
| --- | --- | --- |
| local（仅自身观测） | 网格大小、自身属性、每次的观测 | 开局全部未知 |
| map（开局地图 + 自身观测） | 以上，加初始场景中除其他角色以外的内容（外部程序从 hello.scene 取得） | 开局为初始场景中每个已加载地形格是否挡住自己 |
| global（全局） | 以上，加每次观测中的 global 字段：全部其他角色、仍存在的物品与 camera、全图的地形变化 | 每次评估都等于当前的真实地形 |

「挡住自己」使用内核的移动规则：该格的地形（或角色、camera）与自己都 independent_occupy=true 且 Layer 有交集；打开的门不挡。

## 协议 v2

| 位置 | 变化 |
| --- | --- |
| hello | version 为 2，其余字段不变 |
| observation 顶层 | 依次为 time、self、visible_cells、seen、global（仅 global 等级）、actions、events |
| seen.terrain | 改为视野内现有的已加载地形格列表，每项 terrain、kind、cell、blocked（是否挡住自己），按 y、x 再按文档顺序；被摧毁的格子不再出现，打开的门 blocked 为 false。不再使用 destroyed / open 两个数组 |
| seen.characters | 每项在 facing 之后加 blocked |
| seen.cameras | 每项在 frame 之后加 blocked |
| global | characters（全部其他角色：id、faction、position、facing、carried、blocked）、objects（仍存在的物品：id、position）、cameras（仍存在的 camera：id、faction、position、frame、blocked）、terrain（全图与初始场景相比的变化：destroyed、open，同 world.state） |
| world.state | 不变 |

协议文档写明三个等级的含义与 hello.scene 的用途；示例重新生成；Python 示例客户端检查 v2。

## 行为树规格（阶段 2 执行）

### 评估

- **时机**：行为树角色每有一次行动机会，在该时刻的请求阶段（全部动作结算、检测更新之后）评估一次，选出恰好一个动作，按与其他控制方式相同的规则提交、计算耗时与结算。同一时刻的多个行为树角色基于同一份状态，互不影响。
- **结果**：每个节点返回成功、失败或进行中。叶子节点返回进行中，当且仅当它选出了这一次的动作；选出动作后本次评估立即结束。所以任一时刻最多只有一条从根到叶子的「进行中」路径。
- **根节点结束**：根节点返回成功或失败而没有选出动作时，立即从根再评估一次；仍没有动作则这一次选 wait。
- **中断与复位**：进行中的节点没有被继续执行时（被更高优先级的分支抢先，或被限时打断），它和它下面进行中的节点都复位：顺序节点回到第一个子节点，等待与限时的计时作废，执行动作的节点放弃结果，巡逻放弃本点的停留。复位不清除持久状态：巡逻走到第几个点及方向、冷却计时、记忆。
- **时间**：tick 参数按场景 tick 计，内部为 tick × 60 个时间单位，与观测中的 time 比较。

### 节点与参数

| type | 类别 | 参数（按顺序） | 规则 |
| --- | --- | --- | --- |
| selector | 组合 | children | 每次评估都从第一个子节点开始依次执行：失败则继续下一个；成功或进行中则本节点也返回同样结果，并中断此前进行中的排在后面的子节点。全部失败则失败；没有子节点时失败 |
| sequence | 组合 | children | 从上次进行中的子节点继续（不在进行中时从第一个开始）：成功则继续下一个；失败则复位并失败；进行中则本节点进行中。全部成功则成功；没有子节点时成功 |
| invert | 装饰 | children（0–1） | 成功与失败互换，进行中不变 |
| force_success | 装饰 | children（0–1） | 失败视为成功 |
| timeout | 装饰 | ticks、children（0–1） | 从开始进行中时计时；评估时已持续 ticks 个 tick 或更久，则中断子节点并失败 |
| cooldown | 装饰 | ticks、children（0–1） | 子节点成功后的 ticks 个 tick 内直接失败，不执行子节点 |
| see_enemy | 条件 | max_distance | 感知到的敌人中有一个与自己的曼哈顿距离不超过 max_distance（0 表示不限）则成功 |
| has_memory | 条件 | key | 记忆中有该项则成功 |
| at | 条件 | target、cell（仅 target 为 cell 时） | 自己位于目标格则成功；目标记忆为空则失败 |
| carrying | 条件 | 无 | 携带至少一个物品则成功 |
| move_to | 动作 | target、cell（仅 target 为 cell 时） | 已在目标格则成功；否则沿最短路径走一步（进行中）；没有路径或目标记忆为空则失败 |
| patrol | 动作 | 无 | 按角色的路线巡逻，见下文；不会返回成功 |
| chase | 动作 | 无 | 没有感知到敌人则失败；在可达的敌人中取路径最短的（相同时按观测中的顺序），朝它所在格走一步（进行中）；都不可达则失败。相邻时会朝它移动，因格子被占而失败，但会转向面对它 |
| flee | 动作 | 无 | 没有感知到敌人则失败；在可走的相邻格（不越界、不是障碍、方向在 Action 栏中）和原地中，取到最近敌人的路径距离最大的（只按地形障碍计算，不可达为无穷大），相同时按 up、down、left、right、原地的顺序；原地则选 wait。进行中 |
| wait | 动作 | ticks | 开始时记下截止时刻；未到截止则选 wait（进行中），到了则成功（不选动作，评估继续） |
| act | 动作 | action | 该动作在 Action 栏中且当前可用则选它（进行中），否则失败。下一次评估时按该角色上一个动作的结果返回成功或失败（不选动作，评估继续） |
| forget | 动作 | key | 清除记忆中的该项，成功（不选动作） |

装饰节点最多一个子节点，没有子节点时返回失败。target 为 cell（节点中给出的格子）、home（角色的初始位置）、last_enemy（记忆中最后发现敌人的位置）之一；key 目前只有 last_enemy；action 为 Action 栏的八种动作名之一。树可以被多个角色共用，所以 act 选到某角色 Action 栏中没有的动作时，对该角色返回失败。

### 感知、记忆与地图知识

- **感知到的角色与 camera**：local、map 等级为观测中视野内的（seen），global 等级为 global 字段中的全部。敌人是阵营不同的角色。
- **记忆 last_enemy**：每次评估开始时，如果感知到敌人，记为最近的敌人所在格（曼哈顿距离，相同时按观测中的顺序）。敌人消失后仍保留，只有 forget 清除。
- **地图知识**：每格是否挡住自己，开局按观测等级取值（见上表）。local、map 每次评估用视野内的格子更新：视野内某格有挡住自己的地形则为阻挡，否则为可通行；视野外的格子保持原来的知识。global 每次评估都用初始地形加 global.terrain 的变化得到当前地形。

### 寻路

- 网格内的格子，只走 Action 栏中有的方向。障碍是地图知识中的阻挡格，加上本次感知到的、blocked 为 true 的角色与 camera 所在格；目标格本身不算障碍；未知格视为可通行。
- 按步数求最短路径，不考虑各方向的耗时。在所有最短路径的第一步中，按 up、down、left、right 的顺序取第一个。
- 带上角色与 camera 找不到路径时，只用地形障碍再找一次；仍找不到就是没有路径。
- 被挡住的移动按内核规则失败并转向；下一次评估按新的观测重新规划。

### 巡逻

- 路线为空则失败。当前点为 route[index]，开局 index 为 0。循环模式的下一点是 index + 1，到末尾回到 0；往返模式到两端反向；只有一个点时停在该点。
- 已在当前点：该点 wait 大于 0 且尚未开始停留，则开始计时；停留未满则选 wait（进行中）；满了（或 wait 为 0）就前进到下一点，并在本次评估中继续处理。
- 不在当前点：有路径则走一步（进行中）；没有路径则跳过该点，前进到下一点。
- 一次评估最多处理路线点数那么多个点：期间到达过某个点而仍未选出动作，则选 wait（进行中），例如单点路线即原地驻守；所有点都不可达则失败。
- 被中断后再回到巡逻，从当时的 index 继续，重新停留。

### 模板

巡逻：`{"type": "patrol"}`

巡逻守卫（新建默认）：

```json
{"type": "selector", "children": [
	{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "chase"}]},
	{"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "move_to", "target": "last_enemy"}, {"type": "forget", "key": "last_enemy"}]},
	{"type": "patrol"}]}
```

定点守卫：与巡逻守卫相同，最后一项换成 `{"type": "sequence", "children": [{"type": "move_to", "target": "home"}, {"type": "wait", "ticks": 1}]}`。

逃跑者：`{"type": "selector", "children": [{"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "flee"}]}, {"type": "patrol"}]}`

## 范围与行为

### 做

- 阶段 1：P2、P3 的格式变化；route 与 behavior_tree 两种 kind；观测等级与协议 v2；版本升级、旧测试清理、本机旧项目清理；新建 `docs/behavior_tree.md` 写格式、校验与模板。
- 阶段 2：行为树的评估、寻路、记忆，接入内核与各宿主；`docs/behavior_tree.md` 补全执行规则。
- 阶段 3：行为树编辑面板、模板菜单、路线编辑与绘制、运行中查看行为树状态。

### 不做

- 交互规则（捕获、攻击、血量等）与规则切换：下一个任务。以后新增的动作可以直接用 act 节点调用。
- Python 仿真环境、事件驱动的节点（警报、被检测到等）、阵营之间的信息传递。
- 寻路使用 jump、按耗时加权的最短路径。
- 并行、重复、子树引用、自定义变量、随机等节点。
- 可视化连线图编辑、复制粘贴、拖放排序、运行中的单步与断点。

### 用户流程（全部阶段完成后）

1. **建树**：右键 behavior 创建 behaviorTree，默认是巡逻守卫；在 Inspector 中增删节点、改参数，或从模板菜单换成别的模板。
2. **设置角色**：选中角色，在「行为树」一栏选择这棵树，再把 Controller 切到行为树；在 vision 组设置观测等级；用「路线」工具在画布上依次点出路线点，在 Inspector 中设置每点的停留时间和路线模式。
3. **运行**：点运行，行为树角色按自己的时间轴自动行动：巡逻、发现敌人后追击、追丢后到最后看到的位置查看，再回到巡逻。选中某个行为树角色时，「运行」页签显示它当前进行中的节点和记忆。
4. **训练**：外部程序通过协议控制 formatInput 角色，按各角色的观测等级使用观测；行为树角色的动作出现在世界事件中。

## 实现与阶段

### 阶段 1：格式、观测等级与协议 v2

- NodeTypes：固定节点 behavior；behaviorTree 类型；character 的新属性与 Controller 选项。
- PropertySpec：route、behavior_tree 的解码、编码与检查（树的检查可以拆到 core/scene 的独立文件）；冻结与深复制和其他容器 kind 一致。
- SceneRules：REQUIRED_REFERENCE；route 与树中 cell 参数的网格范围。SceneOps.resize_grid 在越界时整次拒绝。
- 模板目录（core/scene）：四个模板，NodeTypes 用作默认值。
- SimulationObservation：按观测等级生成观测；blocked 使用内核的占位规则。SimulationProtocol：VERSION = 2。
- Inspector：新 kind 显示只读摘要（例如「12 个节点 · 在 Script 中编辑」「3 个路线点 · 在 Script 中编辑」）；其余新属性使用现有控件。
- 内核与宿主：behaviorTree 角色暂时原地等待并提示（P9）。
- 版本常量与拒绝消息、schema、WorkspacePreview 目录；旧测试清理（P14）。
- 文档：scene_format（固定结构、behaviorTree、新 kind、character 新属性、REQUIRED_REFERENCE、版本，删除改名历史）、sim_protocol（v2 与观测等级）、新的 behavior_tree.md（格式、校验、模板）、README、architecture、development、roadmap、fixture README、docs/README 导航。

### 阶段 2：行为树执行

- core/sim 中新增行为树运行模块：评估、复位、记忆、地图知识、寻路。只依赖 core，以观测、角色静态属性和自己的状态为输入。
- Simulation 在创建与 reset 时为行为树角色建立运行状态；请求阶段为它们生成观测（独立的事件游标）、评估并提交动作。
- 去掉阶段 1 的等待提示；命令行运行器和编辑器宿主不需要额外处理。
- 文档：behavior_tree.md 补全执行规则、感知与记忆、寻路、巡逻和模板的行为；scene_format、sim_protocol、architecture、development 同步。

### 阶段 3：编辑界面

- 新的 Inspector 控件编辑 behavior_tree：树形列表显示中文名称和参数摘要；添加子节点（按组合、装饰、条件、动作分组的菜单）、给选中节点套一层父节点、删除子树（根节点不能删）、上移下移、更换类型（组合与装饰之间互换时保留子节点，换成装饰节点要求最多一个子节点；有子节点的节点不能换成叶子；参数取新类型的默认值）；下方编辑选中节点的参数，整数使用严格输入；模板菜单整棵替换。每个操作都是对 root 的一次事务，一个撤销步骤。
- 新参数的默认值：max_distance 0，key last_enemy，target home，timeout 与 cooldown 的 ticks 10，wait 的 ticks 1，act 的 action wait。
- 路线：Inspector 的 route 控件列出各点（坐标、停留 tick、删除、上移、下移、清空）；CanvasTools 登记「路线」工具，选中角色时出现：点击格子在末尾添加路线点，拖动已有的点移动，Esc 取消拖动；画布为选中的角色画出带序号的路线点和连线，循环模式画出回到起点的连线；编辑与运行中都画。
- 「运行」页签：选中行为树角色时显示树名、当前进行中的节点路径（例如「选择 › 顺序 › 追击」）和记忆。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | sim-node 7、sim-project 7、sim-scene 6、sim-protocol 2，schema 同步；打开 v6 项目只显示「仅支持 sim-project 格式版本 7。」且不打开；v6 节点文本报 VERSION；没有迁移分支；F5 预览使用 `user://workspace_preview_v7` | project_storage、node_codec、project_manager、workspace_preview、scene_export、sim_protocol；代码审查 |
| AC1.2 | 旧测试按 P14 清理，当前行为的覆盖不减少；执行汇报列出删除和改写的用例；格式文档只描述当前格式 | 代码与文档审查 |
| AC1.3 | 固定分类 behavior 与 behaviorTree 按本计划登记：右键 behavior 创建，默认名称和树为巡逻守卫；不在画布绘制；导出 name、root；被角色引用时删除被拒绝并指出引用者 | scene_model、scene_layers、scene_export |
| AC1.4 | behavior_tree 按本计划校验：未知 type、缺少或多出字段、参数类型或范围错误、装饰节点多于一个子节点、cell 与 target 不匹配、超过 200 个节点或 16 层都被拒绝，诊断定位到完整路径和行号；任意合法的树按规范顺序保存并往返；cell 参数越出网格被拒绝，缩小网格时越界则整次拒绝 | scene_model、node_codec |
| AC1.5 | character 新属性的顺序、默认值、分组、标签与 sim 符合本计划；Controller 只有三个选项；Controller 为行为树而 behavior 为空时修改被拒绝（REQUIRED_REFERENCE），模型和历史不变；route 按本计划校验，越出网格被拒绝，缩小网格时越界则整次拒绝 | scene_model、node_codec、editor_state |
| AC1.6 | Inspector 中 Controller、观测、路线模式使用下拉列表，行为树使用引用选择；root 和 route 显示只读摘要；在 Script 中编辑二者，合法时应用，非法时诊断定位正确 | UI 套件 |
| AC1.7 | 三个观测等级的观测按本计划输出：seen.terrain 列出视野内的地形格及 kind、blocked；角色与 camera 带 blocked；只有 global 等级有 global 字段，内容完整；world.state 不变；observe 不前移游标 | sim_observation |
| AC1.8 | 协议 v2：hello.version 为 2；同样的场景和动作序列，消息记录逐字节相同；文档示例与实现一致；Python 示例客户端检查 v2 并能完成回合 | sim_protocol、sim_runner；汇报附手工运行记录 |
| AC1.9 | 行为树角色在阶段 1 中原地等待，编辑器 Output 与命令行 stderr 各提示一次 | simulation_ui、sim_runner |
| AC1.10 | 文档按阶段 1 的要点更新，链接有效 | 文档审查与链接检查 |
| AC1.11 | 编解码、存储、导出的回归数据包含覆盖每种节点类型的非默认行为树、非空路线和非默认观测等级；第二次保存字节稳定；新增或删除的套件同步 verify.sh；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |
| AC1.12 | AC1.11 通过后按 P13 清理本机：列出的目录已删除，引擎数据未动；汇报列出删除前的目录与结果；随后运行一次 F5，确认在 `user://workspace_preview_v7` 创建了 v7 项目 | 汇报中的目录清单；Claude Code 复查用户数据目录 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | 行为树运行模块在 core，只依赖 core；每次评估只读取 P8 所列输入；内核在请求阶段为行为树角色选出动作，同一时刻基于同一份状态，同一时刻的处理顺序不变；reset 后状态重建；同样的场景两次运行，事件记录相同 | 新的行为树套件；代码审查 |
| AC2.2 | 组合与装饰节点符合本计划：sequence 保持进度、失败时复位；selector 每次重新检查，并中断排在后面的进行中分支，被中断的节点复位而持久状态保留；invert、force_success、timeout、cooldown 正确；空的组合与装饰节点；根节点结束时再评估一次，仍无动作则 wait | 行为树套件 |
| AC2.3 | 每种条件与动作节点的成功、失败、进行中和选出的动作符合本计划，包括 target 的三种来源；patrol 的循环、往返、停留、跳过不可达点、单点驻守、中断后从原来的点继续；chase 的目标选择与平局；flee 的评分与平局；wait 的截止；act 的可用性检查与按结果返回 | 行为树套件 |
| AC2.4 | 寻路符合本计划：最短步数，平局按方向顺序；只走 Action 栏中的方向；未知格视为可通行；感知到的阻挡角色与 camera 作为障碍，没有路径时退回只按地形；目标格不算障碍 | 行为树套件 |
| AC2.5 | 观测等级生效：墙后的敌人只被 global 等级的角色追击；map 等级开局就能绕开视野外的墙，local 等级在看到墙之前按可通行规划、看到后改道；视野外打开的门只有 global 等级立即知道 | 行为树套件 |
| AC2.6 | 编辑器运行中，行为树角色按节奏自动行动，画布显示其移动；命令行和编辑器的外部协议中，行为树角色的动作出现在世界事件中，消息记录逐字节确定；阶段 1 的等待提示已移除 | UI 套件；sim_protocol、sim_runner |
| AC2.7 | behavior_tree.md 写全本计划的执行规则，外部程序可以据此复现；其他文档同步 | 文档审查；Claude Code 验收时用独立参考模型逐字节比对 |
| AC2.8 | 汇报给出 100 × 100 网格、9 个 Quota 为 5 的行为树角色（巡逻守卫、map 等级）加 1 个 formatInput 角色时，命令行运行器每 tick 的耗时与往返中位数；`./tools/verify.sh --native` 全部通过 | 汇报附测量与检查数 |

### 阶段 3

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC3.1 | 行为树编辑面板按本计划工作：树形列表显示全部节点和参数摘要；添加、套父节点、删除子树、上移下移、更换类型、修改参数都可用，各是一个撤销步骤；根节点不能删除；不允许的更换与非法输入被拒绝，显示恢复，模型和历史不变；运行期间只读 | native UI 真实输入 |
| AC3.2 | 模板菜单列出巡逻、巡逻守卫、定点守卫、逃跑者，选择后整棵树替换为该模板，一个撤销步骤 | UI 套件 |
| AC3.3 | 路线编辑按本计划工作：「路线」工具点击添加、拖动移动、Esc 取消；Inspector 修改停留、删除、上移下移、清空；各是一个撤销步骤；越界与非法输入被拒绝；画布画出带序号的路线点和连线，循环模式画回到起点的连线；角色隐藏时不画、工具禁用 | native 像素与真实输入 |
| AC3.4 | 运行中选中行为树角色时，「运行」页签显示树名、当前进行中的节点路径和记忆，画布显示其路线 | UI 套件 |
| AC3.5 | README 写明行为树、观测等级与路线的用法；development 同步；新增套件登记 verify.sh；`./tools/verify.sh --native` 全部通过 | 文档审查；汇报附检查数 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 1 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收，上一阶段验收通过后由用户下达下一阶段的执行指令。格式、协议字段、行为树规则或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`。执行汇报逐项对应 AC 编号。
- 风险：
  - 行为树规则是对外契约：评估、复位、寻路和平局的每个细节都要写进文档，并与实现一致。验收时用独立的参考模型逐字节比对。
  - 内核在请求阶段调用行为树，不能改变同一时刻的处理顺序；行为树不得读取观测以外的运行状态，否则外部无法复现。
  - seen.terrain 的格式改变会影响现有的协议测试、示例和消息记录，需要整体重新生成并核对。
  - 寻路每次决策做一次广度优先搜索，大网格、多个角色时需要实测耗时（AC2.8）。
  - 版本升级与旧测试清理牵动大量测试：只删除针对旧格式的用例，不能顺带减少对当前行为的覆盖。
  - 树形编辑面板是第一个编辑嵌套结构的 Inspector 控件，操作多，撤销步骤与选中状态容易出错，需要真实输入覆盖。
  - 版本升级后旧项目无法打开，本机旧项目按 P13 删除。删除不可恢复，必须在阶段 1 全部验证通过后进行，且只删 P13 范围内的目录。
