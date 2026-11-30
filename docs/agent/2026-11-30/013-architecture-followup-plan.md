# architecture-followup：架构审查的后续整理

- 任务 ID：architecture-followup
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（确认范围：两部分及第三部分 F10，一次执行、一次验收；D2 改为把项目管理页设为主场景）
- 依据：
  - 用户指令，按时间顺序：
    1. 「可以把剩下的任务继续了」；
    2. 「确认，D2 改为项目管理页这个正式入口」。
  - [架构审查](006-architecture-review.md)（A1、A3、A6）；
  - [analyse-thread 返工计划](010-analyse-thread-rework-plan.md)（N1、N3、N4）；
  - [analyse-risk-cost 验收](005-analyse-risk-cost-review.md)中的非阻塞观察（目标函数重复计算）。
- Git 基线：sim-front 80158d8（已推送）
- 下一接手者：Codex（执行），之后 Claude Code 验收

## 需求与决策

除 F10 把默认主场景改为项目管理页外，本任务只做结构整理，不改其他用户可见的行为或结果。

**不在本任务：**
- N13：用户决定先不做；
- A5：结论是保持现状；
- N2：「已过」摘要，已接受；
- `EditorContext` 里的放置、摄像头帧编辑和本机设置，暂时留在原处。

| 编号 | 问题 | 建议 |
| --- | --- | --- |
| D1 | 执行方式 | **已确认：** 一次执行、一次验收。各部分互不依赖，验收各自独立 |
| D2 | A6：默认主场景 | **已确认：** 把正式入口 `editor/application.tscn`（项目管理页）设为主场景，做法见第三部分 F10。开发预览改用「运行当前场景」或命令行打开 |

## 第一部分：分析核心整理

| 编号 | 改动 |
| --- | --- |
| F1（A3） | `AnalysisTask._work`（152 行）按阶段拆成命名函数：准备、预演、搜索域、代价表、候选、自定义路线、收尾。阶段名、计算顺序、让出位置和状态发布时机都不变 |
| F2（N1，同时解决 A2） | - `SceneAnalysis.analyse()` 和 `custom_route()` 的静态分支，改为同步驱动任务（`create_task(...).run()`），与动态分支一致；<br>- 删除 `analysis.gd` 里的同步静态流程；<br>- 删除 `search.gd` 里只剩这条流程在用的 `search`、`reverse`、`weakest`。`steps`、`follow`、`loopless`、`Heap`、`UNREACHED` 等共用部分保留；<br>- 删除 A2 加的两版对拍测试，因为只剩一份实现。静态结果的正确性仍由 `analysis` 套件的独立穷举对照覆盖。<br>现在同步接口只有测试在用，产品代码都走线程任务 |
| F3 | `AnalysisObjective.key` 复用 `coefficients()`，不再自己算一遍倒数和阈值。默认分支和极小值分支的计算都要逐位不变 |
| F4（N4） | AnalysisWorker 启动线程失败时，不再只靠 `assert`：发布一个失败结果（诊断「无法启动分析线程」），界面显示原因并退出运行状态 |
| F5（N3） | 删除 `timeline_cache.gd` 中 `store()` 的多余空行 |

## 第二部分：仿真运行移出 EditorContext（A1）

| 编号 | 改动 |
| --- | --- |
| F6 | 新增 `SimulationController`，放在 `controllers/`，在 Workspace 场景中与其他控制器并列。从 EditorContext 接管：<br>- 启动、拒绝、暂停、停止和提交动作；<br>- 每帧推进内核、轮询连接和转发日志，即原 `EditorContext._process`；<br>- 退役连接的回收。 |
| F7 | EditorContext 只保留 `simulation` 引用、`simulation_port` 和三个仿真信号。读取它们的 15 个文件不改；由控制器写入并发出信号，与 AnalysisController 发出 `context.analysis_changed` 的做法一致 |
| F8 | 调用方改由 Workspace 组装，不互相查找：<br>- SimulationPanel 不再直接提交动作，改为发出请求信号，由 Workspace 连到控制器；<br>- Workspace 的暂停、停止动作改调控制器；<br>- GatewayController 的启动、拒绝经 Workspace 注入的接口调用控制器 |
| F9 | AGENTS.md「状态与模块边界」同步：EditorContext 不驱动运行，运行由控制器驱动 |

## 第三部分：默认主场景改为正式入口（A6）

| 编号 | 改动 |
| --- | --- |
| F10 | - `project.godot` 的 `run/main_scene` 改为 `res://editor/application.tscn`。按 F5 或运行 `godot --path .` 都进入项目管理页；<br>- 开发预览保留在 `tests/scenes/workspace_preview.tscn`，在 Godot 编辑器里打开它按 F6（运行当前场景），或运行 `godot --path . res://tests/scenes/workspace_preview.tscn`；<br>- `tests/verify_workspace_preview.gd` 不再断言主场景是预览，改为断言主场景是正式入口，预览场景照旧可以单独加载并使用 `user://workspace_preview_v10`；<br>- `tools/dump_tree.gd`、`tools/shot_scene.gd` 现在读主场景，改为明确使用预览场景路径，或接受场景参数，保持原有用途；<br>- README 和 `docs/development.md` 里「F5 进入开发预览」的 4 处说明改为新的入口与预览打开方式 |

## 范围与行为

- **用户可见：** 只有一处变化：按 F5 或直接运行项目时进入项目管理页，不再进开发预览。分析结果、仿真运行、监控面板接入、快捷键和界面都与现在相同。
- **Python 仿真：** 不涉及。不改内核、导出和协议。
- **不做：** 上文「需求与决策」列出的各项。

## 验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC-F1 | 分析结果逐字节不变：改动前（80158d8）与改动后的完整结果逐字节相同。比较范围：<br>- 50 张质量图和两张基准的低、中档，共 104 份；<br>- 40×30 基准高档；<br>- 静态和动态的主任务与自定义路线任务 | 改动前后各生成一次，逐字节比较 |
| AC-F2 | 同步静态流程以及同步版 `search`、`reverse`、`weakest` 已删除，代码中没有残留引用；`analysis` 套件的独立穷举对照全部通过 | 搜索代码与测试 |
| AC-F3 | 拆分后 AnalysisTask 中没有超过约 60 行的函数；阶段名与进度不变，`analysis_ui` 的阶段断言通过 | 代码审查与测试 |
| AC-F4 | 线程启动失败时，界面显示失败原因并退出运行状态，不会一直停在运行中。若能通过公共接口注入失败，就补一个测试；否则由代码审查确认 | 审查，可行时加测试 |
| AC-F5 | - EditorContext 不再有 `_process` 和仿真生命周期函数，这些都在 SimulationController；<br>- 面板不直接调用控制器；<br>- 仿真相关的界面与网关套件全部通过：`simulation_ui`、`simulation_phase_2_ui`、`sim_interface_ui`、`gateway_launcher_ui`、`signal_gateway_ui` 等，含 native；<br>- pysim 对拍通过 | 代码审查与测试 |
| AC-F6 | 架构、开发文档和 AGENTS.md 已同步；`./tools/verify.sh --native` 通过；`git diff 80158d8..HEAD -- pysim editor/core/sim editor/core/scene` 为空 | 实际运行 |
| AC-F7 | - 主场景为 `editor/application.tscn`，运行项目进入项目管理页；<br>- 开发预览仍能按新方式打开，并使用 `user://workspace_preview_v10`；<br>- `dump_tree.gd`、`shot_scene.gd` 仍作用于预览场景；<br>- README 和开发文档已更新 | 测试与实际运行 |

## 交接

- **已确认：** D1 一次执行、一次验收；D2 改为项目管理页作为主场景。用户回复「确认，D2 改为项目管理页这个正式入口」。
- **执行：** 用户向 Codex 下达执行指令，下达后本计划冻结。Claude Code 验收时看汇报和原始数据、自己复算，不重跑长测试。
- **测试约束同前：**
  - 不打开真实浏览器，不写真实设置，使用空闲端口，不关闭用户的 Godot 编辑器；
  - 运行 native 和测量前确认屏幕未锁定；
  - 测量用的临时 worktree 与产物在验收后清理。
