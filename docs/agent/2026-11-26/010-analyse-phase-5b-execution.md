# analyse：阶段 5b 只读 Analyse、时间链与断点执行汇报

- 任务 ID：analyse
- 日期：2026-11-26（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 5b 已完成并验证，待 Claude Code 验收
- 依据：用户只授权阶段 5b；[阶段 5 计划](007-analyse-phase-5-plan.md)（0a0dabc，用户确认 D15–D17）；[阶段 5a 验收单](009-analyse-phase-5a-review.md)（787978e）
- Git 基线：sim-front `787978e6a4aa8d28983b55bc231f5c101cde62fe`
- 审查目标：代码、测试、正式文档、本报告和索引同提交；由报告的引入提交确定实际 head，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 实现与可观察结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC5.9 | EditorActions 按模式统一禁用 edits_scene 动作，Context 同时拒绝模型编辑；普通画布手势不改变选择，旧手势 / 放置在进入时取消。Inspector / Node / 场景树不可用，视图与分析工具保留；返回 2D / Script 恢复 | D15 动作、真实快捷键 / 拖动、2D 工具恢复与 Script 编辑；原分析选点 / 路线测试 | 已完成 |
| AC5.10 | SceneDock 静态实例化常驻 AnalysisTimelinePanel；Analyse 中仅时间链和分析页可用，离开按原 Control 引用恢复两侧页签，不重建面板 / 画布 | 原生及 headless 比较相机、纹理、选择、底部页签 / 折叠 / 高度和实例身份 | 已完成 |
| AC5.11 | 按时刻显示起点、PD / CDP、破坏、合并连续等待、预演偏差、终点；显示每一步增加动作完成时刻。结果行同步；运行中、过期、失败或空选择显示说明，无断点 | 真实条目 / 结果行点击和逐步开关，六动作路线合并两次连续等待；失败自定义不入链 | 已完成 |
| AC5.12 | 成功动态路线附带该次真实复核的显示轨迹；按断点取不晚于当前时间的最后帧。入侵者 / 已走未走路线、守卫 / 视野、摄像头、破坏、开关门按实际状态绘制；静态只投影入侵者和破坏 | 独立驱动真实内核，比较 13 个完成前后及中间时刻；原生像素检查 | 已完成 |
| AC5.13 | 条目、前后按钮和 1/60 tick 滑块修改内存游标；任意时间也可回到前后关键项，切路线 / 失效 / 新分析清除断点；不写设置、历史、修改标记、节点或清单 | 真实点击 / 拖动及完整输入、模型、历史、导出、节点原文和清单字节快照 | 已完成 |
| AC5.14 | 1440×900 与 960×600 下条目滚动和控制区可用；中英文使用说明、架构、开发文档及 README 同步 | 完整 `./tools/verify.sh --native`，115 项 PASS | 已完成 |

## 实现口径

- `EditorActions.Action.edits_scene` 是登记处的模式策略，统一供菜单、快捷键和按钮读取；`EditorContext.can_edit()` 在 Analyse 返回 false，模型事务、草稿应用和创建等入口沿用此锁。分析输入仍可改，由 AnalysisController / Panel 使用仿真与任务运行锁。运行仿真先退出 Analyse，再走原运行流程。
- 「显示网格」原本写 Grid.visible。为保留只读视图操作，Analyse 使用临时 MapView.analysis_grid，不写模型 / 历史；离开模式或换地图清除。2D 的原有模型操作不变。本机设置的运行锁仍只看是否正在仿真，避免把 Analyse 当成仿真锁。
- 左侧场景树及 Import、右侧 Inspector / Node 都保留静态实例，仅经 DockTabs 切换启用页；保存 Control 引用而不是变化中的页索引。进入前通过 commit_pending_requested 提交未完成表单，再锁定模型入口。模式信号同步旧控件可编辑状态；时间链通过 seek_requested / steps_requested 发出意图，由 AnalysisController 更新游标和逐步开关，断点信号只刷新游标与画布。
- 新 `AnalysisPlayback` 从路线动作 / 事件生成时间链；同刻条目保持确定顺序，CDP 在对应 PD 项标出。动态还列出实际世界破坏和首次预演偏差；失败候选仍只在原明细中显示。
- `AnalysisTimeline.capture` 新增可选 display 参数，默认 false；仅真实复核启用。增加入侵者位置 / 朝向、在场集合、显示格子、门状态和破坏事件；未变格集合共享只读副本。预演格式和 differs 的原算法不变。成功复核的 `path.trace` 引用帧数组，最终选择 / 合并流程仍取原来的那次复核，不改变候选目标、动作或指标。
- MapScene 缓存所选行与断点的投影。动态帧是内核时刻结束后的状态；动作未完成时留在原格，不插值、不推进内核。静态按完成动作计算位置 / 朝向及破坏。已走亮青、未走暗色，重合段保留两种线宽，浅黄圈标记入侵者。
- `cursor_time`、条目索引、逐步开关及 trace 全部只在内存，不进入 5a 的 AnalysisSettings；结果失效后时间链清空，原结果表 N7、搜索强度 N8 维持前序处置。

## 既有测试调整（仅 D15）

| 文件 | 调整及保留的断言 |
| --- | --- |
| `tests/verify_analyse_mode_ui.gd` | 将「Analyse 可用移动工具 / 放置」改为「禁用并不改图；回到 2D 恢复」；删除最后地图先验证 Analyse 拒绝，再切到 2D 删除。三模式常驻、焦点、草稿与生命周期断言保留 |
| `tests/verify_analysis_ui.gd` | 改角色动作、使结果过期、删除目标和新建第二图前切回 2D，操作后回 Analyse；既有断言未改 |
| `tests/helpers/analysis_rework_cases.gd` | 结果失效和新建测试地图的编辑步骤切到 2D，其余断言保留 |
| `tests/helpers/analysis_dynamic_ui_cases.gd` | 新图、修改 / 撤销 / 重做及失败场景布置在 2D 做，再回 Analyse；仍验证运行中切 2D 不中断，而实际编辑 / 撤销 / 重做取消，既有断言未改 |

`tests/verify_analysis.gd`、`tests/verify_analysis_dynamic.gd`、`tests/verify_analysis_settings.gd` 完全未改。新增 `analysis_timeline_ui`，登记默认与 native；新测试只读取内存像素，不输出截图。

## 验证与偏差

首轮完整验证通过；收尾将断点写入统一到控制器后，对最终源码重新运行完整验证，源码在该轮期间保持不变。以下均为最后一轮结果：

| 命令 / 核对 | 实际结果 |
| --- | --- |
| `SIM_FRONT_NODE="$HOME/.nvm/versions/node/v25.9.0/bin/node" ./tools/verify.sh --native` | 完成，115 项 PASS（含 native 43 项），0 failed suites，脚本成功 |
| `analysis_timeline_ui` | headless 34 项、native 41 项，全部零失败；含实际内核数据、原生像素及表单提交回归 |
| 其他受影响 UI | analyse_mode_ui headless / native 各 59 项；analysis_ui 227 / 235 项；analysis_settings_ui 各 50 项，全部零失败 |
| 原有核心 / 持久化 | analysis 3,834 项、analysis_dynamic 16,366 项、analysis_settings 109 项、project_storage 505 项、editor_state 663 项，全部零失败 |
| pysim 及真实对拍 | 697 passed in 170.19s，已计入完整验证 |
| `git diff --check` | 通过 |
| `git diff 83754cf -- pysim editor/core/sim editor/core/scene` | 交付工作树差异为空；提交后再核对 `83754cf..HEAD` |
| `git diff 787978e -- tests/verify_analysis.gd tests/verify_analysis_dynamic.gd tests/verify_analysis_settings.gd` | 空，三个指定套件完全未改 |
| 阶段 5 计划文件差异 | 空 |
| 屏幕状态 | 完整验证前及结束后均确认 `on_console=1 locked=false` |

环境：macOS、Godot 4.7.2，Node.js v25.9.0 由 SIM_FRONT_NODE 显式指定。完整日志在 `.godot/analyse-phase-5b/verify-native.log`，每套件日志在 `.godot/verification/`；首轮与局部日志也保存在 `.godot/analyse-phase-5b/`，均不入库。

开发中的解析 / 运行错误已修正：GDScript 的保留字改用 cursor_time；测试夹具发布手工复核结果前清除过期状态，结果表点击先滚动到真实可视位置。首次路线分色像素检查被小格中的事件与角色标记覆盖，夹具改用 16×12 格，检查未遮挡的线段，原颜色断言保留；随后原生套件通过。没有放宽核心或持久化断言。

文档同步：中英文使用说明写明只读操作、时间链导航、真实动态 / 静态断点和不存盘；架构说明动作策略、静态页、显示轨迹与采样边界；开发文档登记新套件、独立内核 / 像素比较及旧测试的 D15 调整；README 更新入口。

未修改计划、pysim、仿真内核、场景模型、项目格式、导出或协议。测试使用临时项目和设置、不新增监听端口、不打开浏览器、不操作或关闭用户的 Godot 编辑器。

## 交接

请 Claude Code 审查本报告引入提交的 `787978e..head`，逐项验收 AC5.9–AC5.14，重点核对只读入口一致性、页签恢复、实际选中路线的轨迹，以及门 / 破坏 / 非整数时刻的显示。代码与本报告同提交，不推送；提交后停止等待验收。
