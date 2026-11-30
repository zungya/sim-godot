# architecture-review：Godot 部分架构审查

- 任务 ID：architecture-review
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Claude Code（审查者，也是本项目的 PM 对话）
- 当前角色：审查者
- 状态：审查完成，A1–A6 待用户决定是否立项
- 依据：用户「先不做吧，到目前这个阶段我想确认一遍项目架构合理性，你审查一遍，主要是godot部分」
- Git 基线：sim-front 8df773c（已推送）
- 审查范围：`editor/`（core、state、controllers、ui、组装根）、`tests/`、`tools/` 的 Godot 部分，以及 `project.godot`；pysim 只看与 Godot 的契约关系
- 下一接手者：用户

## 结论

- **整体合理：** AGENTS.md 规定的分层、单一登记、边界校验和事务修改，在代码里都执行得很严格，下面「做得好的地方」有统计佐证。没有需要马上修的结构性问题。
- **值得改进的有 6 处（A1–A6）：**
  - **A1：** `EditorContext` 职责膨胀，最值得做；
  - **A2：** 两套逐行复制的搜索实现没有对拍测试，成本最低。

  其余几处都是低优先级。

## 做得好的地方

| 方面 | 实际情况 |
| --- | --- |
| 分层 | 按文件统计跨层引用：<br>- core → state / controllers / ui：0 处；<br>- state → controllers / ui：0 处；<br>- ui → controllers：0 处；<br>- 编辑器代码引用测试代码：0 处。<br>控制器引用面板只有两处，都由 setup 传入（`AnalysisController`、`ScriptController`），符合约定 |
| 核心层不碰界面 | `editor/core` 没有任何 Control、Input、get_tree、DisplayServer 的用法。状态层只有 `EditorActions` 判断文本框焦点，是 AGENTS.md 允许的唯一例外 |
| 公共接口 | 跨模块访问 `_` 私有成员：编辑器 0 处，测试 0 处，工具 0 处。编辑器里仅有的 5 处，都是同一个类访问另一个实例自己的字段 |
| 单一登记 | 界面、控制器、状态层都没有硬编码类型名单。类型、属性和规则都从 NodeTypes、LogicTypes、InteractionRules、AnalysisRules 登记生成 |
| 修改走事务 | 面板、画布工具和组件改模型，都经 `context.edit` / `edit_in` 加 SceneTransaction 或 SceneOps，没有直接写节点 |
| 常驻工作区 | 中心模式切换没有用 `queue_free`、重建画布或 `PROCESS_MODE_DISABLED`。`PROCESS_MODE_DISABLED` 只用在项目管理页和项目区域之间（`application.gd:51,100`），属于各自生命周期 |
| 规模 | 编辑器约 1.5 万行，最大的文件 584 行，没有失控的大文件。analysis 模块 26 个文件，大多是职责单一的小类，开头都有一行说明 |
| 测试 | - 74 个套件全部登记在 `verify.sh`；<br>- 测试只用公共接口，界面测试走真实键鼠输入；<br>- 测试代码约 1.6 万行，与产品代码相当；<br>- 资源 uid 没有缺失，也没有孤立的 uid 文件 |
| 文档 | 架构和开发文档里提到的类名都能在代码里找到。没匹配上的只有简写（如 `DynamicCosts`）和节点类型名 `LogicLayer` |

## 问题与建议

| ID | 问题与证据 | 建议 | 代价 | 优先级 |
| --- | --- | --- | --- | --- |
| A1 | **`EditorContext` 职责膨胀。** AGENTS.md 给它的定位是「项目、文档、选择与工具」，实际 584 行，有 27 个信号、40 个公开函数，编辑器里 28 个文件依赖它。另外还管着：<br>- 放置（`editor_context.gd:383`）；<br>- 摄像头帧编辑（`:433`）；<br>- 本机设置（`:563`）；<br>- 整个仿真运行：启动、暂停、停止、提交动作，以及在 `_process` 里推进内核、轮询连接、清空日志（`:472–561`）。<br>同样是「跑一个任务」，分析由 `AnalysisController`、网关由 `GatewayController` 驱动，唯独仿真放在状态对象里。仿真的启动在网关控制器、暂停和停止在 Workspace 的动作、单步提交在仿真面板、推进在 context，分在四处 | 新增 `SimulationController`，接管运行生命周期和 `_process` 推进。context 只保留当前 `SimulationSession` 的引用和信号，与分析的 `active.analysis` 对称。放置与帧编辑可以下沉为 SceneOps 级操作，或拆成小状态对象 | 中：纯重构，行为不变。约 14 个文件读 `context.simulation`，仿真相关界面测试要跟着改调用入口 | 中 |
| A2 | **两套搜索实现靠复制保持一致。** `cooperative_search.gd` 的 `reverse`、`search`、`weakest` 是 `search.gd` 同名函数逐行复制的版本，只多了让出检查（例如 `search.gd:89` 对 `cooperative_search.gd:40`）。静态分析用前者，动态任务用后者。没有测试直接比较两者的输出，以后只改一边就会悄悄分叉 | 先加一个随机对拍测试：同一批随机图上，两套实现的结果逐项相等，成本很低。长期可以考虑只保留分帧版，静态入口传一个不让出的检查函数，但这会让 `SceneAnalysis.analyse` 变成协程、影响调用方，需要另行评估 | 小（对拍）；中（合并） | 中 |
| A3 | **`AnalysisTask._work` 过长。** 一个函数 152 行（`task.gd:147`），串起准备、预演、走廊 / 回退、代价表、各档搜索、自定义路线和收尾，分支很多（静态回退、走廊、插入等待、低 / 中 / 高、自定义）。阶段 2b 的 N14、R2 都出在这些分支的交界处 | 按阶段拆成命名函数，例如 `_prepare`、`_preplay`、`_domain`、`_candidates`、`_custom`、`_finish`。纯重构，按现有做法用 104 份完整结果逐字节比较验证 | 小到中 | 低到中，下次大改分析时顺带做 |
| A4 | **分帧预算靠人工在长循环里放让出。** 分析在主线程协作式分帧，每帧 ≤ 12 ms 取决于每个长循环都记得调用 `checkpoint()`。最近两个超时都是这样漏掉的：<br>- R4：清空标签，已修复；<br>- N13：插入等待，仍未处理 | 在 AGENTS.md 或开发文档写明：分析核心里随数据规模增长的循环，必须按固定间隔检查截止时间；审查时把它列为检查项。测量工具已经记录最长一帧所在阶段，可以继续用来定位 | 很小（文档） | 低 |
| A5 | **场景模型依赖运行时包里的登记表。** `core/scene` 引用 `core/sim/rules/interaction_rules.gd` 的 InteractionRules（`node_types.gd:119`、`scene_export.gd:13`、`behavior_tree_data.gd:40`），也引用 `core/logic` 的 LogicTypes，形成 scene ↔ sim、scene ↔ logic 的双向依赖。AGENTS.md 规定「一个规则类型模块 = 参数声明 + 运行钩子」，所以这是设计带来的，不是错误；只是交互规则的登记表放在 `sim/` 下，让模型层看起来依赖仿真 | 保持现状即可。若以后规则种类增多，可以把 InteractionRules / LogicTypes 这类登记表放到一个中性目录（如 `core/rules/`），钩子实现仍各自在原处 | 小 | 低 |
| A6 | **默认主场景是开发预览，而且放在 `tests/` 下。** `project.godot:14` 指向 `tests/scenes/workspace_preview.tscn`，正式入口要写成 `godot --path . res://editor/application.tscn`。README 和开发文档都写了，是有意为之的开发便利；但作为产品，直接运行进入的是预览，测试目录里也放着一个非测试的入口 | 由你决定。若以后要对外分发，把 `application.tscn` 设为主场景，预览改用编辑器里的「运行当前场景」或单独的命令 | 很小 | 低 |

## 结构性代价（设计选择，不是缺陷）

- **两套仿真实现：** Godot 内核（`core/sim`，约 1,300 行）和 pysim 各写一份，靠逐字节对拍保证一致。这是为外部强化学习使用而定的契约，代价是凡改仿真语义都要两边同改，AGENTS.md 已有明确流程。
- **主线程协作式分帧：** 分析不用工作线程，避免 Godot 对象的线程安全问题，代价是 A4 所说的分帧纪律。

## 未覆盖

- pysim 的内部结构、性能剖析、界面视觉设计不在本次范围。
- 本次只读代码并做静态统计，没有运行测试。统计脚本不入库。

## 交接

- **建议顺序：**
  1. 先做 A2 的对拍测试，很小，能防止以后两套搜索悄悄分叉；
  2. A1 是中等规模的纯重构，适合单独立项；
  3. A3 等下次较大的分析改动时顺带做；
  4. A4 只需补一句开发约定；
  5. A5、A6 可以不动。
- **决定权在用户：** 要做的项告诉我，我按流程写计划。
