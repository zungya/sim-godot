# logic-rules：阶段 1 返工汇报（R1–R2）

- 任务 ID：logic-rules
- 日期：2026-10-28（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者 / 返工
- 状态：R1–R2 已修复，验证通过，待 Claude Code 复审
- 依据：用户授权「按 docs/agent/2026-10-28/001-logic-rules-phase-1-rework-plan.md 修复 R1–R2」；[返工计划](001-logic-rules-phase-1-rework-plan.md)，交接提交 `ce7493ef655529bc787595754c524817be85816a`；[原计划](../2026-10-27/001-logic-rules-plan.md)（`3e8e6d4`）；[阶段 1 执行汇报](../2026-10-27/002-logic-rules-phase-1-execution.md)（`fbfd00b`）。
- Git 基线：`ce7493ef655529bc787595754c524817be85816a`。
- 审查目标：代码、测试、正式文档与本报告同提交；实际范围为上述基线至本报告的引入提交，由该提交解析实际 head。
- 范围：仅 R1 的 pysim 同步防线与 R2 的测试文案；不实施阶段 2。
- 下一接手者：Claude Code（R1–R2 复审）。

## 修复与证据

| ID | 修复内容 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1 | pysim.logic 显式声明 IMPLEMENTED_TYPES，逐类列出已实现的时机、条件和动作；加载器同时检查 schema 与实现清单，尚未实现的行报 UPDATE_REQUIRED、「pysim 需要更新」，路径到该行 type。新增清单与 schema 逐类相等的测试 | 三类 schema-only 行拒绝测试、实现清单一致性测试；三个独立副本的实际加载 / 默认 pytest 演示均符合预期 | 已修复，待复审 |
| R1 | 从原有分派中提取 execute 公共钩子，保持动作顺序和语义；测试夹具观察实际完成的 accepts / execute 调用，记录 logic_conditions / logic_actions，所有真实 CLI 对拍入口均写入统计。时机仍按实际 rule.cause 记录；完整覆盖要求逐类从 schema 推导 | 局部规则套件 42 项通过；额外验证空 when、未通过条件及短路之后的行不计为运行覆盖，schema 增加类型后覆盖检查会指出 missing | 已修复，待复审 |
| R2 | verify_workspace_preview.gd 的检查说明改为 format version 8，与实际 user://workspace_preview_v8 一致 | 全量验证中的 workspace_preview 套件通过，11 项检查、0 失败 | 已修复，待复审 |

## 未实现类型的临时副本演示

脚本 `.godot/logic-rules-rework/schema_only_demo.py` 将 Python 包复制到各自独立目录，仅改副本的 schema.json，不修改工作区源码或 Godot 登记。通过 PYTHONPATH 选择副本，并断言导入路径确实位于该副本。每次增加一个不在 IMPLEMENTED_TYPES 中的类型（无参数），再执行实际加载及仓库默认 pytest：

| schema 类别 | 临时类型 | 加载诊断路径 | 默认 pytest 结果 |
| --- | --- | --- | --- |
| when | future_when | nodes[3].properties.when[0].type | 退出码 1，由 test_implemented_logic_types_match_schema[when] 检出 |
| conditions | future_conditions | nodes[3].properties.conditions[0].type | 退出码 1，由 test_implemented_logic_types_match_schema[conditions] 检出 |
| actions | future_actions | nodes[3].properties.actions[0].type | 退出码 1，由 test_implemented_logic_types_match_schema[actions] 检出 |

三个加载均为 UPDATE_REQUIRED，消息为「未知或尚未实现的规则类型，pysim 需要更新」。默认测试均明确列出 missing 的临时类型并提示「pysim 需要更新」。默认命令为副本环境下的 `pysim/.venv/bin/python -m pytest -x`（未指定测试文件，使用仓库默认收集目录）。

演示结果在 `.godot/logic-rules-rework/schema-only-demo.log` 与 `schema-only/summary.json`；逐类原始日志为 `schema-only/{when,conditions,actions}-{load,pytest}.log`。这些失败是预期的拒绝演示，临时副本不纳入 Git。

## 验证与范围

- 局部命令：`uv run --project pysim --locked pytest pysim/tests/test_logic.py -x`，42 项通过，9.80 秒；日志 `.godot/logic-rules-rework/logic-tests.log`。
- 最终命令：`./tools/verify.sh --native`，退出码 0。57 个 headless、34 个 native 共 91 个 Godot 套件、10,600 项检查全部通过；资源导入通过，相关日志无 SCRIPT ERROR / ERROR。Python 462 项测试全部通过（161.92 秒，比基线增加 11 项）。日志 `.godot/logic-rules-rework/full-native.log`，汇总 `verification-summary.json`。
- 真实 Godot 对拍：120 个随机、34 个定点会话，308 回合、13,950 条服务端消息逐字节一致。实际覆盖时机 area_enter / area_exit / destroyed / eliminated / enemy_enter / enemy_exit / every / picked_up，条件 actor_carries / actor_faction / actor_is，动作 close / open / signal；关门 blocked / success / unchanged 均覆盖。原始汇总 `.godot/pysim-parity/summary.json`，本轮副本 `.godot/logic-rules-rework/parity-summary.json`。
- 实现清单覆盖三个类别；覆盖统计记录实际调用，不从场景中列出的条件或动作行推断。没有发生的时机、被短路跳过的条件及未执行的动作不能满足完整覆盖检查。无变化的动作仍经过 execute，计为实际调用。
- 更新 Python 仿真与开发文档，说明新增类型时必须同时同步语义 / IMPLEMENTED_TYPES，并补齐从 schema 推导的运行覆盖。schema 副本、格式 / 协议版本、Godot 运行逻辑及 PyTorch 张量布局均未改动。
- 本次没有影响策略输入或张量语义，不另行重跑可选 torch 套件；核心对拍与完整 native 按返工计划执行。
- 变更 Markdown 的 145 个本地链接 / 锚点检查通过（`.godot/logic-rules-rework/links.json`），`git diff --check` 通过。原计划、前序执行汇报与返工计划均保持冻结。

## 交接

请 Claude Code 以本报告的引入提交为 head，聚焦复审 R1–R2：schema 中已登记但未实现的行能否在加载边界拒绝、三类实现清单是否与 schema 一致、覆盖要求是否随 schema 增长，以及条件与动作统计是否来自实际执行。阶段 1 的验收结论由复审记录给出。
