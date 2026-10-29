# signal-gateway：修复 R1 现行文档残留

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：修复者
- 状态：通过（纯文案修正，核对后关闭）
- 依据：[阶段 1 验收单](003-signal-gateway-phase-1-review.md)的 R1
- Git 基线：2693718b98b271198b7c16d9c7733985e4043830（阶段 1 验收提交）
- 审查目标：本记录与修改同一提交
- 下一接手者：用户（可向 Codex 下达阶段 2 执行指令）

## 对应问题与接手理由

R1：阶段 1 把版本升为 9 / 9 / 8 / 5 并删除了 noticeCli、signalCli，但几处现行文档仍写旧版本号或已删除通道的中文名称。修正只改说明文字，不改代码行为、数据或测试，按 skill「纯文案 / 排版修正可以核对后记录关闭」由审查者直接处理。

## 修复结果

- `README.md`：规则动作「可开关门、输出终端文字或自定义信号」改为「可开关门，或向对外信号通道发送固定字段的信号」。
- `docs/architecture.md`：「场景导出为 v7，节点 / 项目为 v8」改为 v8 与 v9。
- `docs/scene_format.md`：缺失属性补默认值的规则由「v8 磁盘」改为「当前版本 v9 的磁盘节点」。
- `docs/interaction_rules.md`：「节点 / 项目为 v8」「sim-scene 为 v7」改为 v9、v8。
- `docs/development.md`：「八个规则定点……自定义信号」改为九个规则定点，并写明对外信号的多通道、空 / 多字段与字段顺序。
- `docs/python_sim.md`：「新增八个规则定点」改为九个，信号覆盖写明多通道与空 / 多字段。
- `pysim/src/pysim/protocol.py`：模块说明的 sim-protocol v3 改为 v5。

## 验证与结论

- 修正后在现行文档、pysim 源码与 tools 中检索旧版本号、「终端文字」「自定义信号」、noticeCli / signalCli 与「八个规则定点」，没有残留。roadmap 中「规则阶段 1 已实现……终端与自定义信号」是历史叙述，紧接着说明 signal-gateway 已统一为 signalFormatOut，保留不改。
- `uv run --project pysim --locked pytest pysim/tests/test_protocol.py`：6 项通过（模块说明的修改不影响行为）。
- 本次改动的 Markdown 与验收单、索引的本地链接和锚点全部有效；`git diff --check` 通过。

纯文案修正，无需 Codex 独立复核，R1 关闭。signal-gateway 阶段 1 验收完成；阶段 2 待用户向 Codex 下达执行指令。
