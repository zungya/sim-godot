# analyse-polish：最终验收

- 任务 ID：analyse-polish
- 日期：2026-11-27（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过，任务验收结束。AC-P15 未达预设门槛，用户按数据接受；R2–R4 的修复由用户免去独立复核
- 依据：
  - [计划](../2026-11-26/013-analyse-polish-plan.md)（8fc1f06），[阶段 2 计划修订](005-analyse-polish-plan-revision.md)（28e8df7）；
  - [阶段 2b 验收单](007-analyse-polish-phase-2b-review.md)（82dd088），[返工计划](008-analyse-polish-phase-2b-rework-plan.md)（8da6b16），[R2–R4 修复汇报](009-analyse-polish-phase-2b-claude-fix.md)（9c4e566）；
  - 用户指令，按时间顺序：
    1. 「选A，写返工单吧，副本也清掉」；
    2. 「这次直接交给你修复吧，在该会话内修复好了。」；
    3. 「不需要，你直接写验收吧」。
- Git 基线：sim-front 8da6b1676e0c12be9719da717d39715d2ce9707e
- 审查目标：9c4e566827c5cb4462179b4b972b1f5a5e08c53c（R2–R4 的代码、测试、文档、修复汇报与索引同提交）
- 下一接手者：用户（任务已结束；N13 是否安排由用户决定）

## 结论

- **通过：** R2–R4 在 9c4e566 修复并验证，全部关闭。阶段 1、阶段 2、阶段 2b 的验收标准都有了处置，analyse-polish 验收结束。
- **门槛：** AC-P15 未达标，处置为「未达预设门槛，用户按数据接受」。独立验收集「最快」4/28 = 14.29%，门槛 15%，门槛本身没有改写。高档保留 H2 参数（8 / 5 / 5 / 5）。
- **复核：** 按流程，改变行为的修复应由 Codex 独立复核。用户明确免去了这一步，所以 R2–R4 的结论只基于我自己的验证，不是独立审查。

## 审查范围

- **差异：** 8da6b16..9c4e566 共 10 个文件，包括两个分析核心文件、一个测试、分析面板场景、四份文档、修复汇报与索引。我又逐行看了一遍代码和测试的差异。
- **一致性：** 提交里 `task.gd`、`temporal_search.gd` 的 SHA-256，与验证运行开始时记录的哈希相同。验证之后只改过汇报和索引。
- **范围：** `git diff 425d171 9c4e566 -- pysim editor/core/sim editor/core/scene` 为空；`git diff --check` 通过。

## R2–R4

| ID | 结论 | 依据 |
| --- | --- | --- |
| R2 | 通过，关闭 | 只有不退回插入等待时，高档才计算走廊保留条数和提示。回退用例新增断言：中、高档提示完全相同，`analysis_polish_high` 22 项通过 |
| R3 | 通过，关闭 | 已删去「本机样本」「本次同机样本」「On this machine」，以及并不存在的 10 / 60 分钟时限；架构文档的两段已移入「启发式动态分析核心」，只写现状。`analysis_polish_ui` headless 23 项、native 24 项通过 |
| R4 | 通过，关闭 | 清空循环每 256 个状态检查一次截止时间。压力图（100×100、起点在中央、215 tick、宽度 8）上，高档最长普通一帧从修复前实测的 12.32 ms 降到 9.40 ms，修复前后结果指纹相同 |

结果不变：
- 低、中档 104 份完整结果与 425d171 逐字节相同，其中中档也与 d86aebe 相同；
- 40×30 高档基准除耗时类字段外，与 37ef6fe 相同。

## 验收标准的最终处置

| ID | 处置 | 记录 |
| --- | --- | --- |
| AC-P1–AC-P6 | 通过。AC-P2 的 R1 已修复并复审关闭 | [阶段 1 返工计划](001-analyse-polish-phase-1-rework-plan.md)、[阶段 2 验收单](004-analyse-polish-phase-2-review.md) |
| AC-P7 | 通过 | [阶段 2 验收单](004-analyse-polish-phase-2-review.md) |
| AC-P8、AC-P9 | 由计划修订的 AC-P15、AC-P16 替换 | [阶段 2 计划修订](005-analyse-polish-plan-revision.md) |
| AC-P11–AC-P14、AC-P16 | 通过。AC-P11 的 R2 已修复 | [阶段 2b 验收单](007-analyse-polish-phase-2b-review.md)、本单 |
| AC-P15 | 未达标，用户按数据接受。(a)(b)(d) 通过，(c) 4/28 = 14.29% | [阶段 2b 验收单](007-analyse-polish-phase-2b-review.md)、[返工计划](008-analyse-polish-phase-2b-rework-plan.md) |
| AC-P17 | 通过。措辞问题 R3 已修复 | 本单 |
| AC-P10 | 通过：<br>- 完整 `./tools/verify.sh --native` 最后一次在 37ef6fe 通过；<br>- 之后只改了上文所列文件，按返工计划只跑受影响的套件：<br>&nbsp;&nbsp;- headless：analysis_dynamic、analysis_polish、analysis_polish_high、analysis_polish_ui、analysis_ui；<br>&nbsp;&nbsp;- native：analysis_polish_ui、analysis_ui；<br>- 0 个失败套件；<br>- 受保护目录差异为空 | [执行汇报](006-analyse-polish-phase-2b-execution.md)、[修复汇报](009-analyse-polish-phase-2b-claude-fix.md) |

## 遗留与后续

- **N13：** 原有问题：时间上限很大、走到插入等待时，单帧约 16 ms。不在本任务范围内，默认不处理，由用户决定是否另行安排。
- **其他：** 无。N11、N12 在阶段 2 完成，N14–N16 在阶段 2b 完成。
- **本机文件：** `.godot/analyse-polish-2b/` 和 `.godot/analyse-polish-2b-fix/` 下的测量结果与探针都不入库。

## 交接

- **任务：** analyse-polish 验收结束。最终代码为 9c4e566，本验收单提交见交接回复。
- **推送：** 尚未推送，用户要求时经 SSH 推送。
