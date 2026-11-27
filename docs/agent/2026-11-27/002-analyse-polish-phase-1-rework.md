# analyse-polish：阶段 1 R1 返工汇报

- 任务 ID：analyse-polish
- 日期：2026-11-27（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：R1 已修复，待 Claude Code 复审
- 依据：[返工计划](001-analyse-polish-phase-1-rework-plan.md)，交接提交 `e73ac8d`；用户授权先修 R1，再单独执行阶段 2。
- Git 基线：`e73ac8d`。
- 审查目标：仅 Controller 提示、真实输入回归、本报告和索引，与本报告同提交；实际 head 由本报告引入提交确定。
- 下一接手者：Claude Code，先复审 R1，再验收后续独立的阶段 2 提交。

## 完成与证据

| ID | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1.1 | `document_edited` / `document_replaced` 在既有 `invalidate()` 后按 `AnalysisState.stale` 选提示。首次分析被修改 / 重载时提示“分析已取消，请开始分析”，不含“过期” | analysis_polish_ui 新建无结果地图，真实点击开始、切回 2D、Inspector 输入名称再回 Analyse；核对任务取消、无晚到结果、状态文字和表格颜色 | 已完成 |
| R1.2 | 有过结果时保持原“结果已过期”文字。未新增状态，取消、清空结果、失效与灰显逻辑不改 | 同一用例先实际得到成功结果，再重新开始动态分析，通过 Inspector 编辑中断；核对 stale 与灰显 | 已完成 |
| RC | 返工范围仅 Controller 两处提示、analysis_polish_ui、报告和索引 | 完整 native 验证及差异检查 | 已完成 |

## 验证

局部命令 `./tools/verify.sh --native analysis_polish_ui` 退出 0：headless 22 / native 23 checks，0 failures；日志 `.godot/analyse-polish-stage1/r1-local.log`。新回归通过真实控件提交地图名称，未模拟信号或调用取消函数代替用户流程。测试临时地图、项目和设置均由 UIFixture 管理。

完整命令：`SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native`。退出 0：119 项 PASS，其中 44 项 native；pysim 704 passed in 167.03s。日志 `.godot/analyse-polish-phase2/r1-native.log`。运行前及运行中确认屏幕未锁定；真实设置内容和 mtime 指纹前后相同。`git diff --check` 通过，`git diff e73ac8d -- pysim editor/core/sim editor/core/scene` 为空。无浏览器、真实设置写入或用户 Godot 编辑器操作。

## 交接

仅 R1 返工，无需求或范围变更。计划不改，不推送。本报告与返工代码同提交；阶段 2 另写汇报、另行提交。
