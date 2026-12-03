# 代理交接索引

[文档导航](../README.md) · [共享协作流程](../../.agents/skills/sim-front-workflow/SKILL.md)

需求记录、执行计划、汇报、返工和验收文件统一在日期目录。新记录按写入当日的用户时区归档；旧重构记录按首次纳入 Git 的日期归档，来源见[清理汇报中的归档表](2026-10-14/013-project-cleanup-execution.md#重构归档来源)。流程规则与模板以共享 skill 为准。

## 已撤销的主线：红蓝攻防仿真论文

2026-11-23 用户决定撤销这条主线：程序化直接生成的地图不合适，地图集要换方法收集；潜入类场景可能不适合强化学习，不再强求。下表前 5 个任务的代码已全部移除，两个仓库恢复到主线开始前（sim-front 25a234a、sim-rl 323d326），见[撤销记录](2026-11-23/003-redblue-rollback-claude-fix.md)。这些记录只作历史参考，其中提到的代码和地图已不在当前版本中；原代码可从 Git 历史 sim-front d5ed52b、sim-rl c03d6bc 找回，本地的地图、训练结果和审查产物已按用户确认永久删除。这条主线先保留、不推进，新方向等用户重新规划；当前另开支线任务 [analyse](2026-11-23/004-analyse-plan.md)。

| 步骤 | 内容 | 任务 | 状态 |
| --- | --- | --- | --- |
| 1 | 攻防场景集与程序化生成 | [redblue-scenarios](2026-11-18/001-redblue-scenarios-plan.md) | 已撤销 |
| 1b | 易档可学习性、验证集与评估口径 | [redblue-learnability](2026-11-18/008-redblue-learnability-plan.md) | 已撤销 |
| 2 | 标准接口包装（Gymnasium、PettingZoo） | [standard-envs](2026-11-19/002-standard-envs-plan.md) | 已撤销 |
| 2b | 内核：带种子的随机游走、阵营共享感知 | [wander-faction-perception](2026-11-20/004-wander-faction-perception-plan.md) | 已撤销 |
| 3 | 多智能体与自博弈训练 | [team-selfplay](2026-11-20/013-team-selfplay-plan.md) | 已撤销，阶段 1 的 R1 返工取消 |
| 4–6 及后续 | 批量实验、开源整理、写作、入侵可学习性 | — | 取消 |

## 当前任务

| 任务 | 最新交接 | 状态 |
| --- | --- | --- |
| project-workflow：建立协作流程 | [Claude 修复记录](2026-10-14/019-project-workflow-claude-fix.md) | 验收通过；已补充索引维护、交接前修订与交接后冻结规则 |
| document-organization：文档整理 | [Claude Code 验收单](2026-10-14/015-document-organization-review.md) | 验收通过 |
| project-cleanup：清理重构残留 | [Claude Code 验收单](2026-10-14/016-project-cleanup-review.md) | 验收通过 |
| object-placement：画布工具通用化与 camera、jump、detection 放置 | [Claude 修复记录](2026-10-15/007-object-placement-claude-fix.md)（[阶段 3 验收单](2026-10-15/006-object-placement-review.md)） | 三个阶段全部验收通过，任务完成 |
| event-layer：事件层、门与开发阶段格式规则 | [Claude Code 验收单](2026-10-15/010-event-layer-review.md) | 验收通过，任务完成 |
| object-signals：物品、区域、定时器与信号列表 | [Claude Code 验收单](2026-10-15/013-object-signals-review.md) | 验收通过，任务完成 |
| character：角色、阵营、视野与行动控制 | [阶段 2 验收单](2026-10-15/018-character-phase-2-review.md)（[阶段 1 验收单](2026-10-15/016-character-phase-1-review.md)） | 两个阶段全部验收通过，任务完成 |
| simulation：编辑器内仿真的内核、运行界面与交互规则 | [阶段 2 验收单](2026-10-16/004-simulation-phase-2-review.md)（[阶段 1 验收单](2026-10-16/002-simulation-phase-1-review.md)、[计划](2026-10-15/019-simulation-plan.md)） | 阶段 1–2 全部验收通过；外部接口由 sim-interface 承接 |
| sim-interface：仿真外部接口与编辑器接入 | [阶段 3b 验收单](2026-10-16/009-sim-interface-phase-3b-review.md)（[阶段 3a 验收单](2026-10-16/007-sim-interface-phase-3a-review.md)、[计划](2026-10-16/005-sim-interface-plan.md)） | 阶段 3a–3b 全部验收通过，任务完成 |
| run-polish：运行相关的三项小整理 | [Claude Code 验收单](2026-10-16/012-run-polish-review.md)（[计划](2026-10-16/010-run-polish-plan.md)） | 验收通过，任务完成 |
| behavior-tree：行为树、观测等级与巡逻路线 | [阶段 3 验收单](2026-10-16/023-behavior-tree-phase-3-review.md)（[阶段 2 验收单](2026-10-16/019-behavior-tree-phase-2-review.md)、[阶段 1 复审](2026-10-16/017-behavior-tree-phase-1-review.md)、[计划](2026-10-16/013-behavior-tree-plan.md)、[增补](2026-10-16/021-behavior-tree-phase-3-plan.md)） | 阶段 1–3 全部验收通过，任务完成 |
| interaction-rules：交互规则插件（追逃碰撞抓捕与 fps） | [阶段 2 验收单](2026-10-20/001-interaction-rules-phase-2-review.md)（[阶段 1 验收单](2026-10-19/003-interaction-rules-phase-1-review.md)、[计划](2026-10-19/001-interaction-rules-plan.md)） | 阶段 1–2 全部验收通过，任务完成 |
| python-sim：Python 原生仿真（pysim） | [阶段 3 验收单](2026-10-21/001-python-sim-phase-3-review.md)（[阶段 2 复审](2026-10-20/010-python-sim-phase-2-review.md)、[阶段 1 复审](2026-10-20/006-python-sim-phase-1-review.md)、[计划](2026-10-20/002-python-sim-plan.md)） | 阶段 1–3 全部验收通过，任务完成 |
| logic-rules：规则化的事件与信号（当 / 如果 / 执行） | [阶段 2 验收单](2026-10-28/005-logic-rules-phase-2-review.md)（[阶段 1 复审](2026-10-28/003-logic-rules-phase-1-review.md)、[计划](2026-10-27/001-logic-rules-plan.md)） | 阶段 1–2 全部验收通过，任务完成 |
| signal-gateway：对外信号 signalFormatOut 与监控中间件 | [阶段 2 复审验收单](2026-10-29/008-signal-gateway-phase-2-review.md)（[阶段 2 返工计划](2026-10-29/006-signal-gateway-phase-2-rework-plan.md)、[阶段 1 验收单](2026-10-29/003-signal-gateway-phase-1-review.md)、[计划](2026-10-29/001-signal-gateway-plan.md)） | 阶段 1–2 全部验收通过，任务完成 |
| signal-gateway-polish：signal-gateway 遗留小问题整理 | [阶段 2 验收单](2026-10-30/004-signal-gateway-polish-phase-2-review.md)（[阶段 1 验收单](2026-10-30/002-signal-gateway-polish-phase-1-review.md)、[计划](2026-10-29/009-signal-gateway-polish-plan.md)） | 阶段 1–2 全部验收通过，任务完成 |
| signal-gateway-polish-2：面板刷新、字段同步与归因测试 | [验收单](2026-11-03/001-signal-gateway-polish-2-review.md)（[执行汇报](2026-10-30/006-signal-gateway-polish-2-execution.md)、[计划](2026-10-30/005-signal-gateway-polish-2-plan.md)） | 验收通过，任务完成 |
| signal-gateway-polish-3：突发合批的端到端测试 | [验收单](2026-11-03/004-signal-gateway-polish-3-review.md)（[执行汇报](2026-11-03/003-signal-gateway-polish-3-execution.md)、[计划](2026-11-03/002-signal-gateway-polish-3-plan.md)） | 验收通过，任务完成 |
| gateway-launcher：设置窗口与一键启动监控面板 | [验收单](2026-11-04/003-gateway-launcher-review.md)（[执行汇报](2026-11-04/002-gateway-launcher-execution.md)、[计划](2026-11-04/001-gateway-launcher-plan.md)） | 验收通过，任务完成 |
| gateway-hub：面板中间件成为唯一对外枢纽 | [阶段 2 验收单](2026-11-10/001-gateway-hub-phase-2-review.md)（[阶段 2 执行汇报](2026-11-09/003-gateway-hub-phase-2-execution.md)、[阶段 2 计划](2026-11-09/002-gateway-hub-phase-2-plan.md)、[阶段 1 验收单](2026-11-09/001-gateway-hub-phase-1-review.md)、[计划](2026-11-08/001-gateway-hub-plan.md)） | 阶段 1–2 全部验收通过，任务完成 |
| instruction-docs：中英文使用说明与 formatInput 接口规范 | [执行记录](2026-11-11/001-instruction-docs-execution.md) | 用户直接交办，Claude Code 已完成；待用户审阅 |
| rl-keydoor：钥匙开门示例场景与独立的外部强化学习程序 | [阶段 2 验收单](2026-11-11/006-rl-keydoor-phase-2-review.md)（[阶段 2 执行汇报](2026-11-11/005-rl-keydoor-phase-2-execution.md)、[阶段 1 验收单](2026-11-11/004-rl-keydoor-phase-1-review.md)、[计划](2026-11-11/002-rl-keydoor-plan.md)） | 阶段 1–2 全部验收通过，任务完成；N3–N4 已由 transport-perf 解决，其余遗留项转入 transport-rl-polish |
| transport-perf：传输吞吐优化与协议的机器可读规范 | [阶段 3 验收单](2026-11-13/005-transport-perf-phase-3-review.md)（[阶段 3 返工汇报](2026-11-13/004-transport-perf-phase-3-rework.md)、[阶段 3 返工计划](2026-11-13/003-transport-perf-phase-3-rework-plan.md)、[阶段 3 执行汇报](2026-11-13/002-transport-perf-phase-3-execution.md)、[阶段 2 验收单](2026-11-13/001-transport-perf-phase-2-review.md)、[阶段 1 验收单](2026-11-12/003-transport-perf-phase-1-review.md)、[计划](2026-11-12/001-transport-perf-plan.md)） | 阶段 1–3 全部验收通过，任务完成；遗留项 N1–N10 转入 transport-rl-polish |
| transport-rl-polish：transport-perf 与 rl-keydoor 遗留项整理及文档同步 | [验收单](2026-11-13/008-transport-rl-polish-review.md)（[执行汇报](2026-11-13/007-transport-rl-polish-execution.md)、[计划](2026-11-13/006-transport-rl-polish-plan.md)） | 验收通过，任务完成；sim-rl 为 main 分支（67bd461、Claude 文案修正 45a2f4a） |
| rl-monitor：sim-rl 分包整理与训练监控面板 | [阶段 2 验收单](2026-11-13/014-rl-monitor-phase-2-review.md)（[阶段 2 执行汇报](2026-11-13/013-rl-monitor-phase-2-execution.md)、[阶段 1 验收单](2026-11-13/011-rl-monitor-phase-1-review.md)、[阶段 1 执行汇报](2026-11-13/010-rl-monitor-phase-1-execution.md)、[计划](2026-11-13/009-rl-monitor-plan.md)） | 阶段 1–2 全部验收通过，任务完成（sim-rl 323d326） |
| grid-rl-papers：网格强化学习的架构与网络创新论文整理 | [整理记录](2026-11-13/012-grid-rl-papers-execution.md) | 用户直接交办，Claude Code 已完成；待用户审阅 |
| redblue-scenarios：红蓝攻防场景集与程序化生成（主线第 1 步） | [阶段 2 验收单](2026-11-18/007-redblue-scenarios-phase-2-review.md)（[阶段 2 执行汇报](2026-11-18/006-redblue-scenarios-phase-2-execution.md)、[阶段 1 验收单](2026-11-18/005-redblue-scenarios-phase-1-review.md)、[阶段 1 返工汇报](2026-11-18/004-redblue-scenarios-phase-1-rework.md)、[阶段 1 返工计划](2026-11-18/003-redblue-scenarios-phase-1-rework-plan.md)、[阶段 1 执行汇报](2026-11-18/002-redblue-scenarios-phase-1-execution.md)、[计划](2026-11-18/001-redblue-scenarios-plan.md)） | 已撤销（[撤销记录](2026-11-23/003-redblue-rollback-claude-fix.md)）；撤销前阶段 1–2 验收完成（sim-rl d6bea24），AC11 未达标 |
| redblue-learnability：易档可学习性、验证集与评估口径（主线第 1b 步） | [阶段 2 验收单](2026-11-19/001-redblue-learnability-phase-2-review.md)（[阶段 2 执行汇报](2026-11-18/011-redblue-learnability-phase-2-execution.md)、[阶段 1 验收单](2026-11-18/010-redblue-learnability-phase-1-review.md)、[阶段 1 执行汇报](2026-11-18/009-redblue-learnability-phase-1-execution.md)、[计划](2026-11-18/008-redblue-learnability-plan.md)） | 已撤销（[撤销记录](2026-11-23/003-redblue-rollback-claude-fix.md)）；撤销前阶段 1–2 验收完成（sim-rl 66b6bb5），追逃、据点可学，入侵未达标 |
| standard-envs：Gymnasium 与 PettingZoo 标准接口（主线第 2 步） | [阶段 2 验收单](2026-11-20/003-standard-envs-phase-2-review.md)（[阶段 2 执行汇报](2026-11-20/002-standard-envs-phase-2-execution.md)、[阶段 1 验收单](2026-11-20/001-standard-envs-phase-1-review.md)、[阶段 1 执行汇报](2026-11-19/003-standard-envs-phase-1-execution.md)、[计划](2026-11-19/002-standard-envs-plan.md)） | 已撤销（[撤销记录](2026-11-23/003-redblue-rollback-claude-fix.md)）；撤销前阶段 1–2 验收通过（sim-rl b105c7e） |
| wander-faction-perception：带种子的随机游走与阵营共享感知（主线第 2b 步） | [阶段 3 验收单](2026-11-20/012-wander-faction-perception-phase-3-review.md)（[阶段 3 执行汇报](2026-11-20/011-wander-faction-perception-phase-3-execution.md)、[阶段 2 验收单](2026-11-20/010-wander-faction-perception-phase-2-review.md)、[阶段 2 执行汇报](2026-11-20/009-wander-faction-perception-phase-2-execution.md)、[阶段 1 验收单](2026-11-20/008-wander-faction-perception-phase-1-review.md)、[阶段 1 返工汇报](2026-11-20/007-wander-faction-perception-phase-1-rework.md)、[阶段 1 返工计划](2026-11-20/006-wander-faction-perception-phase-1-rework-plan.md)、[阶段 1 执行汇报](2026-11-20/005-wander-faction-perception-phase-1-execution.md)、[计划](2026-11-20/004-wander-faction-perception-plan.md)） | 已撤销（[撤销记录](2026-11-23/003-redblue-rollback-claude-fix.md)）；撤销前阶段 1–3 验收通过（sim-front ed3fb5e，sim-rl c03d6bc） |
| team-selfplay：蓝方团队学习与自博弈训练（主线第 3 步） | [阶段 1 返工计划](2026-11-23/002-team-selfplay-phase-1-rework-plan.md)（[阶段 1 执行汇报](2026-11-23/001-team-selfplay-phase-1-execution.md)、[计划](2026-11-20/013-team-selfplay-plan.md)） | 已撤销（[撤销记录](2026-11-23/003-redblue-rollback-claude-fix.md)）；阶段 1 的 R1 返工取消，阶段 2–3 不再执行 |
| redblue-rollback：撤销红蓝攻防主线的全部代码 | [Claude 修复记录](2026-11-23/003-redblue-rollback-claude-fix.md) | 用户直接交办，已完成：代码恢复并通过验证（sim-rl 39d9f98），Git 之外的本地数据已按用户确认永久删除 |
| analyse：Analyse 模式与单入侵者脆弱路径分析（支线） | [阶段 5b 验收单](2026-11-26/011-analyse-phase-5b-review.md) · [阶段 5a 验收单](2026-11-26/009-analyse-phase-5a-review.md) · [阶段 5 计划](2026-11-26/007-analyse-phase-5-plan.md)（[阶段 5b 执行汇报](2026-11-26/010-analyse-phase-5b-execution.md)、[阶段 5a 执行汇报](2026-11-26/008-analyse-phase-5a-execution.md)） · [阶段 4b 验收单](2026-11-26/006-analyse-phase-4b-review.md) · [阶段 4a 验收单](2026-11-26/004-analyse-phase-4a-review.md) · [阶段 4 计划修订](2026-11-25/007-analyse-phase-4-plan-revision.md)（[阶段 4b 执行汇报](2026-11-26/005-analyse-phase-4b-execution.md)、[阶段 4a 返工汇报](2026-11-26/003-analyse-phase-4a-rework.md)、[阶段 4a 返工单](2026-11-26/002-analyse-phase-4a-rework-plan.md)、[阶段 4a 执行汇报](2026-11-26/001-analyse-phase-4a-execution.md)、[阶段 4a 执行核对](2026-11-25/006-analyse-phase-4a-execution.md)、[阶段 4 计划](2026-11-25/005-analyse-phase-4-plan.md)、[阶段 3 验收单](2026-11-25/004-analyse-phase-3-review.md)、[阶段 3 第二轮返工汇报](2026-11-25/003-analyse-phase-3-rework-2.md)、[第二轮返工计划](2026-11-25/002-analyse-phase-3-rework-plan-2.md)、[阶段 3 返工汇报](2026-11-25/001-analyse-phase-3-rework.md)、[阶段 3 返工单](2026-11-24/006-analyse-phase-3-rework-plan.md)、[阶段 3 执行汇报](2026-11-24/005-analyse-phase-3-execution.md)、[阶段 2 验收单](2026-11-24/004-analyse-phase-2-review.md)、[计划](2026-11-23/004-analyse-plan.md)） | 阶段 1–5 已验收（sim-front fe40720：只读 Analyse、时间链与断点，AC5.9–AC5.14 通过）；N7、N8、N10 已在 analyse-polish 中完成 |
| navigation-perf：守卫寻路与视野提速（行为不变，同步 pysim） | [验收单](2026-11-26/015-navigation-perf-review.md) · [计划](2026-11-26/012-navigation-perf-plan.md)（[执行汇报](2026-11-26/014-navigation-perf-execution.md)） | 已验收（sim-front 327231e，AC-N1–AC-N6 通过）：行为逐字节不变，100×100 低档 42→11 秒、中档 108→71 秒，pysim 每 tick 降到 22% |
| analyse-polish：分析打磨（过期与只读提示、走廊分档、高档门槛） | [最终验收单](2026-11-27/010-analyse-polish-final-review.md) · [阶段 2b R2–R4 修复汇报](2026-11-27/009-analyse-polish-phase-2b-claude-fix.md) · [阶段 2b 返工计划](2026-11-27/008-analyse-polish-phase-2b-rework-plan.md) · [阶段 2b 验收单](2026-11-27/007-analyse-polish-phase-2b-review.md) · [阶段 2 计划修订](2026-11-27/005-analyse-polish-plan-revision.md) · [R1 复审与阶段 2 验收单](2026-11-27/004-analyse-polish-phase-2-review.md) · [计划](2026-11-26/013-analyse-polish-plan.md)（[阶段 2b 执行汇报](2026-11-27/006-analyse-polish-phase-2b-execution.md)、[阶段 2 执行汇报](2026-11-27/003-analyse-polish-phase-2-execution.md)、[阶段 1 R1 返工汇报](2026-11-27/002-analyse-polish-phase-1-rework.md)、[阶段 1 返工计划](2026-11-27/001-analyse-polish-phase-1-rework-plan.md)、[阶段 1 执行汇报](2026-11-26/016-analyse-polish-phase-1-execution.md)） | 已验收（sim-front 9c4e566）：过期与只读提示、低 / 中档走廊分档、保留 H2 高档。AC-P15 未达预设门槛（独立验收集「最快」4/28 = 14.29%，门槛 15%），任何一类都没有变差，用户按数据接受；R2–R4 由 Claude Code 修复，用户免去 Codex 复核；N13 经用户确认关闭（分析改到独立线程后不再影响界面，见 [docs-rewrite 计划](2026-12-01/001-docs-rewrite-plan.md)） |
| analyse-risk-cost：分析的两个权重合并为一个「风险代价」 | [验收单](2026-11-30/005-analyse-risk-cost-review.md) · [计划](2026-11-30/001-analyse-risk-cost-plan.md)（[执行汇报](2026-11-30/004-analyse-risk-cost-execution.md)） | 已验收（sim-front f30b9f9，AC-W1–AC-W6 通过）：「风险代价」默认 10，「按勾选」改名「折中」，状态区说明路线合并，项目格式 v10；默认设置下 104 份低 / 中档结果与高档基准逐字节不变 |
| local-cleanup：清理本机遗留的测量产物、副本和旧项目 | [执行记录](2026-11-30/003-local-cleanup-claude-fix.md) · [计划](2026-11-30/002-local-cleanup-plan.md) | 已完成（Claude Code 执行）：删除 330 项共 4,490 MB，另移除 3 个旧 worktree；`.godot/` 从 5.0 GB 降到 374 MB，只留 Godot 缓存、测试输出、验收包生成脚本和 analyse-risk-cost 要用的两份基线；仓库文件未变，`analysis_polish` 通过 |
| architecture-review：Godot 部分架构审查 | [A2、A4 修复记录](2026-11-30/007-architecture-review-claude-fix.md) · [审查记录](2026-11-30/006-architecture-review.md) | 审查完成：分层与约定执行严格，没有需要马上修的问题。A2（两套搜索加随机对拍）、A4（长循环让出约定）已由 Claude 完成；A1（拆出仿真运行）、A3（拆分 `_work`）与 A6（正式主场景）已在 architecture-followup 完成并验收；A5 不动 |
| analyse-thread：分析移到独立工作线程 | [最终验收单](2026-11-30/012-analyse-thread-final-review.md) · [返工计划](2026-11-30/010-analyse-thread-rework-plan.md) · [计划](2026-11-30/008-analyse-thread-plan.md)（[R1 返工汇报](2026-11-30/011-analyse-thread-rework.md)、[执行汇报](2026-11-30/009-analyse-thread-execution.md)） | 已验收（sim-front 34ff070）：分析在专用线程运行，编辑器内耗时从约 180 秒降到约 80 秒，主线程每帧 ≤ 9.5 ms，取消 ≤ 0.31 秒回收，105 组结果逐字节不变；R1 修复后纯计算与改动前相差约 1.2%。N1、N3、N4 已在 architecture-followup 完成并验收，N2 摘要已接受 |
| architecture-followup：架构审查的后续整理 | [验收单](2026-11-30/015-architecture-followup-review.md) · [计划](2026-11-30/013-architecture-followup-plan.md)（[执行汇报](2026-11-30/014-architecture-followup-execution.md)） | 已验收（sim-front 9e18770，AC-F1–AC-F7 通过）：静态分析与搜索只剩一份实现，`_work` 拆为阶段编排，新增 SimulationController 接管仿真运行，主场景改为项目管理页；改动前后 109 份完整结果逐字节相同 |
| docs-rewrite：重新整理项目文档 | [用户确认](2026-12-01/006-docs-rewrite-final-review.md) · [收尾审读](2026-12-01/005-docs-rewrite-final-polish-claude-fix.md) · [第 3 批与汇总](2026-12-01/004-docs-rewrite-batch-3-claude-fix.md) · [第 2 批](2026-12-01/003-docs-rewrite-batch-2-claude-fix.md) · [第 1 批](2026-12-01/002-docs-rewrite-batch-1-claude-fix.md) · [计划](2026-12-01/001-docs-rewrite-plan.md) | 已完成，用户确认（sim-front 7e72cd3）：`docs/agent/` 以外 16 份给人看的文档已改写——开头说明用途，删除任务经过与行话，拆开密段，修正过时内容（清单见各批记录）；机器读取的协议示例原样保留，sim_protocol 验证与 pysim 协议 / 场景测试通过 |
| i18n-polish：中英文界面与前端细节优化 | [最终验收单](2026-12-03/007-i18n-polish-phase-4-review.md) · [阶段 3 验收](2026-12-03/003-i18n-polish-phase-3-review.md) · [阶段 2 验收](2026-12-02/005-i18n-polish-phase-2-review.md) · [阶段 1 验收](2026-12-02/001-i18n-polish-phase-1-review.md) · [计划](2026-12-01/007-i18n-polish-plan.md)（[阶段 4 R8 返工汇报](2026-12-03/006-i18n-polish-phase-4-rework.md)、[阶段 4 返工计划](2026-12-03/005-i18n-polish-phase-4-rework-plan.md)、[阶段 4 执行汇报](2026-12-03/004-i18n-polish-phase-4-execution.md)、[阶段 3 返工汇报](2026-12-03/002-i18n-polish-phase-3-rework.md)、[阶段 3 返工计划](2026-12-03/001-i18n-polish-phase-3-rework-plan.md)、[阶段 3 执行汇报](2026-12-02/006-i18n-polish-phase-3-execution.md)） | 已验收（sim-front 552b493，AC-E1–AC-E5、AC-I1–AC-I7、AC-U1–AC-U4、AC-P1、AC-G1 通过）：协议、schema、命令行与登记标签固定英文；编辑器与监控网页提供 English / 简体中文，默认英文；浏览器式地图页签、统一字号、纯黑底图、强度「?」说明。N5、N6、N10 留作以后 |
| analyse-destroy-route：分析按场景判断能否破坏，路线显示改为连续线 | [验收单](2026-12-03/010-analyse-destroy-route-review.md) · [计划](2026-12-03/008-analyse-destroy-route-plan.md)（[执行汇报](2026-12-03/009-analyse-destroy-route-execution.md)） | 已验收（sim-front b232575，AC-D1–AC-D5、AC-R1–AC-R2、AC-G1–AC-G2 通过）：能否破坏由场景决定，PD 规则只计风险；推演路线为等宽圆角的连续线。同一批墙可破时新旧代码耗时相同、结果相同，汇报中的倍率来自可破墙数量不同；不涉及 Python 仿真。N1 留作以后 |
| portability：准备 Windows 与 macOS 导出包，面板与 pysim 适配 Windows | [文字修正](2026-12-03/014-portability-claude-fix.md) · [验收单](2026-12-03/013-portability-review.md) · [计划](2026-12-03/011-portability-plan.md)（[执行汇报](2026-12-03/012-portability-execution.md)） | 已验收（sim-front 2765353，AC-P1–AC-P3、AC-W1–AC-W2、AC-D1、AC-G1 通过）：Mac 上用 `tools/package.py` 生成 Windows x86_64 与 macOS universal 两个包，pysim 放在程序旁；面板在 Windows 上的中断处理与进程树停止、默认目录和 uv 提示已修复；导出保留文本资源以绕过 4.7.2 的二进制转换问题。Windows 实际运行留到迁移时；N1、N2 已按用户要求修正并重建两个包，N3（bundle ID）留作以后 |

## 历史任务：refactor

阶段 0–9 已验收结束。以下资料解释当时的设计和问题处置，后续开发以正式说明为准；旧评审中的问题结合后续返工与复审阅读。

[目标设计](2026-10-12/001-refactor-design.md) · [阶段计划](2026-10-12/002-refactor-plan.md)

| 阶段 | Codex 实施 / 返工汇报 | Claude 验收 / 返工意见 |
| --- | --- | --- |
| 0 | [汇报](2026-10-12/003-refactor-phase-0-execution.md) | [评审](2026-10-12/005-refactor-phase-0-1-review.md) |
| 1 | [汇报](2026-10-12/004-refactor-phase-1-execution.md) | [评审](2026-10-12/005-refactor-phase-0-1-review.md) |
| 2 | [汇报](2026-10-12/006-refactor-phase-2-execution.md) | [评审](2026-10-12/007-refactor-phase-2-review.md) |
| 3 | [汇报](2026-10-12/008-refactor-phase-3-execution.md) | [评审](2026-10-13/001-refactor-phase-3-review.md) |
| 3b | [汇报](2026-10-13/002-refactor-phase-3b-execution.md) | [评审](2026-10-13/003-refactor-phase-3b-review.md) |
| 4a | [汇报](2026-10-13/004-refactor-phase-4a-execution.md) | [评审](2026-10-13/005-refactor-phase-4a-review.md) |
| 4 | [汇报](2026-10-13/006-refactor-phase-4-execution.md) | [评审](2026-10-13/007-refactor-phase-4-review.md) |
| 5 | [汇报](2026-10-14/002-refactor-phase-5-execution.md) | [评审](2026-10-14/003-refactor-phase-5-review.md) |
| 6 | [汇报](2026-10-14/004-refactor-phase-6-execution.md) | [评审](2026-10-14/005-refactor-phase-6-review.md) |
| 7 | [汇报](2026-10-14/006-refactor-phase-7-execution.md) | [评审](2026-10-14/007-refactor-phase-7-review.md) |
| 8 | [汇报](2026-10-14/008-refactor-phase-8-execution.md) | [评审](2026-10-14/009-refactor-phase-8-review.md) |
| 9 | [汇报](2026-10-14/010-refactor-phase-9-execution.md) | [评审](2026-10-14/011-refactor-phase-9-review.md) |

## 日期目录

| 日期 | 记录内容 |
| --- | --- |
| [2026-10-12](2026-10-12/) | 重构目标与阶段计划、阶段 0–3 的早期交接 |
| [2026-10-13](2026-10-13/) | 阶段 3 评审、3b、4a 与 4 的交接 |
| [2026-10-14](2026-10-14/) | 阶段 5–9 的交接、协作流程配置、文档整理、项目清理及三项验收、对象放置计划与阶段 1 执行 |
| [2026-10-15](2026-10-15/) | object-placement 阶段 1–3 的执行、返工与验收；event-layer 计划、执行与验收；object-signals 计划、执行与验收；character 计划与阶段 1–2 的执行、验收；simulation 计划 |
| [2026-10-16](2026-10-16/) | simulation 阶段 1–2 的执行与验收；sim-interface 计划与阶段 3a–3b 的执行、验收；run-polish 计划、执行与验收；behavior-tree 计划、阶段 1 执行 / 返工 / 验收，阶段 2 执行、验收与文档修正，阶段 3 计划增补、执行与验收 |
| [2026-10-19](2026-10-19/) | interaction-rules 计划、阶段 1 执行与验收、阶段 2 执行 |
| [2026-10-20](2026-10-20/) | interaction-rules 阶段 2 验收；python-sim 计划、阶段 1–2 的执行、返工与复审、阶段 3 执行 |
| [2026-10-21](2026-10-21/) | python-sim 阶段 3 验收 |
| [2026-10-27](2026-10-27/) | logic-rules 计划与阶段 1 执行 |
| [2026-10-28](2026-10-28/) | logic-rules 阶段 1 的验收、返工与复审，阶段 2 执行与验收 |
| [2026-10-29](2026-10-29/) | signal-gateway 计划、阶段 1 执行与验收、文档残留修复、阶段 2 执行、验收、R1–R2 返工与复审；signal-gateway-polish 计划 |
| [2026-10-30](2026-10-30/) | signal-gateway-polish 阶段 1 执行与验收、阶段 2 执行与验收；signal-gateway-polish-2 计划与执行 |
| [2026-11-03](2026-11-03/) | signal-gateway-polish-2 验收；signal-gateway-polish-3 计划、执行与验收 |
| [2026-11-04](2026-11-04/) | gateway-launcher 计划、执行与验收 |
| [2026-11-08](2026-11-08/) | gateway-hub 计划、阶段 1 执行、返工计划与返工 |
| [2026-11-09](2026-11-09/) | gateway-hub 阶段 1 复审与验收、阶段 2 计划与执行 |
| [2026-11-10](2026-11-10/) | gateway-hub 阶段 2 验收 |
| [2026-11-11](2026-11-11/) | instruction-docs 执行；rl-keydoor 计划、阶段 1–2 执行与验收 |
| [2026-11-12](2026-11-12/) | transport-perf 计划、阶段 1 执行与验收、阶段 2 执行、返工计划与返工 |
| [2026-11-13](2026-11-13/) | transport-perf 阶段 2 复审与验收、阶段 3 执行、返工计划、返工与复审验收；transport-rl-polish 计划、执行与验收；rl-monitor 计划、阶段 1–2 执行与验收；grid-rl-papers 论文整理 |
| [2026-11-18](2026-11-18/) | redblue-scenarios 计划、阶段 1 执行、返工与复审验收、阶段 2 执行与验收；redblue-learnability 计划、阶段 1 执行与验收、阶段 2 执行；红蓝攻防论文主线 |
| [2026-11-19](2026-11-19/) | redblue-learnability 阶段 2 验收与任务收尾；standard-envs 计划与阶段 1 执行 |
| [2026-11-20](2026-11-20/) | standard-envs 阶段 1 验收、阶段 2 执行与验收；wander-faction-perception 计划、阶段 1 执行、返工与验收、阶段 2–3 执行与验收；team-selfplay 计划 |
| [2026-11-23](2026-11-23/) | team-selfplay 阶段 1 执行与返工计划；撤销红蓝攻防主线（redblue-rollback）；analyse 计划、阶段 1 执行与验收 |
| [2026-11-24](2026-11-24/) | analyse 阶段 2 执行、返工与复审验收；阶段 3 与 N1–N4 执行汇报及返工计划 |
| [2026-11-25](2026-11-25/) | analyse 阶段 3 R1–R7 返工汇报与复审，第二轮返工计划、R8 返工汇报与阶段 3 验收；阶段 4 动态规则计划、4a 执行核对（B1）与阶段 4 计划修订 |
| [2026-11-26](2026-11-26/) | analyse 阶段 4a 启发式动态分析核心、内核复核、分档搜索与正式测量执行汇报；R1–R3 返工计划、返工汇报与阶段 4a 验收；阶段 4b 动态界面执行汇报与验收；阶段 5 计划，5a 分析设置持久化执行汇报与验收；5b 只读 Analyse、时间链与断点执行汇报与验收；navigation-perf 计划、执行汇报与验收，analyse-polish 计划与阶段 1 执行汇报（11 月 27 日交付） |
| [2026-11-27](2026-11-27/) | analyse-polish 阶段 1 R1 返工与复审；阶段 2 高档修正、原门槛未达标与审查；保留高档的阶段 2b 修订，N14–N16、H0–H3 参数选择和独立验收停止交接；阶段 2b 验收（门槛差 1 张，用户接受高档）、R2–R4 返工计划与 Claude 修复，最终验收 |
| [2026-11-30](2026-11-30/) | analyse-risk-cost 计划、执行汇报与验收（风险代价、折中、路线合并说明及项目 v10）；local-cleanup 本机清理计划与执行记录；Godot 部分架构审查及 A2、A4 修复；analyse-thread 计划、执行、R1 返工与最终验收；architecture-followup 计划、执行与验收 |
| [2026-12-01](2026-12-01/) | docs-rewrite 计划、三批执行、收尾审读与用户确认（重新整理项目文档）；N13 关闭；i18n-polish 计划、阶段 1 执行、返工计划与返工汇报 |
| [2026-12-02](2026-12-02/) | i18n-polish 阶段 1 复审与验收；阶段 2 执行汇报、返工计划、R3–R4 返工汇报与复审验收；阶段 3 执行汇报 |
| [2026-12-03](2026-12-03/) | i18n-polish 阶段 3 审查与返工计划、R5–R7 返工汇报与复审验收；阶段 4 执行汇报、返工计划、R8 返工汇报与最终验收（任务完成）；analyse-destroy-route 计划、执行汇报与验收；portability 计划、执行汇报、验收与文字修正 |
