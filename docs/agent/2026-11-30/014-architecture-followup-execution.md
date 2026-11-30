# architecture-followup：分析核心、仿真控制器与正式入口整理

- 任务 ID：architecture-followup
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：三部分已完成，AC-F1–AC-F7 验证通过，待 Claude Code 验收
- 依据：[已确认计划](013-architecture-followup-plan.md)（d80ffcb）与用户一次执行三部分、一次验收的授权
- Git 基线：d80ffcb3b28cc200766d2c2610663b1487e52fe6（计划提交）；改动前的结果参照使用 80158d8268b9fc11c317a2d5e3b0dfed0e809ffc
- 审查目标：代码、测试、正式文档、本报告与索引同提交，实际 SHA 由本文件的引入提交确定
- 下一接手者：Claude Code

## 三部分改动

| 范围 | 完成内容 |
| --- | --- |
| F1 | `AnalysisTask._work` 只保留阶段编排；提取准备、预演、搜索域、代价表、候选、自定义路线和收尾函数，修正循环另提取 `_repair_level`。最长函数为 43 行，`_work` 为 27 行（按定义至下一函数计，含空行）。阶段调用顺序与 6 处直接 `await checkpoint` 保持不变，没有新增阶段、强制让出或发布调用 |
| F2 | `SceneAnalysis.analyse / custom_route` 统一调用 `create_task(...).run()`；删除原同步静态流程与 `AnalysisSearch.search / reverse / weakest`，保留堆、不可达常量、路径重建、follow 与 loopless。删除 A2 的两版搜索对拍及只服务它的 Budget；线程套件中同实现重复自比的同步静态断言也删除，线程 / 按步对比、独立穷举和真实内核回放保留 |
| F3 | `AnalysisObjective.key` 使用 `coefficients()`，原默认分支和极小值分支的运算结果逐位不变；新增 8 种风险代价 × 4 个风险值 × 4 个时间值的原公式字节对照，包括最小正数、阈值两侧、默认值与范围上界 |
| F4 | AnalysisWorker 的 `start_thread` 为公共 Callable，正常调用 Thread.start，测试可注入 ERR_CANT_CREATE。失败时发布带「无法启动分析线程」诊断的终态；控制器照常完成、解锁面板，未启动线程不进入 join 列表。核心与真实输入 UI 均补回归 |
| F5 | 删除 `AnalysisTimelineCache.store()` 解锁前的多余空行 |
| F6–F9 | 新增静态常驻 `SimulationController` 及 uid，迁入启动、拒绝、暂停、停止、提交动作、每帧推进、日志和退役连接回收。EditorContext 保留仿真引用、端口、三个仿真信号及原编辑锁判断；不再有运行生命周期函数或 `_process`。新增通用的 project_changing / active_document_changing 状态信号，Workspace 将其连到控制器，保持切换前先停止的顺序；动作按钮发出请求信号，暂停 / 停止动作直接调控制器，网关启动 / 拒绝经 setup 注入 Callable |
| F10 | 主场景改为 `editor/application.tscn`。预览测试实际加载配置的正式主场景，检查项目管理页可见且没有创建项目，再单独验证预览的 v10 目录与保存重开。dump_tree 默认显式加载预览（仍支持 --scene），shot_scene 的 --startup 显式加载预览；F5、F6 与命令行说明同步 |

仿真迁移另做逐函数核对：移出的 9 个方法只增加 context 访问前缀，方法体其余部分与 80158d8 相同。控制器在静态场景中的位置仍在网关之前，沿用原每帧推进顺序与处理模式。

## 验收证据

| AC | 实际结果 | 状态 |
| --- | --- | --- |
| AC-F1 | 改动前后 109 份完整结果、每个版本 102,322,052 字节，全部逐字节相同 | 已完成 |
| AC-F2 | 同步静态流程与三项同步搜索已删除，editor / tests / tools 无残留引用；局部 analysis 套件 5,047 项断言通过，保留独立穷举与内核回放 | 已完成 |
| AC-F3 | 最长函数 43 行；阶段调用、直接检查点数量相同，analysis_ui 的 headless / native 阶段回归均通过 | 已完成 |
| AC-F4 | 核心失败终态 / 无待回收线程断言通过；headless / native 真实按钮启动失败后可读提示、退出 running、恢复运行按钮，UI 各 7 项断言通过 | 已完成 |
| AC-F5 | EditorContext 无运行方法与 `_process`，面板无控制器依赖；simulation_ui、simulation_phase_2_ui、sim_interface_ui、gateway_launcher_ui、signal_gateway_ui 等 headless / native 全部通过；pysim 704 项（含真实对拍）通过 | 已完成 |
| AC-F6 | 架构、开发与 AGENTS 已同步，受保护目录差异为空；完整 native 共 123 项 PASS，0 失败 | 已完成 |
| AC-F7 | 正式入口实际启动 / 独立预览保存重开通过；dump_tree 默认预览与显式正式场景均运行成功，shot_scene 通过解析检查且 --startup 显式指向预览；启动说明已同步 | 已完成 |

### 完整结果的生成与比较

在 `.godot/architecture-followup/base/` 建立 80158d8 的 detached worktree，保留供复审，不在本次交付前清理。改动前先完整生成一次，结束后才运行局部验证；局部验证结束后，当前代码再按相同顺序完整生成一次。两边使用同一份 `.godot/architecture-followup/capture.gd`，直接调用公共同步入口，并用 `AnalysisResultWriter` 编码全部结果字段（含事件、轨迹、诊断和复核说明，无排除字段）。

```sh
godot --headless --path .godot/architecture-followup/base \
  -s res://.godot/architecture-followup/capture.gd -- /absolute/sim-front/.godot/architecture-followup/before
godot --headless --path . \
  -s res://.godot/architecture-followup/capture.gd -- /absolute/sim-front/.godot/architecture-followup/after
python3 .godot/architecture-followup/compare.py
```

范围为 seed 20261127 的 50 张质量图低 / 中档共 100 份，seed 20261126 按原消费顺序生成的两张基准低 / 中档共 4 份、40×30 高档 1 份，以及含路线点的动态主任务 / 自定义路线和静态主任务 / 自定义路线共 4 份。原始文件、每份 SHA-256 清单、比较脚本和两份运行日志均在上述目录；比较汇总为 `comparison.json`，109 / 109 份的字节与哈希相同。`structure-audit.json` 记录方法体、阶段与函数长度核对，`after-source.json` 记录开始生成结果时的源码指纹；结果相关源码此后未改。期间仅补强正式入口的实际启动断言，不参与结果计算；`verification-source.json` 记录最终验证使用的源码，标明这一处 UI 测试差异。

### 验证命令与环境

- 资源导入通过；局部 `./tools/verify.sh analysis analysis_thread analysis_thread_ui workspace_preview simulation_ui` 为 6 项 PASS，0 失败，日志 `.godot/architecture-followup/focused.log`。
- 完整 `/usr/bin/caffeinate -di env SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native`：**123 项 PASS（含 45 项 native），0 个失败套件；pysim 704 passed in 170.44s**，含真实 Godot / pysim 和面板链路对拍。主日志 `.godot/architecture-followup/verify-native.log`，套件清单 `verification-summary.json`，完整原始套件日志已复制到 `verification/`；面板对拍摘要另保存在 `gateway-parity-summary.json`。
- 工具检查：`dump_tree.gd` 默认及 `--scene=res://editor/application.tscn` 均退出 0，根分别为 WorkspacePreview / EditorApplication；`shot_scene.gd` 用 `--check-only` 解析成功，--startup 的预览加载路径经代码核对。没有自动执行截图写盘，日志为 `dump-preview.log`、`dump-application.log`、`shot-check.log`。
- `git diff --check` 通过；`git diff 80158d8 -- pysim editor/core/sim editor/core/scene` 为空，交付时再按最终 HEAD 核对。
- Godot 为 `/Applications/Godot.app/Contents/MacOS/Godot`（4.7.2），Node.js 使用 `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node`。完整结果生成与 verify.sh 顺序执行，不并行运行。
- 生成参照和当前结果前均以只读 CGSession 检查确认未锁屏，运行时使用临时 `caffeinate -di`。native 开始前再次确认，pysim 阶段结束前的复查也未锁定。测试只使用自身进程、临时项目 / 设置和空闲端口；没有打开真实浏览器、输出自动截图或关闭用户原有的 Godot 编辑器。
- 真实设置的内容哈希与修改时间前后完全相同，证据为 `.godot/architecture-followup/settings-before.json`、`settings-after.json`。最后验证时的 339 份脚本 / 场景 / 项目配置指纹与交付源码逐份相同；用户原有 Godot 编辑器进程仍在。

## 文档与待审范围

同步了 README 的默认入口 / 预览方式，development 的启动、预览参数入口、版本目录、工具、仿真归属与唯一搜索实现说明，architecture 的阶段编排、线程失败、搜索共用、控制器 / 状态边界与正式入口，以及 AGENTS 的状态 / 控制器边界。scene_format 只更正旧的「F5 开发预览」表述，仍使用原 v10 预览目录，未改格式契约。

测试中除批准删除的两版实现自比外，两个旧的 `context` 仿真调用只改到新公共控制器，不改变断言；预览断言按 F10 更新。未修改内核、pysim、场景模型、算法、协议、导出或计划；未处理 N13、A5、放置 / 帧编辑 / 本机设置迁移等范围外事项。

以上改动以一个 `[Codex][execute]` 提交交 Claude Code 一次验收 AC-F1–AC-F7。不推送；worktree 和 `.godot/architecture-followup/` 产物留待验收后清理。
