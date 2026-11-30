# architecture-followup：验收

- 任务 ID：architecture-followup
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过，任务验收结束
- 依据：
  - [计划](013-architecture-followup-plan.md)（d80ffcb，用户已确认）；
  - [执行汇报](014-architecture-followup-execution.md)（Codex）；
  - 用户：「任务已完成」。
- Git 基线：sim-front d80ffcb3b28cc200766d2c2610663b1487e52fe6；结果参照 80158d8
- 审查目标：9e18770d7deb4c527dedbe45e17767092a02f2f6（代码、测试、工具、文档、汇报与索引同提交）
- 下一接手者：用户（任务已结束）

## 结论

**通过，AC-F1–AC-F7 全部满足，没有需要返工的问题。** 本任务完成的是架构审查的 A1、A3、A6，analyse-thread 的 N1、N3、N4，以及目标函数的重复计算。至此：

- **分析：** 只有一份静态流程和一份搜索实现，A2 指出的复制问题随之消失。
- **运行驱动：** 分析和仿真都由各自的控制器驱动，EditorContext 不再驱动运行。
- **入口：** 直接运行项目进入项目管理页。

## 审查方式

按用户的习惯，没有重跑长测试，结论来自代码差异和执行者留下的原始数据：

- **代码：** d80ffcb..9e18770 的 29 个文件，逐项看了：
  - 拆分后的 AnalysisTask；
  - 同步接口的改法和被删除的代码；
  - 目标函数，以及线程启动失败的处理；
  - SimulationController、EditorContext 的新信号、Workspace 接线、网关和仿真面板的调用方式；
  - 主场景、预览测试和两个工具。
- **复算：**
  - `.godot/architecture-followup/before` 与 `after` 各 110 个 JSON（109 份完整结果加一份清单），我逐字节比较，全部相同，共 102.3 MB；
  - 最终验证使用的 339 个源码文件与提交逐个相同。
- **差异检查：** `git diff 80158d8..9e18770 -- pysim editor/core/sim editor/core/scene` 为空，`git diff --check` 通过；真实设置文件的哈希和修改时间不变。

## 逐项验收

| ID | 结论 | 依据 |
| --- | --- | --- |
| AC-F1 | 通过 | 改动前后 109 份完整结果逐字节相同，范围包括：<br>- 50 张质量图和两张基准的低、中档；<br>- 40×30 高档；<br>- 静态和动态的主任务与自定义路线任务。<br>我已复算 |
| AC-F2 | 通过 | `analyse` / `custom_route` 都只剩 `create_task(...).run()`；同步静态流程和同步版 `search`、`reverse`、`weakest` 已删除，代码中没有残留引用；`analysis` 套件 5,047 项通过，独立穷举和真实内核回放保留 |
| AC-F3 | 通过 | `_work` 只剩阶段编排（27 行），各阶段出错收尾后都会检查 `done` 再继续；35 个函数中最长的是 `_static`，43 行；`analysis_ui` 的阶段断言通过 |
| AC-F4 | 通过 | 线程启动改为可替换的公共 Callable，失败时发布带「无法启动分析线程」诊断的终态，未启动的任务不进入回收列表。核心和真实按钮的 UI 回归都补了测试，headless / native 各 7 项通过 |
| AC-F5 | 通过 | - 生命周期函数原样移入 SimulationController，只加了 `_context.` 前缀，EditorContext 不再有 `_process`；<br>- 原来在切换项目、切换地图前直接停止仿真的地方，改为同步发出 `project_changing` / `active_document_changing`，由 Workspace 连到控制器，停止顺序不变；<br>- 仿真面板只发出请求信号，网关经 setup 注入的函数调用，Workspace 负责接线；<br>- `simulation_ui`、`simulation_phase_2_ui`、`sim_interface_ui`、`gateway_launcher_ui`、`signal_gateway_ui` 在 headless 和 native 下全部通过，pysim 704 项通过 |
| AC-F6 | 通过 | 完整 `./tools/verify.sh --native` 123 项 PASS、0 项失败；架构、开发文档和 AGENTS.md 的状态与控制器边界已同步；受保护目录差异为空 |
| AC-F7 | 通过 | - 主场景为 `editor/application.tscn`；<br>- 预览测试先启动正式入口，确认显示项目管理页且没有创建项目，再单独验证预览的 v10 目录和保存重开；<br>- `dump_tree.gd`、`shot_scene.gd` 改为明确加载预览场景；<br>- README 和开发文档的入口说明已更新 |

## 非阻塞的观察

以下不需要返工，留作以后：

- **测试接缝：** `AnalysisWorker.start_thread` 是为测试启动失败而开放的公共 Callable，生产代码只用默认值。计划允许这种做法，可以接受。
- **EditorContext 的剩余职责：** 放置、摄像头帧编辑和本机设置仍在 EditorContext，按计划不在本任务。以后如果它再变大，可以照同样方式拆分。

## 交接

- **任务：** architecture-followup 验收结束，最终代码为 9e18770。
- **本机文件：**
  - 改动前代码的临时 worktree（`.godot/architecture-followup/base`）已移除，可从 80158d8 重建；
  - 对拍与验证证据仍在 `.godot/architecture-followup/`，约 200 MB，不入库，删除与否由用户决定。
- **推送：** 尚未推送，用户要求时经 SSH 推送。
- **仍待用户决定：** 只剩 N13，用户先前决定暂不处理。
