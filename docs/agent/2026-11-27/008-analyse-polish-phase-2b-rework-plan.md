# analyse-polish：阶段 2b 返工计划（R2–R4）

- 任务 ID：analyse-polish
- 日期：2026-11-27（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：返工。用户改为由 Claude Code 在本会话内修复 R2–R4，修复后交 Codex 独立复核
- 依据：
  - [阶段 2b 验收单](007-analyse-polish-phase-2b-review.md)（82dd088）：AC-P15(c) 未达标，R2–R4；
  - [阶段 2 计划修订](005-analyse-polish-plan-revision.md)（28e8df7）；
  - [阶段 2b 执行汇报](006-analyse-polish-phase-2b-execution.md)（37ef6fe）；
  - 用户指令，按时间顺序：
    1. 「选A，写返工单吧，副本也清掉」；
    2. 「这次直接交给你修复吧，在该会话内修复好了。」
- Git 基线：代码 sim-front 37ef6fe3b254bdabac2c7f0487261b73fb920966；本计划所在提交见交接回复
- 下一接手者：Claude Code（修复者），之后 Codex（独立复核）

## 用户决定

- **选 A：** 接受高档，保留 H2（8 / 5 / 5 / 5）。
- **门槛：** AC-P15(c) 未达标的结论保留，记为「未达预设门槛，用户按数据接受」：独立验收集「最快」4/28 = 14.29%，门槛 15%。门槛本身不改写。
- **不再测：** 不重跑调参集、验收集、追击集和其他规模测量，不改 HIGH_* 常量。
- **收尾：** R2–R4 复审通过后，本任务验收结束。

## 返工范围

只修 R2–R4。N13 照旧不做；`pysim`、`editor/core/sim`、`editor/core/scene` 不改。

### R2：回退时高档多出一条错误提示

- **位置：** `editor/core/analysis/task.gd:220-222`。
- **问题：** 最窄走廊仍超过规模上限时，走廊留下的 `scale` 必然大于 3000 万。高档仍用它算保留条数，总会追加「高档走廊保留条数已按 8000 万规模上限降为 1」（或 2）。这时根本不跑走廊搜索。
- **要求：** 退回插入等待时，高档不计算走廊保留条数、不追加这条提示。
- **验收：** `analysis_polish_high` 的回退用例核对中、高档的提示完全相同。

### R3：说明文字

- **强度说明（`editor/ui/panels/analysis_panel.tscn:160`）：** 「本机样本耗时约为中档 5–9 倍，单图差异较大」改为「耗时约为中档的 5–9 倍，单图可能更多」。
- **中文使用说明（`docs/instruction/usage.zh.md:117`）：**
  - 原文：「本次同机样本与基准的高档耗时约为中档 5–9 倍，单图差异可能更大。高档允许等待更久：40×30 的自动时限基准上限为 10 分钟，100×100 为 60 分钟；实际耗时因地图而异，进行中仍可取消。」
  - 改为：「高档耗时约为中档的 5–9 倍，单图可能更多；例如 40×30 的地图约 1 分钟，100×100 约 7–10 分钟，进行中可以取消。」
- **英文使用说明（`docs/instruction/usage.en.md:119`）：**
  - 原文：从「On this machine, the measured datasets…」到「…cancellation remains available.」。
  - 改为：「High takes roughly 5–9 times as long as medium, and some maps take longer: for example, about 1 minute on a 40×30 map and 7–10 minutes on a 100×100 map. Analysis can be cancelled at any time.」
- **架构文档（`docs/architecture.md:267-269`）：** 两段移入「启发式动态分析核心（阶段 4a）」一节，只写现状：
  - 去掉「阶段 2b 按固定调参规则选定 H2」这类任务经过；
  - 写明四个常量的值和含义；
  - 写明两次复制前的让出，以及 R4 的分段让出。
- **验收：** 文字核对；`analysis_polish_ui` 的说明断言仍通过。

### R4：每层末尾清空标签不让出

- **位置：** `editor/core/analysis/temporal_search.gd:127-128`。验收单写成 125–126，那是 425d171 的行号，在此更正。
- **问题：** 清空循环的耗时与「活跃状态数 × 宽度」成正比，中途不让出。
  - 按 004 的实测和本次两档最长帧推算，宽度 8、活跃状态约 3.5 万时，最长一帧约 12.8 ms；
  - 100×100 这类图，时间上限不超过约 215 tick 时，高档宽度就是 8；
  - 触发还要活跃状态多。基准图的起点在角上，宽度 8 时活跃状态最多约 2.3 万，不会触发；起点在图中部、时间上限宽松时会触发。
- **要求：** 清空循环每处理固定数量的状态检查一次截止时间并让出，例如每 256 个，与同文件其他循环一致；被取消时直接返回。结果不变。
- **验收：** 见下节第 2–4 项。

## 验证

顺序进行，不并行，共约 20 分钟。

1. **测试：** `./tools/verify.sh --native analysis_dynamic analysis_polish analysis_polish_high analysis_polish_ui analysis_ui`。
2. **低、中档逐字节不变：**
   - 用测量工具重新生成 50 张质量图（`quality --levels=low,medium --snapshot-root=…`）和两张基准（`benchmark small|large low|medium --snapshot=…`）的完整结果；
   - 104 份的 SHA-256 与 `.godot/analyse-polish-2b/equivalence.json` 相同。清单记录的是 425d171 的结果，其中中档也与 d86aebe 相同。
3. **高档结果不变：** `benchmark small high` 与 `.godot/analyse-polish-2b/final/benchmark-small-high.json` 相同。比较时排除以下字段：
   - `wall_usec`、`timings_usec`；
   - 各 `max_*_usec` 与 `max_*_phase`；
   - `memory_peak_bytes`；
   - `revision`、`source_hashes`。
4. **宽度 8 的单帧：** 基准图测不出这个问题（见 R4），改用 `.godot/` 下的探针，不改测量工具：
   - 场景：100×100 空地图，入侵者在中央，一个摄像头规则，手动时间上限 215 tick。这时宽度为 8，全图约 4 万个状态同时活跃；
   - 修复前、后各跑一次高档。结果须显示保留 8 条、未使用走廊；
   - 修复后最长普通一帧 ≤ 12 ms，并汇报所在阶段；
   - 两次的路线结果相同。
5. **差异检查：** `git diff --check` 通过；`git diff 37ef6fe -- pysim editor/core/sim editor/core/scene` 为空。

不需要完整的 `./tools/verify.sh --native`：37ef6fe 已完整通过，本次只改上述文件。

## 测量副本清理

用户要求清掉测量副本，已在写本计划前完成：

- **已删除：** 执行者的 6 个 git worktree（`.godot/analyse-polish-2b/` 下的 base425、based86、H0–H3，约 380 MB），用 `git worktree remove --force` 删除。
- **已保留：**
  - 低、中档基线：`precheck/` 的 104 份完整结果，我逐份核对过，与 `equivalence.json` 的哈希相同；
  - H0–H3 的逐图调参结果：移到 `tuning/H0`–`tuning/H3`；
  - 最终测量：`final/`，以及顺序日志、选参、验收标记和门槛审计。
- **未动：** 之前任务留下的 3 个 worktree，即 `.godot/analyse-polish-phase2/baseline`、`.godot/analyse-polish-stage1/baseline`、`.godot/navigation-perf/baseline`。

## 交接

- **修复者：** 用户把 R2–R4 直接交给 Claude Code，在本会话内修复。范围同上文，只修 R2–R4。写修复汇报，以 `[Claude][fix]` 提交代码、汇报并同步 `docs/agent/README.md`。
- **约束：** 不打开真实浏览器，不写真实设置，使用空闲端口，不关闭用户的 Godot 编辑器；运行 native 和测量前确认屏幕未锁定。
- **复核：** 三项都改变代码或界面行为，按流程交 Codex 独立复核，以 `[Codex][review]` 留记录。之后 Claude Code 写阶段 2b 最终验收，AC-P15 记为「未达标，用户接受」，本任务结束。
