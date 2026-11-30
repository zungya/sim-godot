# 架构与目录

[返回 README](../README.md) · [开发与验证](development.md) · [场景格式](scene_format.md) · [后续规划](roadmap.md)

## 模块与依赖

```text
editor/
├── application.gd/.tscn           项目导航、关闭 / 退出 / 重新读取确认
├── workspace.gd/.tscn             组装根、对话框、动作注册、视图信号转接
├── core/
│   ├── scene/                    类型、不可变节点、文档、事务、规则、文本、导出
│   ├── project/                  清单、节点文件、资产导入、安全路径与指纹
│   ├── cells/                    格子目标、范围 / 形状、占位、角色视野与几何
│   ├── sim/                      独立运行世界、观测投影、协议状态机与 TCP 收发
│   ├── analysis/                 分析输入编解码、PD 规则、静态 / 动态搜索、内核复核与指标
│   ├── terrain/                  地形预设
│   ├── map/                      底图解码与校准计算
│   ├── settings/                 本机设置登记、表单校验与 user://settings.cfg
│   └── process/                  非阻塞管道的子进程与 SIGTERM 停止
├── state/                        编辑器上下文、会话、历史、草稿、诊断、纹理、动作
├── controllers/                  ProjectController、ScriptController、SimulationController、GatewayController、AnalysisController
└── ui/
    ├── canvas/                   MapView、MapScene、MapRuler
    │   └── tools/                CanvasTool、登记表及格子选区 / 测量 / 偏移工具
    ├── components/               属性行、属性分组、页签、颜色与掩码控件
    ├── panels/                   Inspector、树、文件、日志、校验、工具栏等面板
    ├── workspace/                常驻中心、地图页签、新建与校准窗口
    ├── terrain/                  种类库与预设卡片
    ├── scene/                    NodeScriptPanel
    ├── project/                  项目管理页
    ├── settings/                 设置窗口与按登记生成的设置行
    └── docks/                    左侧、Inspector 与 BottomDock
```

core 只依赖 core 和 Godot 非 UI API；state 依赖 core，不引用 Control，EditorActions 的文本焦点判断是唯一例外。controller 依赖 state / core，只使用 setup 显式传入面板的公共接口。UI 绑定状态、显示数据并发出意图，面板之间不互相查找。Workspace 连接模块，Application 管理导航。静态布局保存在相邻 `.tscn`，跨模块不访问私有成员。

阅读顺序：先看 [application.tscn](../editor/application.tscn)、[workspace.tscn](../editor/workspace.tscn) 和 [viewport_workspace.tscn](../editor/ui/workspace/viewport_workspace.tscn)，再看 [EditorContext](../editor/state/editor_context.gd)、[SceneTransaction](../editor/core/scene/scene_transaction.gd)、两个 controller，最后按功能阅读面板与工具。

## 静态路径分析核心

[SceneAnalysis](../editor/core/analysis/analysis.gd) 的 `analyse(document, options, rules)` 和 `custom_route(document, options, rules)` 只读有效 SceneDocument，返回结果或带字段路径的 Diagnostic。它不持有编辑器状态，不写模型、历史、项目或导出。分析表单、地图会话和画布通过这些公共 API 调用核心。

[AnalysisRules](../editor/core/analysis/rules.gd) 登记可信规则模块：id、中文 label、适用节点类型、dynamic 标记和事件钩子。经过、从区外进入和破坏分别由 `types/` 模块声明；节点规则覆盖同种类的分类规则。terrain 目标用 `kind:wall_preset` / `entrance_preset` / `ground_preset` / `floor_preset` 或 `node:稳定ID`，area、detection、object 用 `all` 或节点目标。规则行字段为 `node_type`、`target`、`type`、`pd`，核心只读调用者提供的规则；编辑器将规则作为每图分析输入保存于项目清单。

[AnalysisRequest](../editor/core/analysis/request.gd) 校验参数和规则。`options` 包含可选的 `intruder`、`start`、`risk_cost`、`response_time`、`waypoints`，以及必填 `goal`；格坐标使用 Vector2i，响应时间以整数 tick 表示。只有一名红方时可省略入侵者，起点默认其位置。

[AnalysisGraph](../editor/core/analysis/graph.gd) 复用占位 Layer 口径，状态为格子、朝向和朝向目标的破坏进度，展开转向、按内核顺序破坏及进入格子的独立边。当前格的 jump 终点就是被破开格时，也可在破开后直接跳入；障碍按跳跃发生时的状态判断。时间用每 tick 60 整数单位，保持 Quota 1–5 的精确分数。它忽略其他角色，不模拟摄像头帧、行为树和逻辑开关门。[AnalysisSearch](../editor/core/analysis/search.gd) 用反向最短时间作 A* 启发，分别求加权、最快、最隐蔽和最低 PI；最低 PI 使用风险最低前缀与响应时间范围内的最快后缀。搜索口径要求开始破开一格后继续破坏至清空，并在下一步走入或跳入该格；不搜索先离开、以后再回来进入已破开格子的走法，也不把整张图的已破坏集合加入搜索状态，避免状态数随可破开格数指数增长。自定义路线仍在各段之间保留真实破坏结果。

搜索将每次事件的 `-ln(1-pd)` 四舍五入为 `10^-9` 的整数风险单位，再用整数累加；加权代价从累计风险与整数时间总量重新计算，不逐边累加浮点代价。同搜索风险代价优先取到达更早者。折中（内部标识 selected）始终同时比较时间与风险：`tick + risk_cost × 风险`，相同时取 tick 更少者。risk_cost 默认 10，必须大于 0、不超过 100000，可带小数；实现按 `风险 + (1 / risk_cost) × tick` 归一化，默认 tick 系数与原来的 0.1 逐位相同。极小的合法正数会使倒数与整数时间相乘溢出时，改用等价的未归一化表达式；不限制或夹取输入。最快、最隐蔽、最脆弱不使用风险代价。指标中的 PD / PI 和事件 pd 仍用原始概率计算。

[AnalysisPath](../editor/core/analysis/path.gd) 执行动作序列，记录来源、规则、格子与事件时刻，输出 `time`（整数单位）、`ticks`、`steps`、`destructions`、`pd`、`pi`、`cdp`（事件数组索引或 null）、`events`、`actions` 和 `cells`。PD=1 只在搜索代价中裁至 `1-1e-9`，显示指标保留真实值；响应时间与剩余时间相等不计及时。相同动作序列合并 `labels`（selected / fastest / stealthiest / weakest / custom）。自定义路线逐段走最快路径并保留已破坏对象，失败诊断定位到 `segments[i]`；友方 detection 在 `ignored_rules` 中列出。

## Analyse 编排与设置持久化

DocumentSession.analysis 持有 AnalysisState：参数、规则、四类搜索结果、自定义结果 / 错误、选择行、时间上限、搜索强度、预演缓存、任务进度与过期状态。这些状态不进入 SceneDocument、view 或 history；仅输入经 AnalysisSettings 编解码为 SceneSnapshot.analysis，随 ProjectStorage 写入每张地图的清单条目。DocumentSession.saved_analysis 保存上次已存输入，is_dirty 比较当前输入；分析设置更新通过 documents_changed 同步修改标记。结果、缓存、进度和选择行不保存，也不影响修改标记。派生的合并行缓存只复制行与标签，动作和事件仍引用核心结果，画布每帧不深复制路径。文档编辑 / 撤销 / 替换在曾有成功结果时标记过期，未有结果时提示开始分析；该历史标记只在会话内。过期表格整体灰显并标注“已过期”，仍可选择查看数值和事件，selected_path 继续拒绝断点；新结果恢复常规呈现。切图保留各自状态，关闭项目释放会话。

AnalysisController 经 setup(context, panel) 协调校验和任务。当前地图存在未应用 Script 草稿时拒绝求解，不调用 apply_drafts。每次任务在主线程先用 SceneDocument.overlay({}, []) 复制节点表，共享已冻结节点；后续编辑替换原文档的节点，不改变工作快照。主任务传空 waypoints，自定义路线独立走 custom_only 任务；静态和动态主分析、自定义路线全部交给控制器层 AnalysisWorker 的专用 Thread。SceneAnalysis 的两个同步入口也用 create_task(...).run() 驱动同一任务；静态任务使用唯一的 AnalysisCooperativeSearch 搜索流程，并保留取消检查。AnalysisSearch 只保留共用堆、不可达常量和路径重建工具。动态自定义失败仅生成自定义错误行，自动结果保留。

AnalysisTask 的计算字段由单一驱动线程独占；phase、progress、repair_round、自动时间上限、done、result 由 Mutex 下的一次发布产生不可变状态字典。AnalysisController 每帧只调用一次 worker.poll() 读取状态，在主线程更新会话与界面、串接下一任务和发布最终结果。两次读取间的短阶段随快照提供摘要，状态标为「已过」，不会把短预演误当成尚未发生。核心没有 Node、场景树或 Engine.get_process_frames() 调用；后者只用于主线程 Controller 的每帧一次约束。

AnalysisTask 的 _work 只编排准备、预演、搜索域、代价表、候选、自定义路线和收尾阶段；阶段名、让出与发布顺序不因函数拆分改变。AnalysisObjective.key 与静态候选共用 coefficients()，包括极小风险代价的归一化分支。

AnalysisWorker 每次任务持有一个专用 Thread，大预算循环调用 step()。线程启动失败时发布带「无法启动分析线程」诊断的终态，主线程照常收尾并解锁界面；未启动的线程不进入 join 列表。取消只设置线程安全标记，原驱动在线程内的 checkpoint 退出；被取消任务进入退役列表，主线程在结束后 wait_to_finish()，丢弃结果。立即重启可先创建待启动任务，等退役线程结束才启动，始终最多一个分析线程在运行。主线程立即更新取消提示与清空结果，不等待普通取消。关闭项目和 _exit_tree 时取消并等待所有退役任务；大块工作缓冲由工作线程在退出前释放。原 step() / cancel() 接口仍供按步测试和命令行测量，request_cancel() 不从主线程恢复协程。编辑 / 撤销 / 重做 / 文档替换、切图、重载 / 关闭项目、开始仿真均取消；切换 2D / Script 不取消。

AnalysisState.cache 按地图持有 AnalysisTimelineCache，lookup / store / clear 由 Mutex 保护；预演记录建好后只读，工作快照与原图共享冻结节点身份。地图变更 / 重载清除；概率、风险代价和响应时间变化保留缓存，核心再核对身份及覆盖时限。重新读取和外部干净重载都创建新 AnalysisState，由磁盘清单恢复输入，不再复用同项目的内存状态；进行中的旧任务照旧取消并报告原因。有未保存分析设置时沿用外部冲突处理，不自动重载。任务进度通过 analysis_progress_changed 更新状态区，普通 analysis_changed 更新表单与画布，避免每帧重建输入。AnalysisTask.repair_round 公开当前修正轮次，基础 / 修正搜索的 phase 字符串继续保留原格式。

AnalysisPanel 与 AnalysisRuleRow 的布局分别在相邻 .tscn；规则节点类型、种类和目标从 AnalysisRules 生成，面板只读取状态并发出意图。InspectorDock 的静态分析页沿用运行页的启用与页签恢复方式。三个 analysis_* CanvasTool 登记为 toolbar=false，经 context 信号发出起点、终点和路线意图，不修改模型或历史。MapScene 的 analysis_geometry 从会话和手势派生几何，绘制起终点、路线、破坏、动态 PD 与 CDP，以及按格累计时长的等待标记；退出 Analyse 或运行时隐藏分析叠加；结果过期时仅隐藏路径、破坏、PD 与 CDP，起终点和路线点继续显示并参与命中。Analyse 默认画布提示为只读说明，AnalysisTool 激活时使用工具自己的提示，退出后恢复编辑提示；画布始终常驻。

分析表单以最后呈现的文本区分实际编辑，只提交与该文本不同的字段，并从当前会话规范化；commit_pending_requested 提交原地图，未编辑的旧显示值不回写状态；会话切换前阻断控件的 focus_exited，再释放焦点，移除规则行同样先清除绑定，避免旧行提交到新地图。路线修改在写入前统一检查 Script 草稿，空路线清除自定义结果，未选终点只保留输入。切换规则类型按登记顺序选择该类型未占用的组合；new_rule 的 include_dynamic=true 与 entries / node_types 的对应选项生成完整表单。运行时表单与分析画布工具锁定，取消按钮在滚动区外常驻。结果表默认七列可见，折中短标签为「折」，紧凑标签与数值另有完整 tooltip 和事件明细。参数区只提供风险代价，随输入显示 PD 折合 tick 的例子；完成状态按实际成功类别报告路线条数与相同类别，自定义路线不计入四类自动结果。

## Analyse 只读模式、时间链与断点

EditorActions 的 Action.edits_scene 在登记处标记编辑动作，scene_read_only 根据 Analyse 模式统一禁用菜单、快捷键和按钮；context.can_edit 同时守住事务 / 草稿应用 / 创建等模型入口，分析参数表单只检查仿真与任务运行锁。MapView 在 Analyse 仅接受 AnalysisTool 手势和相机导航，进入时取消旧手势与放置，普通选取也不改变模型选择。网格开关使用临时 analysis_grid，不走 SceneOps；退出模式恢复模型的显隐值。本机运行设置的锁定仍只取决于仿真。

SceneDock 在 left_dock.tscn 静态包含 AnalysisTimelinePanel，Analyse 中仅启用时间链；InspectorDock 仅启用分析页。Workspace 保存两侧原来的 Control 引用，离开后恢复原页，避免页索引随启用集合变化；所有面板与画布常驻。进入前先提交未完成的表单输入，再施加只读锁。analysis_mode_changed 只同步模式的控件可编辑状态；时间链发出 seek_requested / steps_requested，由 AnalysisController 校验断点范围并更新状态，analysis_breakpoint_changed 只更新游标与画布，不重建分析输入。

AnalysisPlayback 从成功路线生成按时刻排列的关键条目，连续等待合并，并可加入每个动作完成时刻。动态路线携带 trace 数组，来自 AnalysisKernelReview 的真实 AnalysisTimeline 帧：原守卫 / 摄像头记录外，补记入侵者位置 / 朝向、对象在场集合、显示格子、门的开关与实际破坏事件；相同格集合复用只读字典。预演不记录这份显示数据，differs 的原判定不变。成功结果只附带实际被选中的复核轨迹；失败候选不进入时间链。

AnalysisState 的 cursor_time（内核时间单位）、breakpoint_entry、show_steps 只放内存，不进入 AnalysisSettings、项目清单、历史或修改标记。切换所选路线、开始新分析或结果过期时清除断点。AnalysisPlayback.sample 用二分查找取不晚于断点的最后一帧，不推进内核，也不插值动作；静态路线从已完成动作推导入侵者与破坏状态。MapScene 按所选行身份与时间缓存显示投影，使用真实守卫视野、摄像头帧、开门样式及剩余地形；已走 / 未走路线分色，黄色圈标示入侵者。静态断点不显示模拟守卫和摄像头帧。模型、选择与视图相机保持独立。

## 启发式动态分析核心（阶段 4a）

动态种类 `vision_enter` / `camera_enter` 由 AnalysisRuleType 的 `coverage` / `matches_event` 钩子登记；同阵营和入侵者自身不生效并列出原因。`entries(type, true)` / `node_types(true)` 才包含动态种类，界面通过这些公开参数枚举静态与动态项，既有核心调用的默认静态枚举不变。

SceneAnalysis 的一次执行接口支持动态规则和可选的 AnalysisTimelineCache。`create_task(document, options, rules, cache, custom_only)` 返回 AnalysisTask，调用者反复 `step(12000)`，读取 `phase` / `repair_round` / `progress` / `done` / `result`，或调用 `cancel()`；`run()` 驱动同一任务至完成。`options.time_limit` 为空时取静态最快耗时的两倍，手动为 1–100000 整数 tick；`strength` 为 low / medium / high，默认 medium。没有生效动态规则时保留原静态结果与顺序，不预演、不复核；同步、按步与线程入口共用 Task 的可取消静态流程。

AnalysisTask 在 review 副本和 preplay 副本复制 / 导出前各强制让出一次，阶段为 `prepare:review_copy` / `prepare:preplay_copy`，Controller 分别显示「准备」与「预演 · 准备」，短预演也有可见阶段。时间搜索每层末尾清空标签时按固定状态数检查截止时间，按步驱动保留预算边界，工作线程以这些检查点响应取消。`max_analysis_step_phase` 与 `max_step_phase` 记录最长普通步骤和整步的起止阶段，只供测量，不进入结果、设置或项目。

AnalysisSceneCopy 只在私有 overlay 上通过 SceneTransaction 改动：预演删除入侵者，同时删除引用它的时机行、含引用条件的整条规则和时机为空的规则；复核把入侵者改为唯一 formatInput，其他非行为树角色改为 directInput 并由内核自动等待。模型、历史和磁盘不变。AnalysisTimeline 保存真实内核完成时刻的角色位置 / 朝向 / 视野和摄像头帧 / 存在状态；缓存比较入侵者、节点顺序及冻结节点身份，覆盖更长时限的记录可复用。PD、风险代价、起终点和响应时间不进入缓存身份。

低档从真实预演统计每格的 PD 加权覆盖次数，提出静态最快和带覆盖 / 已用格惩罚的不同路线，在这些路线周围的走廊内做时间搜索，每状态保留一条，四类各复核最优一条且不修正。AnalysisCorridor 按半径和路线数逐步收窄，规模仍超过 3000 万才使用旧的插入等待回退；等待只来自角色 Action 栏并使用该动作的 quota。中档在全图规模上限内保留原候选、复核和最多两轮修正，结果不因新低档改变；超过上限时改用最多四条路线、半径 6 起步的宽走廊，逐步收窄后才回退。代价表和滚动时间状态表以走廊内格 / 状态的紧凑索引存储，路线和事件仍使用原地图坐标。高档先完成中档的全图或同一宽走廊候选流程，再保留最多八条不同破墙记录并加强修正（仍受 8000 万标签规模限制）。破墙集合是持久化记录，指纹相同后仍比较真实集合，已破格可直接再次进入；候选的父链按固定块存放，避免大数组重分配阻塞分帧。时间量子为 `60 / quota`，规模按 `静态状态数 × (上限 tick × quota + 1)` 计算：低 / 中档的实际搜索域不超过 3000 万，不能容纳最窄走廊时才插入等待；高档继承中档宽走廊且宽度受 8000 万限制，最窄域仍超限时与中档一样退回插入等待并提示，结果仍经内核复核。结果包含实际宽度、降级原因和可行的最大上限。

高档常量 HIGH_WIDTH / HIGH_TOP / HIGH_ROUNDS / HIGH_PROPOSALS 为 8 / 5 / 5 / 5：主搜索每状态最多保留 8 条，每类复核最多 5 条，累计修正最多 5 轮，每轮最多 5 次续路提案。实际宽度取 HIGH_WIDTH 与 `80000000 / 实际时间维规模` 的较小值；低 / 中档不受这些常量影响，最脆弱候选池只在高档主搜索时随复核数扩大。高档主要改进最快和折中，比较使用 AnalysisObjective.measured 的各类键，可以用 PD 换更少的 tick，不以平均 PD 代替目标比较。

预演只用于候选。AnalysisKernelReview 为每条候选重新运行真实内核，逐动作核对可用性、位置、完成时间和破坏目标；失败记录动作步号、原因和 tick。破墙前原地转向沿用静态阶段的合法准备动作，与意外被角色挡住区分。AnalysisKernelEvents 从该次运行提取摄像头 enter、完成时刻的视野进入，以及按实际位置 / 破坏事件计算的静态规则，最后按原公式计算 PD / PI / CDP；守卫追击、破口视野和逻辑开关门都体现在复核结果中。动态自定义路线也走该复核器。

中档只对偏差 / 失败类别最多修正两轮；高档合计最多五轮，包含继承的中档修正。每轮从偏差 / 失败前最后一个真实决策点接上实际动作前缀，带入实际破坏和开门状态，再用观察轨迹重规划；高档每轮最多提出五条续路，交替使用观察轨迹和原预演；对发现入侵者的来源在事件时刻的完整视野 / 检测帧，以及偏差来源在偏差时刻的覆盖范围加罚，再对已提案格子加罚以分散路线。去重后按实际条数逐条内核复核，不承诺至少多少条，不复制路线充数，也不据此断言拓扑已被穷尽。每次修正搜索宽度固定为一，惩罚只影响候选，不进入报告概率；repair_log 记录提案号、来源、覆盖格数和重复情况。四类自动路线各自按实测目标比较本次任务所有复核成功的候选，包含其他类别、各档、修正轮和自定义候选；自定义标签仍只选自定义路线。合并行的 `verification` 按标签保存实际选中那次复核的说明、来源类别、复核序号和当时修正轮次，与任务累计修正数分开，`repair_log` 记录轮次、方法和起始点。复杂场景不保证最优；预演准确且不破墙、不共享占位、无 capture / 入侵者逻辑触发的场景由独立穷举核对。

## 场景模型与登记表

[SceneDocument](../editor/core/scene/scene_document.gd) 按稳定 id 保存 SceneNode，uid 为 UUID v4；固定节点按登记顺序，对象按插入顺序。节点持有 id、type、parent、props 和运行时 revision。props 的键与类型登记完全一致；已提交的节点及容器被冻结，修改生成新对象，撤销换回原对象。

[NodeTypes](../editor/core/scene/node_types.gd) 定义固定结构、对象类型、parent 与有序 PropertySpec；树创建菜单、Inspector、NodeCodec、SceneExport 和 schema 都读取它。PropertySpec 定义 kind、默认值、范围、引用 targets、requires、sim 以及 UI 提示。sim 决定属性是否导出，requires 决定条件属性是否启用 / 导出；节点文本始终保留全部登记属性。

只在文本、文件 IO、事务和表单输入边界校验，内部信任模型。SceneRules 处理节点关系、单值 / 有序列表 / 信号 payload 引用、同类型属性唯一值、数量上限、名称、校准、格子范围和占位；PropertySpec 处理属性类型与范围。未知字段拒绝，磁盘读取缺失登记属性补默认值并报 warning；正常文本草稿不补默认值。当前为开发阶段，不兼容变更升版并明确拒绝旧版本，旧项目重建，没有迁移分支；新增同版本属性仍允许磁盘补默认值。完整格式见[场景格式](scene_format.md)。

```mermaid
flowchart TD
    UI[Inspector / 画布工具 / Script 意图] --> Context[EditorContext.edit / apply_drafts]
    Context --> Transaction[SceneTransaction 候选副本]
    Transaction --> Rules[PropertySpec / SceneRules 校验]
    Rules -->|失败| Rejected[诊断与提示，模型保持不变]
    Rules -->|通过| Edit[SceneEdit / CommandHistory]
    Edit --> Document[SceneDocument 替换冻结节点]
    Document --> Signals[document_edited / documents_changed]
    Signals --> Panels[各面板按 changed_ids 自行更新]
```

SceneOps 在事务上组合显隐、改名、创建对象、地形种类、格子目标编辑、网格缩放操作。种类切换写入新预设，卸载只清空 kind；缩小网格同时删除所有登记 cells 属性中的范围外格子。无变化不进历史，失败没有部分提交。

## 状态所有权

| 状态 | 唯一持有者 |
| --- | --- |
| 项目路径、文档列表、当前文档、上次保存顺序 | EditorContext |
| 有效模型 | DocumentSession.document |
| 选择 | DocumentSession.selection，经 context.select 修改 |
| 待创建状态（类型、父节点、已点击格子） | EditorContext.placement，经 begin_placement / place_cell / cancel_placement 修改，不进入模型或历史 |
| 当前格子目标 | EditorContext.cell_target() 从选择与登记属性派生，不持有数据副本 |
| 当前工具 | EditorContext.tool |
| 运行会话 / 暂停 / 节奏 | EditorContext.simulation（SimulationSession） |
| 运行节点 / 意图 / 完成事件 | SimulationSession.kernel（Simulation） |
| 历史与保存点 | DocumentSession.history / saved_state |
| 文本草稿 | DocumentSession.drafts（SourceDrafts） |
| 文件关联与磁盘原文 | DocumentSession.files / disk_texts |
| 诊断与底图纹理 | context.diagnostics / basemaps |
| Grid 显隐、terrain 种类与用户属性 | 对应 SceneNode.props |
| 相机、缩放、坐标显示 | MapView，切地图快照到 session.view |
| 中心模式 | ViewportWorkspace |
| 底部页签与折叠 | DockTabs |
| 本机设置（仿真端口、uv 路径） | EditorContext.settings（LocalSettings），经 set_setting 保存 |
| 编辑器启动的监控面板进程与状态 | GatewayController |
| 面板链路（接入状态、收发队列） | SimulationSession.link（SimulationLink） |

修改标记来自历史序号与保存点比较、未应用草稿，以及文档顺序变化。CommandHistory 提供 undo / redo；merge_key 合并同一次连续操作，操作结束、切选择 / 工具、应用或保存后封口。面板只缓存派生的绘图 / 展示数据，不复制上述状态。

## 应用与常驻场景

```text
EditorApplication
├── ProjectManager
├── ProjectArea
│   ├── ProjectHeader
│   └── EditorWorkspace
│       ├── TopBar / LeftDock / InspectorDock / StatusBar
│       ├── ViewportWorkspace
│       │   ├── SceneHeader（地图页签）
│       │   └── ViewportSplit
│       │       ├── MainWorkspace
│       │       │   ├── CanvasWorkspace（Toolbar + MapView）
│       │       │   └── NodeScriptPanel
│       │       └── BottomDock（Output / Validation / Map overview / 条件 Terrain）
│       ├── EditorContext / EditorActions
│       ├── ProjectController / ScriptController / SimulationController / GatewayController / AnalysisController
│       └── NewMapDialog / GridInitWindow / GridSizeDialog / DeleteMapDialog / ExportDialog / InfoDialog
├── WindowController
├── UnsavedDialog / RevertDialog
└── SettingsWindow
```

Application 切换项目管理页与整个项目区域，处理保存 / 放弃 / 取消。Workspace 设置 controller、绑定面板、注册动作、持有对话框并转接 hover / zoom 等视图信号；不持有文档状态。项目页进入时释放 GUI 焦点。默认 F5 与直接运行项目均从 [Application](../editor/application.tscn) 的项目管理页进入。[WorkspacePreview](../tests/scenes/workspace_preview.gd) 通过公开项目与创建接口准备开发地图，只在单独运行当前场景（F6）或显式命令行指定时使用，目录仍为 user://workspace_preview_v10。

ViewportWorkspace 持有 2D、Script、Analyse 三种互斥的中心模式。2D 和 Analyse 共用常驻 CanvasWorkspace 及 canvas 视图动作作用域；Analyse 的地图编辑只读，Script 显示常驻 NodeScriptPanel。进入 Script 取消画布手势，离开时释放代码编辑器焦点。隐藏的 MapView 继续 process / resize，保留纹理、相机和选择。BottomDock 独立保留高度、页签与折叠状态。地图切换恢复 session.view 并绑定对应文本。Analyse 只在当前地图有效且未运行仿真时可用。Analyse 中失去有效地图、关闭项目或开始运行时返回 2D。损坏地图仍可进入 Script 修复。

## Controller 与面板流程

ProjectController 负责打开、保存、重新读取、外部变化、新建 / 删除地图及导出，不引用面板。它把 ProjectStorage 结果转换为 DocumentSession、加载底图、写诊断通道，再交给 context；日志、提示与显示 Output 均通过 context 信号。

ScriptController 只协调 NodeScriptPanel：输入写 SourceDrafts，防抖校验交给 context；面板隐藏时不生成节点文本，显示或收到 source_requested 时再绑定。正常文档的全部草稿作为一个事务应用；失败保留有效模型和草稿。同节点模型已变且草稿基线仍是旧文本时报告 SOURCE_CONFLICT。带草稿节点的移除操作，包括 undo / redo，整体拒绝。

GatewayController 只依赖 context 与 core：读取 settings 的 uv 路径和 simulation_port，经 ChildProcess 启动 / 停止 `pysim.gateway`（只传 `--sim-port`），并编排有 formatInput 场景的「运行」：先经注入接口让 SimulationController 建会话并接入面板，连接被拒绝时启动面板，就绪后再接入一次；面板正在启动时等它就绪，面板启动失败或 uv 未设置时经 refuse_simulation 拒绝运行。编辑器启动的面板使用另一个仿真端口时，它把拒绝原因交给 start_simulation：SimulationController 通过 context 应用草稿并导出后，按 SimulationSession.uses_panel 只拒绝会接入面板的 formatInput 运行，不建会话也不连接，其他场景照常在本地运行。日志、提示与显示 Output 通过 context 信号；它不引用面板，state_changed 由 Workspace 转给 SimulationPanel 的连接提示和动作刷新，settings_requested 由 Workspace 转给 Application 的 SettingsWindow。设置窗口通过 context.settings / set_setting / setting_lock 读写，不复制设置值；core 的 LocalSettings 只做登记、校验与文件读写。

损坏会话的 document 为 null。树用 NodeCodec.outline 读取可识别的文本身份，画布显示修复提示；原文与草稿联合交给 decode_scene，成功后整体替换文档并重置历史，失败不构造替代数据。底图加载失败可保留正常数据模型，纹理由 BasemapCache 按资产哈希和尺寸校验。

| 面板 | 主要职责 |
| --- | --- |
| SceneTreePanel | 结构、选择、继承显隐、错误标记；创建 / 显隐经事务，文本定位经 reveal |
| InspectorPanel | 按 spec 生成属性行；只提交正在编辑的输入，连续编辑合并，拒绝后绑定模型 |
| TerrainPanel / ToolbarPanel | 登记种类与工具；按钮触发动作，可用 / 勾选读取状态 |
| ViewportWorkspace | 文档页签、中心模式、条件 Terrain、独立 BottomDock |
| OutputPanel / ValidationPanel | 活动日志或诊断范围、筛选与定位；warning 不标红 |
| FileSystemPanel | 项目 / 保存后扫描；登记节点文件经 context.reveal 定位 |
| NodeScriptPanel | 编辑控件、光标与诊断展示；不拥有草稿或文件 IO |
| StatusBarPanel / MapOverviewPanel | 当前工具、提示、视图信息与文档摘要 |

context.reveal 激活场景、选择有效节点并发出 source_requested。过期的文件 / 诊断目标不定位到其他节点。诊断由 DiagnosticStore 分通道保存：project、scene:<uid>、draft:<uid>、load:<uid>、analysis:<uid>。Output 活动日志独立，清空日志不清除当前诊断。

## 画布与校准

MapView 管理相机、导航修饰键、坐标换算、hover、提示、视图快照及当前 CanvasTool；工具处理 press / drag / release / cancel / draw。左键松开在单一输入路径转发，画布内外都只结束一次手势。编辑、Esc、失焦、导航、切节点 / 工具 / 文档或进入 Script 都取消未完成手势。

CanvasTools 登记工厂、适用目标 kind、默认工具、工具栏入口、图标和名称。CellTarget 是节点 id + 属性名 + kind + 可选帧索引的地址，由 cells / cell / cell_frames 登记派生；terrain、area 和 detection 的目标为 cells，jump 的目标为单格端点，object / character 为 position，camera 未选帧时为 position，选帧时为该帧 cells。帧选择保存在 DocumentSession，由 context.select_frame 修改并通过 frame_selection_changed 通知；节点 / 地图切换及帧不存在时清除，删除选中帧清除、排序跟随。CellPaintTool 通过当前目标承担六种选区工具，拖动仅更新预览，松开一次 context.edit，以 SceneOps.edit_cell_target 提交；保留现有 terrain_* 工具 id、工具栏和提示。CanvasTool 基类只提供通用手势接口和目标格数，不判断 terrain 类型。

core/cells 的 CellShapes 负责网格范围、直线、矩形和矩形边缘；CellGeometry 负责填充 runs 与轮廓。CellOccupancy 按登记的 collision_layer 及其 requires 条件识别占位对象，要求 independent_occupy=true，扫描其全部 cells / cell 属性，供 SceneRules 和工具增量检查共用；冲突诊断为 OCCUPANCY_OVERLAP，拖动冲突取消整次笔划。SceneRules 的范围检查与 SceneOps.resize_grid 同样扫描所有格子属性，cells 与各帧可裁剪，cell 越界拒绝整次缩小；占位枚举显式排除帧目标。

CellRenderers 按节点类型登记格子集合绘制和提示，当前登记 terrain、area、detection 与 camera 帧。MapScene 通用绘制填充、选中高亮和轮廓，不改模型；几何按节点 id + 属性名 + 帧索引缓存，格子变化时重建，相机、缩放、名称、颜色和不透明度变化不重建拓扑。CellMarkers 单独登记 shape 元数据：camera 摄像头、object 物品、character 带朝向的人形、jump 的 S / E 圆形文字；绘制与放置预览按 shape 处理，MapScene 负责显示、选中高亮和点选数据；不让格子填充参与点选。只有选中 camera 的选中帧被绘制，其他帧不绘制；object / camera / character 的 marker 使用各自颜色和不透明度。

[CellMarkerLayout](../editor/ui/canvas/cell_marker_layout.gd) 按格分组，再按 character、camera、object、jump 与同类型文档顺序排列。单个居中且尺寸不变，多个缩小并依次占左上、右下、右上、左下；超过四个保留前三个，第四角显示余数。MapScene.marker_entries 合并已提交标记与放置 / 移动预览，生成中心、尺寸、命中矩形与高亮；绘制逆序使角色在最上层，SelectTool 与多端点 CellMoveTool 共用 marker_at_point。数量标记不命中对象，隐藏在数量内的对象仍可从树选择。布局仅是派生视图，运行位置 / 移除变化也使用同一入口。

人形保持自身颜色、透明度与轮廓；朝向三角沿 facing 绘制，长度为图标半径的 0.7、宽度为 0.9，带深色描边，在选中圆环之后绘制。17 像素格宽时约 4.2 × 5.4 像素；与同格图标等比缩放，极小缩放下额外受格宽约束，不超出本格或所在角落。编辑、放置预览和运行共用绘制入口。

CellFramesEditor 用静态行模板显示 detectionAction，只持有状态引用和交互中的行索引，不复制帧数据。添加、删除、排序与 tick 经 context / SceneOps 事务修改，帧选择独立于模型。tick 文本先经 StrictJson，再由事务验证范围与整数类型；按住加减按钮通过定时器连续提交，松开封口历史。移除行前断开输入连接并停止定时器，避免焦点退出提交旧索引。

GridInitWindow 持有符合不变式的私有 SceneDocument，使用另一个 MapView 实例。MeasureTool / OffsetTool 只回调端点和偏移，由窗口通过事务写草稿。显示开关控制占位测量 / 网格是否绘制；取消测量回到尚未测量状态，确认把有效草稿与源图片交给 ProjectController。GridCalibration 计算米与原图坐标的关系及行列，BasemapLoader 按内容解码，原图只读。

PlacementTool 不进入工具栏，从 EditorContext 读取待创建状态；树上选择含 cell 属性的类型时请求画布。Script 会切回 2D，Analyse 保持当前模式。object / camera / character 单点或 jump 的 S / E 全部确定后以一个事务创建。点击任何工具按钮、切选择 / 地图、Script、编辑、撤销 / 重做、关闭项目都清除待创建。CellMoveTool 对单格对象接受任意目标格的点击或拖动，对多端点对象要求命中标记；只预览位置，松开更新单个属性，不移动帧格子；同格 S / E 依各自图标区域分别命中。对象树菜单和 Delete / Backspace 键共用 node.delete，文本焦点与模态阻断沿用 EditorActions；草稿与引用拒绝通过既有事务规则处理并显示 Output。

rule 是 semantic 与 signal 之间的固定 LogicLayer，规则节点同名但编号从 rule_1 起。LogicTypes 登记可信时机 / 条件 / 动作模块，模块声明 id、category、label、PropertySpec 参数与运行钩子。PropertySpec.logic_rows 从登记表校验、规范编码；SceneRules 验证行内引用与通道 payload。schema.logic 导出同一登记结构。signalFormatOut 在通道实例声明 fields，NodeTypes.signal_payload 的 fields 描述通过 keys_from 指向该实例属性；SceneRules / SignalFields 验证动作 payload 的键与顺序。检测源 detection 与 area 位于 semantic。

KeyValuesEditor 使用静态行模板和只读 getter 编辑物品或信号中的文本键值。规则名称 / max_runs 使用通用属性行，LogicRowsEditor / LogicRowEditor / LogicParameterEditor 按 LogicTypes 参数与通道格式声明生成三个列表；LogicPresentation 提供默认值、模板和句子摘要。NodeRulesGroup 从当前文档派生反向引用与用途，模板经 SceneOps.add_rule 创建并选中；NodeReferenceEditor 共用引用筛选、转到与通道快速新建。创建通道与修改规则在同一事务中提交；SceneOps.set_signal_fields 按表单操作的原行对应关系同步全部引用动作，改名 / 排序保留值，只改默认值不动已有动作。切换通道按同名字段保留值，新增字段取默认值；失败保持文档与历史。KeyValuesEditor 的固定字段模式用于发送行，只能修改值。嵌套候选仅在提交时复制，控件只保存绑定与展开等视图状态，数字连续操作合并并在结束时封口；编辑 / 撤销 / 重做实时刷新。Script 继续编辑相同数据。

ActionListEditor 用静态行模板按 PropertySpec.ACTION_NAMES 显示固定动作顺序，不提供重排；wait 禁删，destroy / jump 不持有本地耗时。fps 的共享 attack 使用独立静态只读行，直接从 Map 读取耗时 / 伤害；Map 编辑及撤销 / 重做通知会刷新已打开的角色 Inspector，不写入 action_list。PropertySpec 在解析与事务边界规范化 action_list，行字典及数组深度冻结。PropertySpec.unique 登记同类型属性唯一性，SceneRules 在每个冲突节点报告诊断，SceneTransaction.add_node 在登记范围分配最小空闲整数；Inspector 的 Priority 下拉值通过 SceneOps.set_unique_value 同事务交换两个节点。schema 输出 unique 与 max_count；文本重复只拒绝，不自动交换。

角色的 faction、vision 和 controller 参数保存在模型，图标从 facing 读取初始朝向。core/cells/CharacterVision 提供 document 入口、遮挡集合、纯可见格计算与整数穿格射线检查，不依赖 state / UI；只接受有效模型，不重复表单校验。候选为扇形与贴身感知的并集，地形遮挡依照[视野格式契约](scene_format.md#视野计算)。

MapScene.vision_cells 返回选中且可见角色的只读派生结果，以网格、角色相关字段、实际遮挡格快照作为缓存键；输入相同则复用格集合与 CellGeometry 轮廓。角色颜色、opacity、阵营、控制参数及相机变化不重算；显隐只控制绘制，地形显隐不改变遮挡。MapView 既有编辑 / 撤销 / 选择信号请求重绘，MapScene 在绘制时按当前有效模型更新缓存，Script 隐藏期间不重建画布。视野绘制在标记之下，固定 Alpha 0.16 填充 / 0.65 轮廓，不进入 CellTarget、点选或保存；切地图 / 重新绑定时清空缓存。角色运行位置与时间线由独立内核持有。

## 动作、文件服务与导出

EditorActions 是唯一快捷键分派入口，先检查模态阻断、文本焦点、作用域与 enabled。菜单禁用自身 shortcut input，只显示共享 Shortcut；菜单、工具栏和 Script 按钮触发同一动作。canvas 作用域在 2D 与 Analyse 生效，script 作用域在 Script 生效，global 通用。文本框保留自身撤销。动作节点常驻 ALWAYS，项目管理页的退出和窗口动作仍可用。WindowController 保留公开窗口模式 / 尺寸接口。

ProjectStorage 管理 sim-project / 10 私有项目目录，节点为 sim-node / 9。旧清单只返回版本诊断，不继续加载场景；项目管理页据此拒绝进入项目。创建地图时 import_asset 复制内容寻址底图；保存先应用所有草稿，拒绝损坏模型，检查指纹，复用未变节点、写新版本，最后重命名临时清单。指纹覆盖完整清单（含 analysis）与引用节点；资产另由哈希校验。AnalysisSettings 只在清单边界检查固定字段、类型与范围，几何 / 引用等语义仍由分析入口处理。缺失 analysis 得到干净的默认设置；结构非法时仅该图回退默认值，单独的 analysis:<uid> 诊断通道在 Validation 显示定位警告，不混入节点加载警告或阻止模型使用。保存前规范化全部输入，随清单原子提交；规范内容未变时保留清单原字节及 revision。失败保留旧清单和未保存内容，旧文件不自动删除。

SceneExport 以 sim-scene / 8 输出，只接收正常 SceneDocument，经 sim / requires 生成对外场景与 schema，独立文件同目录暂存后原子重命名。导出前提交当前输入、应用该文档草稿，不更新保存点或 disk_texts。CLI 只导出磁盘项目，路径必须绝对；编辑器首次导出定位到项目上一级，之后沿用选择的目录。[对外契约](scene_format.md#场景导出对外契约) 是仿真输入的唯一模型转换入口。

## 编辑器内仿真

behavior 为 map 下 signal 之后的固定 LogicLayer，behaviorTree 属于该分类。BehaviorTemplates 提供四个模板；BehaviorTreeData 仅承担树结构边界校验、规范化、嵌套格坐标遍历和冻结，不持有运行状态。PropertySpec 登记 behavior_tree / route；SceneRules 校验树 / 路线的网格边界与角色的必选引用。Inspector 的 BehaviorTreeEditor / RouteEditor 直接绑定冻结节点，只有提交表单时复制候选并通过 PropertySpec 与事务校验；每次操作提交完整 root / route，一个撤销步骤。BehaviorTreePresentation 共享中文名称与参数摘要，默认参数只用于界面创建，不影响文本边界。Script 同样走事务。

角色 observation_level 在 SimulationObservation 中投影：local / map 的瞬时数据只含 seen，map 的初始知识由 hello.scene 去除其他角色得到；global 额外投影全图其他角色、现存物品 / camera 和地形变化。seen.terrain 是当前已加载格列表，角色 / camera / 地形各有相对于观察者的 blocked。world.state 的角色新增 exists，fps 追加 health。协议为 v5，场景导出为 v8，节点为 v9、项目为 v10。

[BehaviorRuntime](../editor/core/sim/behavior_runtime.gd) 按角色持有节点临时状态、冷却 / 巡逻持久状态、last_enemy 和记忆中的阻挡格。它只接收自己的静态属性、树、网格、获准使用的初始地形及 SimulationObservation 观测，不持有 Simulation、SceneDocument 或 UI。每角色事件游标由内核独立持有；reset 随内核重建。共用树不共用状态。BehaviorRuntime.snapshot 经 Simulation.behavior_state 返回独立的节点类型路径与记忆快照，SimulationPanel 只负责中文呈现，不访问内核私有状态，也不改变协议。[BehaviorNavigation](../editor/core/sim/behavior_navigation.gd) 按角色缓存从目标反向扩展、可以续算的 BFS 步数表，最多 16 个目标（每目标分别保存含占位、仅地形的表），超出时清空重建。移动只需读取相邻格的剩余步数，等长路线仍按上 / 下 / 左 / 右取首个动作；含占位不可达时退回仅地形，起点在障碍中的情况沿用原正向搜索。已知阻挡格的实际并集变化才递增版本；local / map 比较本次可见变化，global 按各地形的开关 / 破坏差量及重叠计数更新。版本或感知占位格集合变化时清空路线表，无变化时沿用，不再复制整张地图。flee 保留反向多源 BFS 的算法与选择顺序，直接查询地形和占位集合。执行、复位与平局规则见[行为树](behavior_tree.md#执行与复位)。

[Simulation](../editor/core/sim/simulation.gd) 属于 core，只接收 SceneExport.encode 的有效导出结果，复制成独立的运行节点与角色时间线，不读取 SceneDocument、state 或 UI。每 tick 60 个整数单位精确覆盖固定的 Quota 1–5；整数时刻切全部 camera 帧并更新检测，再执行 every 规则，随后按 Priority 逐个完成动作并更新检测，最后交出同一时刻的 waiting 列表。submit 锁定意图、目标和耗时，advance_to 到决策边界停下。运行视野调用 CharacterVision.compute 的纯数值接口，占位复用 CellOccupancy.occupancy_bits / shared_bits。内核按 collision_layer 缓存视野障碍集合；仅实际破坏地形格、打开地形或成功关闭地形时失效。角色自身的视野缓存以位置、朝向、视野参数、层和地形版本为键；角色移动不会重建整图障碍集合。输入控制方式由宿主选择，默认 directInput；命令行协议托管 formatInput，directInput 在命令行 wait，behaviorTree 始终由内核自动决策。

内核持有 camera 帧索引、每个检测源对角色的进入状态、移除标记、打开地形与携带物品 id。时机沿规则文档顺序分派，匹配去重后检查全部条件与执行次数，再记录 rule 并依序执行动作。区域与敌方检测共用来源 / Priority 顺序；出局规则在 eliminated 之后、drop 之前。关门检查当前剩余地形格上的共享 Layer 占位者，保持当前 open 状态供观测、地图知识与画布读取。移除对象保留 id / 名称元数据，供已锁定意图的失败结果和携带列表使用；exists 判断当前是否仍在地图。各角色的事件与 last_action 分开保存，避免检测和 signal 覆盖最后动作结果。elimination 返回独立的出局时间 / by / cause / message 快照，运行页签无需扫描事件历史；reset 随内核重建。drain_logs 交出按执行顺序生成的日志，不依赖 Output。

[SimulationObservation](../editor/core/sim/simulation_observation.gd) 是只读投影，生成角色视野内的观测、完整世界状态和稳定代码的世界事件；初始 terrain 格子与打开标记用于计算变化，不从 UI 或日志文字推断状态。角色观测不包含 signal，仅保留自己的 action / enter / exit。中文 message 继续供编辑器使用，协议不解析中文。

观测仅为 global 等级计算全图投影与地形变化；当前视野地形按较小的视野 / 地形集合求交，再按 y、x、文档顺序输出。该计算对行为树和 formatInput 共用，保持相同权限与字段顺序。内核请求阶段先生成同刻行为树的观测并决策，全部完成后才通过 submit 安排意图。

[SimulationProtocol](../editor/core/sim/simulation_protocol.gd) 负责严格文本消息校验、批量动作、回合与事件游标、固定键顺序序列化；observe 不移动游标。receive 只接收消息，命令行宿主调用 advance 推进到下次决策，编辑器宿主按墙钟推进内核后调用 request_due。编辑器模式同时托管 directInput / formatInput 的内核等待，仅把 formatInput 编入外部请求；每个决策时刻的请求只发送一次，没有重连重发。[SimulationLink](../editor/core/sim/simulation_link.gd) 只处理主动连接面板仿真端口的 loopback 链路：连上即发送 hello，第一行必须是面板的 link 接入结果（accepted / busy），之后逐行 UTF-8 收发 v5 消息并维护非阻塞发送队列；拒绝、busy 与断开都记录原因，链路结束后不重开；shutdown 排空 ended 后断开。仿真侧不监听任何端口。[run_sim.gd](../tools/run_sim.gd) 复用 ProjectStorage 读取所选地图并校验，经 `--connect` 接入面板，被接受后打印就绪行，推进协议、不限速运行、等待时让出 CPU；不写项目，不依赖 state / UI。完整外部契约见[协议文档](sim_protocol.md)。

[SimulationSession](../editor/state/simulation_session.gd) 负责暂停、当前输入角色、每秒 4 tick 的墙钟节奏与面板链路的生命周期。有 formatInput 时持有协议与链路，否则直接持有内核；kernel 统一公开当前运行世界，reset 后也由此取得新内核。面板「开始」之前不推进，directInput 与外部批次都提交后才推进；链路在接受前失败（busy、无法识别）时拒绝运行，接受后断开时结束运行，failure 与 attached 给出原因与区分。link_status 给出「正在接入面板…」等状态文字。EditorContext 只持有 simulation 引用、simulation_port 和三个仿真信号。SimulationController 由 Workspace 注入 context，接管 start / pause / stop / refuse_simulation / submit_simulation_action，并在 _process 推进；开始时与每次推进后取内核日志，加精确 tick 后通过 context.log_message 送到 OutputPanel。结束后待排空的链路由控制器继续轮询，直到断开。项目 / 文档在切换前发出 project_changing / active_document_changing，Workspace 将它们连到控制器的停止接口，保留先停止再切换的顺序。simulation_changed 表示运行 / 暂停 / 结束，simulation_updated 表示时间、输入或接入状态变化，simulation_input_requested 表示新的角色请求。「运行」的编排在 GatewayController.run_simulation：先接入，连接被拒绝时启动编辑器的面板，就绪后再接入一次；它不进入 state。EditorContext.can_edit 是所有事务、历史、放置、地图和帧操作的运行锁；ScriptController 与 ProjectController 在各自公共修改入口拒绝运行时修改。

SimulationPanel 的动作按钮只发出 action_requested；Workspace 将其连接到控制器，并把启动 / 拒绝 Callable 注入 GatewayController，暂停 / 停止动作也直接调用控制器。

InspectorDock 静态包含 [SimulationPanel](../editor/ui/panels/simulation_panel.tscn)，用 DockTabs.set_page_enabled 控制页签；Workspace 记录原页签并转接输入请求。SimulationPanel 只读运行状态、面板接入状态与面板地址提示、目标耗时、携带名称与 last_action；优先展示所选角色，未选角色时取 focus_actor，fps 的 health 来自规则 character_fields，出局说明来自 elimination。只有当前待输入的 directInput 角色可提交界面动作；Inspector / 树 / Script 显示只读初始值。MapScene 从 simulation 取位置、朝向、视野、当前检测帧、地形格与移除 / 开门状态，颜色 / 显隐仍读编辑文档；运行格子缓存保存快照，原地删除单格也会失效。常驻 MapView 不重建。顶部按钮与 Run 菜单绑定 simulation.run / pause / stop，同组动作负责可用状态；状态栏监听运行信号。仿真端口来自本机设置的「运行」分类，运行期间锁定，不写项目。切地图 / 关闭项目先结束 simulation 并通知客户端，运行数据不进入保存、导出、历史或 session.view。

RouteTool 在 CanvasTools 登记，仅向 character 的单格目标提供；CellTarget.node_type 是从节点派生的类型信息，不保存到场景。点击追加或拖动已有路线点时只持有临时预览，松开通过 EditorContext.edit 提交，Esc / Script 切换取消。MapScene.route_entries 统一提供编号、绘制中心与命中位置；编辑和运行都从选中角色的静态路线绘制，显隐沿用文档的父层规则。运行期间工具与表单由 can_edit 锁定。

## 交互规则模块

InteractionRules 登记可信的 NoneRule / CaptureRule / FpsRule 模块，由各模块提供 id、中文名称、地图 PropertySpec 和规则动作名。NodeTypes 取登记的 Map 属性，PropertySpec.rule 用于 Inspector 隐藏专属分组和 schema；SceneExport 在 grid 后输出 rule，只含所选设置。新增规则只添加模块并登记，不加载用户脚本，不修改已有规则或内核主流程。

InteractionRule 固定钩子包括 setup、actions、complete_action、after_action、after_time、character_fields；Simulation 合并可用动作并在固定时序调用，规则不接管调度。fps health 与第一次致零攻击者只在规则实例中，每次 reset 重建。Simulation.eliminate 统一处理移除、取消动作、掉落与检测；record_rule_event 将有序规则字段投影到 world.events，同时产生 Output 日志。capture 在移动完成后立即判定并检测，fps 时刻末统一出局后检测。协议 request_due 在最终时刻检查 external_eliminated，ended 携带未发送世界事件与可选 state；编辑器先排出终局日志、发送消息，再恢复编辑态。MapScene 的标记、视野与路线都排除已出局者。没有 formatInput 的编辑器运行不自动结束。完整契约见[交互规则](interaction_rules.md)。

## Python 原生仿真

根目录 pysim/ 是 uv 管理的独立 Python 包，不依赖 Godot 运行时；.gdignore 将虚拟环境与缓存排除在资源扫描之外。scene 在加载边界完整校验导出，之后 kernel / cells / behavior / rules / observation 直接使用有效数据；protocol 管理回合与游标，公开 Session、字典 / JSON 行接口和 receive / advance 宿主边界。schema.json 是 dump_schema.gd 的受测副本，float 编码复现 Godot Grisu2。behavior 为每个角色独立持有节点状态、路线、记忆和地图知识，仅使用该观测等级允许的数据；rules 实现 none / capture / fps 钩子，调度、移除与检测留在 kernel。protocol 在全部外部角色出局后返回最终时刻的 ended；reset 重建行为树和规则状态。

可选 rl.encoding 只用角色允许的自身属性、初始地图与 observation 构造固定张量；rl.environment 管理独立 Session 的固定 Priority 槽位、掩码、精确时限与 reset。世界事件 / 状态提供给外部奖励或 critic，策略编码器不读取 world。CPU 处理仿真，张量和网络可放 CPU / MPS / CUDA；核心不导入 torch。

Godot 对拍生成器位于 tests/pysim_parity/，经事务保存真实项目并导出；Python 测试扮演面板，让 run_sim.gd 与 `pysim connect` 都经内部链路接入，比较全部服务端消息字节，另经真实面板对拍外部程序收到的字节；代码不会读取用户脚本。verify.sh 默认运行 Python 测试并要求对拍可运行。模块对应、接口和同步规则见 [Python 仿真](python_sim.md)。

`pysim.gateway` 是外部程序与仿真进程唯一的交汇点：hub 是不依赖网络的会话状态机，按模式决定转发、吸收与记录状态，并计算控制按钮可用性和人工表单；server 监听仿真端口、外部程序端口与网页端口，执行 hub 的决定、管理面板启动的 pysim 子进程；recording 用独立线程保存记录 v2 的精确行字节、来源与转发状态，生成实时 / 离线共用的展示投影。HTTP 线程服务静态页面、事件流、记录与控制接口，只把请求提交到事件循环；页面只显示 Python 计算的结果并提交操作。格式和生命周期见 [面板中间件](python_sim.md#面板中间件)。
