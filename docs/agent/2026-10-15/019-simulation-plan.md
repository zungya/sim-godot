# simulation：编辑器内仿真的内核、运行界面与交互规则

- 任务 ID：simulation
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-15 确认全部范围，含 D1–D11、默认处理 P1–P21 和两个阶段）
- 依据：用户 2026-10-15 对话中关于编辑器内仿真的需求与答复，逐条记录在「需求与决策」；[character 计划](014-character-plan.md)中已确认的行动模型（D2）；[后续规划](../../roadmap.md#编辑器内仿真与外部控制)
- Git 基线：400fa24e9cd7c3ce6f7be93ba2084a374128195f
- 下一接手者：用户向 Codex 下达阶段 1 执行指令后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 编辑器内仿真分三个阶段，求稳不求快：阶段 1 内核与运行界面（移动、directInput）；阶段 2 检测、事件与交互；阶段 3 外部接口。本计划覆盖阶段 1、2，阶段 3 在执行前另行讨论并单独立计划 |
| D2 | 动作在完成时生效：决策时只提交意图，耗时 c 的动作在 c 次行动机会之后落地；执行期间不再请求，也不能取消 |
| D3 | pick 拾取脚下格子里的物品，一次一个；destroy 摧毁面前一格的可摧毁对象，不区分阵营，同一格有多个目标时按 camera、物品、地形的顺序取一个，地形只摧毁那一格；朝被挡住的方向移动时角色不动，但会转向 |
| D4 | character 删除 destory 组（canBeDestoryed、QuotaCost、被摧毁 eventTrigger），角色不能被摧毁；以后再考虑自动战斗 |
| D5 | jump 通过 Action 栏中可选的 jump 动作使用：站在 S 上时可用，移到 E，耗时取该 jump 的 QuotaCost，E 被占时失败 |
| D6 | 检测按进入 / 离开触发：camera 的「检测到敌人」改为「敌人进入时」和「敌人离开时」两个 eventTrigger；每个检测源对每个角色分别判断，离开后再进入才会再次触发进入事件 |
| D7 | 每次角色动作结算后都要判断检测，不能只在整数 tick 判断，避免一个 tick 内走多格的角色越过检测区 |
| D8 | agent 能看到的信息在阶段 3 实现：开始时给完整初始场景；之后每次请求只给该角色视野内的动态信息、自身状态、当前可用动作，以及上次决策以来与它有关的事件。信息输出按角色独立，尽量做成独立模块，方便以后按角色通过接口获取；具体格式在阶段 3 之前讨论。警报箱等 signal 传递以后再做 |
| D9 | 奖励和胜负事件都由外部程序决定，外部程序发来结束指令时回合结束（阶段 3）。编辑器内用运行、暂停、结束按钮控制 |
| D10 | 运行、暂停、结束使用 Inspector 上方、窗口右上角现有的三个按钮；运行前必须校验 |
| D11 | directInput 在轮到该角色时弹出界面，每次只输入一个动作 |

### 默认处理（用户已随计划一并确认）

| ID | 处理 |
| --- | --- |
| P1 | semantic 下的 detection 也改为「敌人进入时」「敌人离开时」两个 eventTrigger，与 camera 一致 |
| P2 | 失败的动作照样消耗耗时，失败原因记入该角色自己的事件记录 |
| P3 | 四个方向的移动和 wait 始终可选：被挡住或越出网格时不移动、只转向，算作失败。pick、destroy、jump 只在有目标时可选：脚下有可拾取的物品、面前一格有可摧毁的对象、站在某个 jump 的 S 上 |
| P4 | destroy 和 jump 在决策时确定目标和耗时：destroy 用目标的 destroy_quota_cost，jump 用所站 jump 的 quota_cost。完成时目标已不存在或 E 被占，动作失败。脚下有多个可拾取的物品、同一个 S 上有多个 jump 时，取文档顺序中的第一个 |
| P5 | 同一时刻的处理顺序：①整数时刻先切换 camera 帧，随后更新检测；②整数时刻触发到期的 timer；③结算在这一刻完成的动作，按 Priority 从小到大，每结算一个就更新一次检测；④向这一刻到期的角色请求动作，它们都基于同一份状态决策。先切帧再结算动作，是为了避免已经结束的帧在交界时刻误报进入和离开 |
| P6 | 检测、拾取、摧毁引起的 eventTrigger 在触发的当下立即执行。同一次检测更新中，多个检测源按文档顺序处理，同一检测源的多个角色按 Priority 顺序处理 |
| P7 | camera 的检测帧从第 0 tick 开始循环播放；被摧毁的 camera 不再检测，也不再发出离开事件。运行开始时（第 0 tick）已在检测范围内的敌人触发一次进入事件 |
| P8 | 敌人指阵营不同的角色 |
| P9 | passEvent 打开的门一直开着，之后不占位、不挡视线；被摧毁的地形格、camera、物品从运行状态中移除；被拾取的物品记在拾取者身上 |
| P10 | noticeCli 的文字输出到编辑器的 Output，带当时的 tick；命令行运行属于阶段 3 |
| P11 | patrolNpc、formatInput、Algorithm 在阶段 1、2 中都原地等待，运行开始时在 Output 提示 |
| P12 | 运行前的校验与导出一致：有打开且未损坏的地图，草稿全部应用成功，场景没有错误。不通过时不运行，并在状态栏和 Output 说明原因。运行从当前内存中的场景开始，包括未保存的修改 |
| P13 | 运行期间禁止修改场景的操作，包括编辑、撤销 / 重做、增删节点、应用草稿、调整网格、增删地图；保存和导出仍可用。Inspector 和场景树只读，显示初始值。切换地图或关闭项目时先停止运行。结束后丢弃运行状态，场景、历史和文件都不变 |
| P14 | 没有待输入的动作时，按每秒 4 tick 的固定节奏推进；暂停时不推进，也不接受输入。本计划不做单步和调速 |
| P15 | directInput 面板是右侧停靠栏（Inspector、Node 所在处）新增的「运行」页签：运行开始时出现并切到前台，结束后消失，回到原来的页签。运行期间可以切回 Inspector 查看只读属性；轮到 directInput 角色输入时自动切回「运行」页签。页签上方显示运行时间和状态（运行中、已暂停、等待某个角色输入），下方显示当前角色的名称、阵营、Quota、携带的物品、上一个动作的结果，以及可选动作的按钮（含耗时）。轮到的角色在画布上自动选中并高亮，画布显示它的视野。同一时刻有多个 directInput 角色时按 Priority 依次询问。不提供键盘快捷键 |
| P16 | 时间用精确的有理数表示，不用浮点；仿真不含随机性，同样的动作序列总是得到同样的结果 |
| P17 | 仿真内核放在 core，不依赖界面；输入是 SceneExport.encode 的结果，与外部读取方一致；不读取也不修改 SceneDocument。每个角色有自己的事件记录（自己动作的结果、拾取到的物品等），供「运行」页签和阶段 3 的信息输出使用 |
| P18 | Action 栏的固定顺序为 up、down、left、right、wait、pick、destroy、jump。jump 与 destroy 一样没有自己的 Quota，显示「由 jump 决定」 |
| P19 | 删属性和改名是不兼容变更：升为 sim-node 6、sim-project 6、sim-scene 5，F5 预览改用 `user://workspace_preview_v6`。沿用之前的要求，阶段 1 全部验证通过后删除本机的 `workspace_preview_v5` 和届时存在的测试残留，范围限于 Godot 用户数据目录，不动 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 等引擎数据 |
| P20 | 画布显隐仍按编辑器的设置，只影响显示，不影响仿真 |
| P21 | 逐阶段验收 |

## 范围与行为

### 做

- 格式：character 删除 destory 组；camera、detection 的检测引用改为进入、离开两个；Action 栏增加 jump；版本升级。
- 阶段 1：仿真内核（时间轴调度、动作完成时生效、移动、占位、转向、视野）；运行、暂停、结束；运行前校验；运行期间锁定编辑；画布显示运行状态；右侧停靠栏的「运行」页签（directInput 输入）；其他控制方式原地等待。
- 阶段 2：camera 帧循环、检测进入与离开、eventTrigger、开门、noticeCli 输出、timer、pick、destroy（含单格地形）、jump；画布显示当前检测帧、开门和移除的对象；Output 记录事件。
- 把仿真规则写进 scene_format.md，外部程序可以据此复现。

### 不做

- 阶段 3 的全部内容：formatInput 端口协议、按角色的信息输出格式、外部的开始 / 重置 / 结束指令、命令行批量运行。
- patrolNpc 的巡逻路线、Algorithm、自动战斗、角色被摧毁、警报箱等新的信号目标、胜负条件和奖励。
- 单步、调速、回放、仿真中途保存。
- Mask 和 area 的运行语义。

### 用户流程

1. **开始运行**：点窗口右上角的运行按钮（或 Run 菜单）。校验不通过时状态栏和 Output 说明原因，不进入运行；通过后进入运行，编辑功能锁定，状态栏显示当前时间和等待的内容。
2. **操作角色**：运行开始时，右侧停靠栏出现「运行」页签。轮到 directInput 角色时，它被自动选中并高亮，画布显示其视野；「运行」页签切到前台，列出它能做的动作和耗时，点一个按钮提交。上一个动作被挡住时，页签显示失败原因。
3. **观察**：其他角色按自己的时间轴行动（阶段 1、2 中非 directInput 的角色原地等待）；阶段 2 起，camera 的检测帧循环变化，检测到敌人进入或离开时执行对应的 eventTrigger，门打开、物品被拾取、对象被摧毁都在画布和 Output 上体现，noticeCli 的文字出现在 Output。
4. **暂停与结束**：暂停后时间不推进，动作按钮不可用；再点运行继续。点结束丢弃运行状态，「运行」页签消失，画布回到编辑时的场景，场景、历史和文件都没有变化。

## 实现与阶段

### 阶段 1：格式变化、仿真内核与运行界面

#### 格式变化

| 类型 | 变化 |
| --- | --- |
| character | 删除 can_be_destroyed、destroy_quota_cost、destroy_event_trigger 及 destory 组 |
| camera | detect_event_trigger 改为 enemy_enter_event_trigger（标签「敌人进入时 eventTrigger」）和 enemy_exit_event_trigger（标签「敌人离开时 eventTrigger」），都是 node_ref → eventTrigger，默认空，sim=true，分组 detectionAction |
| detection | 同 camera（P1），两个引用位于原 detect_event_trigger 的位置 |
| action_list | 允许的名称增加 jump；jump 只含 name，耗时由所站的 jump 决定；固定顺序见 P18 |
| 版本 | sim-node 6、sim-project 6、sim-scene 5；schema 同步；F5 预览目录 `user://workspace_preview_v6` |

#### 仿真规则（写入 scene_format.md）

- 时间以 tick 为单位。Quota 为 q 的角色在第 k 个 tick 的 k、k + 1/q … k + (q − 1)/q 时刻各有一次行动机会，从第 0 tick 开始。
- 每次机会向角色的控制方式请求一个动作，动作必须在它的 Action 栏内且当前可选（P3）。耗时为 c 的动作在决策后第 c 次机会的时刻完成并生效，这一刻也是该角色下一次请求的时刻：先结算，再请求。
- up、down、left、right：完成时角色朝向改为该方向；目标格在网格内且不与占位冲突时移入，否则不动，记为失败（越界或被某对象挡住）。占位冲突与编辑器规则相同：两个对象都 independent_occupy=true 且 Layer 有交集（已加载的地形格、camera、character；打开的门不再占位）。
- wait：不做任何事。失败的动作照样消耗耗时（P2）。
- 同一时刻的处理顺序见 P5。同一时刻完成的动作按 Priority 从小到大依次结算，后结算的动作看到的是先结算之后的状态。例如两个角色同时进入同一格，Priority 小的成功；两个角色互换位置时都失败；跟随前一个角色移动能否成功，取决于两者的 Priority。
- 视野使用 character 任务定义的规则，按运行状态计算。

#### 仿真内核

- 放在 core（例如 `editor/core/sim/`），不依赖 state 或 UI。输入是 SceneExport.encode 的结果；运行状态是独立的数据，不读取也不修改 SceneDocument。
- 内核按上述规则推进，到需要动作的时刻停下，交出待决策的角色列表；收到动作后继续。它不关心动作来自界面还是外部程序，阶段 3 可以直接接上。
- 每个角色保存自己的事件记录（P17）。
- CharacterVision 改为接受纯数值参数，编辑器预览和仿真共用同一实现；占位判断与编辑器使用同一规则。

#### 运行与界面

- 窗口右上角的运行、暂停、结束按钮和 Run 菜单的运行、暂停、结束菜单项触发同一组动作；按钮的可用状态随运行状态变化，提示文字改为实际功能。
- 运行前按 P12 校验。运行期间按 P13 锁定编辑：界面禁用相应操作，EditorContext 也拒绝运行期间的修改作为兜底。
- 画布显示运行状态中的角色位置和朝向，以及选中角色按运行状态计算的视野；只保留选择工具和平移、缩放。
- 状态栏显示运行时间（tick 加分数）以及正在等待哪个角色输入。
- 「运行」页签按 P15 实现，作为 InspectorDock 的一页，使用静态场景模板。阶段 1 中 pick、destroy、jump 按钮显示但禁用，提示「阶段 2 实现」。
- 没有待输入时按 P14 的节奏推进；patrolNpc、formatInput、Algorithm 原地等待并在运行开始时提示（P11）。

### 阶段 2：检测、事件与交互

#### 检测

- camera 的当前检测帧：从第 0 tick 开始依次播放各帧，每帧持续其 ticks，最后一帧之后回到第 0 帧，在整数时刻切换。被摧毁的 camera 不再检测。
- detection 的检测范围是它的 cells。
- 每次检测更新时，对每个检测源和每个敌方角色（P8）判断角色位置是否在检测范围内，并与上一次的结果比较：新进入的执行 enemy_enter_event_trigger，新离开的执行 enemy_exit_event_trigger；引用为空时不执行。
- 检测更新的时机：每结算一个动作之后、整数时刻切帧之后，以及运行开始时（P5、P7）。处理顺序见 P6。

#### 事件与 timer

- eventTrigger 按 events 顺序执行。passEvent 把所有 pass_event 指向它的地形格设为打开（independent_occupy=false），立即影响占位和视野。signalEvent 按 signals 顺序处理，目标是 noticeCli 时把文字输出到 Output，格式如「[tick 12] 警报 → noticeCli：发现敌人」。
- timer 在第 interval、2×interval… 个 tick 执行 events。同一时刻有多个 timer 时按文档顺序。

#### 交互动作

- pick：脚下格子里有 can_be_picked=true 且未被拾取、未被摧毁的物品时可选，耗时取 Action 栏。完成时物品仍在，则从地图移除、记在角色身上，并执行物品的 pickup_event_trigger；否则失败。
- destroy：面前一格（按决策时的朝向）有可摧毁的目标时可选。目标按 camera、物品、地形格的顺序取第一个 can_be_destroyed=true 且仍然存在的对象，地形必须已加载种类；耗时取目标的 destroy_quota_cost。完成时目标仍在，则移除（地形只移除那一格）并执行它的 destroy_event_trigger；否则失败。
- jump：站在某个 jump 的 S 上时可选，耗时取该 jump 的 quota_cost。完成时 E 不与占位冲突，则移到 E，朝向不变；否则失败。

#### 画布与输出

- 运行期间画出每个未被摧毁的 camera 的当前检测帧；打开的门以明显不同的样式显示；被拾取或被摧毁的对象、被摧毁的地形格不再显示。
- Output 按时间记录检测进入和离开、执行的 eventTrigger、开门、拾取、摧毁、jump 和 noticeCli 的文字。
- 「运行」页签中的 pick、destroy、jump 按钮按 P3 启用或禁用；页签显示携带的物品，以及上一个动作的结果。

### 模块要点

- NodeTypes / PropertySpec：character 删除 destory 组；camera、detection 的两个进入 / 离开引用；action_list 增加 jump；版本常量与拒绝消息；WorkspacePreview 目录。
- core：新的仿真内核（运行状态、调度、规则、每个角色的事件记录）；CharacterVision 接受纯数值；占位规则在编辑器和仿真之间共用。
- state：运行状态与 EditorActions 中的运行、暂停、结束动作；运行期间的编辑锁定；按节奏推进；等待输入时与「运行」页签交换动作。
- UI：菜单栏按钮与 Run 菜单；InspectorDock 中的「运行」页签；MapScene 在运行期间按运行状态绘制；Inspector、场景树只读；状态栏显示运行信息；Output 记录事件（阶段 2）。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | character 不再有 destory 组；camera、detection 的检测引用为敌人进入时、敌人离开时两个 eventTrigger；Action 栏可以加入 jump，显示「由 jump 决定」，固定顺序符合 P18；sim-node 6、sim-project 6、sim-scene 5，schema 同步；打开 v5 项目只显示一条版本不受支持的消息；F5 预览使用 `user://workspace_preview_v6` | scene_model、node_codec、project_storage、project_manager、scene_export；文档审查 |
| AC1.2 | 仿真内核只依赖 core，以 SceneExport.encode 的结果为输入，运行前后 SceneDocument、历史与磁盘文件不变；时间是精确的；同样的场景和动作序列多次运行，得到相同的状态和事件记录 | 新的内核套件；代码审查 |
| AC1.3 | 调度符合规则：Quota 1–5 的角色在正确的时刻得到请求；耗时 c 的动作在第 c 次机会时完成，期间不再请求；同一时刻完成的动作按 Priority 依次结算；同一时刻的决策基于同一份状态 | 内核套件，覆盖多个角色、多种 Quota 与耗时的时间线 |
| AC1.4 | 移动与转向符合规则：被墙、未开的门、其他角色挡住或越出网格时不移动但转向，记为失败并消耗耗时；可以与物品、camera、地面同格；两个角色抢同一格、互换位置、跟随移动的结果符合 Priority 规则 | 内核套件 |
| AC1.5 | 运行期间，选中角色的视野按运行状态计算并显示，结果与 character 的视野规则一致 | 内核与界面套件 |
| AC1.6 | 右上角的运行、暂停、结束按钮与 Run 菜单项触发同一组动作，可用状态随运行状态变化；校验不通过时不进入运行，状态栏与 Output 说明原因；暂停时不推进且动作按钮不可用；结束后画布回到编辑时的场景 | 界面套件；native 真实点击 |
| AC1.7 | 运行期间所有修改场景的操作被禁用，即使从其他途径调用也被拒绝；保存和导出可用；切换地图或关闭项目时先停止运行 | editor_state 与界面套件 |
| AC1.8 | 运行开始时右侧停靠栏出现「运行」页签并切到前台，结束后消失并回到原来的页签；轮到 directInput 角色时仿真停下，角色被选中并高亮，即使用户切到了 Inspector，「运行」页签也会切回前台，显示 P15 所列信息和动作按钮；点击按钮提交一个动作；阶段 1 中 pick、destroy、jump 按钮禁用；同一时刻多个 directInput 角色按 Priority 依次询问 | 界面套件；native 真实点击 |
| AC1.9 | 非 directInput 的角色在每次机会原地等待，不请求界面输入；运行开始时 Output 有提示；没有待输入时按每秒 4 tick 推进，状态栏和「运行」页签的时间随之更新 | 界面套件 |
| AC1.10 | scene_format.md 写明阶段 1 的仿真规则；README 说明运行方式；architecture、development 说明内核、运行状态与「运行」页签的模块边界 | 文档审查与链接检查 |
| AC1.11 | 新增套件同步 verify.sh 的 headless 与 native；回归数据包含新的触发引用与 jump 动作；第二次保存字节稳定；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |
| AC1.12 | AC1.11 通过后按 P19 清理：列出的目录已删除，引擎数据未动；执行汇报列出删除前的目录与结果；随后运行一次 F5，确认在 `user://workspace_preview_v6` 创建了 v6 项目 | 汇报中的目录清单；Claude Code 复查用户数据目录 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | camera 的检测帧从第 0 tick 开始循环，在整数时刻切换；运行期间画布显示每个未被摧毁的 camera 的当前帧 | 内核套件；native 像素检查 |
| AC2.2 | 敌方角色进入、离开 camera 或 detection 的检测范围时，分别执行进入、离开的 eventTrigger；同阵营角色不触发；离开后再进入才会再次触发；Quota 为 5 的角色一个 tick 内穿过一格宽的检测区，进入和离开都会触发；运行开始时已在范围内的敌人触发进入；被摧毁的 camera 不再触发；多个触发的执行顺序符合 P6 | 内核套件 |
| AC2.3 | eventTrigger 按顺序执行；passEvent 打开对应的门，之后可以通行、不挡视线，画布显示为打开；signalEvent 的文字按 signals 顺序出现在 Output，带 tick 和名称 | 内核与界面套件 |
| AC2.4 | timer 在 interval 的整数倍 tick 执行 events；与切帧、动作结算的先后符合 P5 | 内核套件 |
| AC2.5 | pick、destroy、jump 按本计划的条件可选或禁用，耗时来源正确；完成时按规则生效或失败；被拾取、被摧毁的对象和被摧毁的地形格从运行状态和画布中消失，并执行对应的 eventTrigger | 内核与界面套件 |
| AC2.6 | Output 按时间记录本计划列出的事件；「运行」页签显示携带的物品和上一个动作的结果 | 界面套件 |
| AC2.7 | scene_format.md 写明检测、事件、timer 与交互动作的规则，外部程序可以据此复现；架构与开发文档同步；`./tools/verify.sh --native` 全部通过 | 文档审查；汇报附检查数 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 1 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收：阶段 1 验收通过后，由用户下达阶段 2 执行指令。阶段 3 另行讨论并立计划。范围、格式契约或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`。执行汇报逐项对应 AC 编号。
- 风险：
  - 这是第一个随时间运行的功能：节奏推进、等待输入、暂停与结束之间的状态切换容易出错，需要用真实输入覆盖各种顺序。
  - 运行期间的编辑锁定涉及菜单、快捷键、Inspector、场景树、Script 和画布工具，任何遗漏都可能改动场景；需要逐项验证并保留 EditorContext 的兜底拒绝。
  - 同一时刻的处理顺序决定结果，是对外契约的一部分；必须写进格式文档，并用时间线测试固定下来。
  - 版本升级后旧项目无法打开，本机旧项目按 P19 删除。删除不可恢复，必须在阶段 1 全部验证通过后进行，且只删 P19 范围内的目录。
