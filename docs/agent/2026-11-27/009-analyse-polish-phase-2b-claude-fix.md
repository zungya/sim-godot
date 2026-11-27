# analyse-polish：阶段 2b R2–R4 修复汇报

- 任务 ID：analyse-polish
- 日期：2026-11-27（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：修复者
- 状态：已修复并验证，待 Codex 独立复核
- 依据：
  - [阶段 2b 返工计划](008-analyse-polish-phase-2b-rework-plan.md)（8da6b16）：R2–R4；
  - [阶段 2b 验收单](007-analyse-polish-phase-2b-review.md)（82dd088）；
  - 用户指令：「这次直接交给你修复吧，在该会话内修复好了。」
- Git 基线：sim-front 8da6b1676e0c12be9719da717d39715d2ce9707e（分析代码与 37ef6fe 相同）
- 审查目标：代码、测试、文档、本汇报与索引同提交，实际 SHA 见交接回复
- 下一接手者：Codex（独立复核），之后由 Claude Code 最终验收

## 对应问题与接手理由

- **来源：** 用户把返工计划的 R2–R4 直接交给 Claude Code，在本会话内修复。
- **范围：** 只修 R2–R4。没有动 HIGH_* 常量、门槛和 N13；`pysim`、`editor/core/sim`、`editor/core/scene` 不变。
- **复核：** 三项都改变代码或界面行为，按流程交 Codex 独立复核。我自己的测试只是修复证据，不算独立审查。

## 修复结果

| ID | 改动 | 验证 |
| --- | --- | --- |
| R2 | `task.gd:220`：只有不退回插入等待时，高档才按走廊规模计算保留条数、追加提示 | `analysis_polish_high` 的回退用例新增一项：中、高档的提示完全相同。套件 22 项通过（原 21 项） |
| R3 | - 强度说明、中英文使用说明改为直接描述耗时，删去产品里不存在的 10 / 60 分钟时限；<br>- `architecture.md` 的两段移入「启发式动态分析核心」一节，只写现状，并补一句 R4 的让出；<br>- `development.md` 回退用例的描述补上「提示」 | `analysis_polish_ui` headless 23 项、native 24 项通过 |
| R4 | `temporal_search.gd:127-131`：清空循环每 256 个状态检查一次截止时间，被取消时返回 | 见下文 |

### R4 的测量

**清空循环本身：** 用 `.godot/analyse-polish-2b-fix/probe_clear.gd` 单独计时，20 次取最短。

| 状态数 | 宽度 1 | 宽度 4 | 宽度 8 |
| --- | --- | --- | --- |
| 40,000 | 0.89 ms | 2.30 ms | 4.50 ms |
| 46,129 | 1.00 ms | 2.76 ms | 5.18 ms |

**压力图：** 用 `probe_stress.gd`。100×100 空地图，入侵者在中央，一个摄像头规则，手动时间上限 215 tick。高档宽度为 8，全图搜索，未用走廊。

| 档位 | 修复前最长普通一帧 | 修复后 | 结果 |
| --- | --- | --- | --- |
| 中档（宽度 1） | 8.61 ms | 8.40 ms | 相同 |
| 高档（宽度 8） | **12.32 ms** | 9.40 ms | 相同 |

- **修复前：** 高档超过 12 ms，R4 由推算变为实测确认。
- **修复后：** 降到 9.40 ms。修复前后，路线、提示和修正记录的指纹都相同；高档耗时 68.6 秒、69.0 秒。
- **更正验收单的推算：** 验收单按「宽度 8、约 3.5 万个活跃状态」推算约 12.8 ms，并以「基准图终点移到一半距离」为例。
  - 基准图的起点在角上，宽度 8 时活跃状态最多约 2.3 万，不会触发；
  - 实际要起点在图中部、时间上限宽松才会触发；
  - 返工计划已改用上面的压力图。

## 结果不变

| 比较 | 结果 |
| --- | --- |
| 低、中档：50 张质量图和两张基准，共 104 份完整结果 | SHA-256 与 `equivalence.json` 逐份相同。清单记录的是 425d171 的结果，其中中档也与 d86aebe 相同 |
| 高档：40×30 基准 | 除耗时、内存、最长帧和源码哈希外，与 37ef6fe 的 `final/benchmark-small-high.json` 完全相同 |
| 压力图：中、高档 | 修复前后结果指纹相同 |

## 验证

| 项目 | 结果 |
| --- | --- |
| 测试 | `./tools/verify.sh --native analysis_dynamic analysis_polish analysis_polish_high analysis_polish_ui analysis_ui`，0 个失败套件：<br>- dynamic 15,746 项，polish 19 项，polish_high 22 项；<br>- polish_ui headless 23 项、native 24 项；<br>- analysis_ui headless 227 项、native 235 项 |
| 差异 | `git diff --check` 通过；`git diff 37ef6fe -- pysim editor/core/sim editor/core/scene` 为空 |
| 单帧（规定基准中重跑的几项） | 40×30 低、中档 ≤ 8.4 ms；100×100 低、中档 8.50、9.35 ms，与 37ef6fe 相当。40×30 高档见下一行 |
| 40×30 高档单帧 | 判为偶发，两次结果字段都与 37ef6fe 相同：<br>- 第一次 10.98 ms，出在修正搜索阶段，与改动的清空循环无关；<br>- 单独重跑一次为 8.75 ms，与之前 5 次同样的运行（8.41–8.79 ms）一致 |
| 测试环境 | - 全程顺序执行，用临时 caffeinate 防止锁屏，每步前确认屏幕未锁定；<br>- 真实设置文件的哈希和修改时间不变；<br>- 没有打开浏览器，没有操作用户的 Godot 编辑器 |
| 日志 | `.godot/analyse-polish-2b-fix/`（不入库）：<br>- 探针与运行脚本：`probe_*.gd`、`run_pre.sh`、`run_post.sh`；<br>- 进度：`progress-pre.log`、`progress-post.log`；<br>- 结果：`verify.log`、`post/` 下的测量结果、`compare-post.log` |

## 交接

- **Codex 独立复核：**
  - 审查 8da6b16 到本提交的代码与文档差异，核对 R2–R4 的改动和上述验证；
  - 可以重跑 `analysis_polish_high`，以及 `.godot/analyse-polish-2b-fix/probe_stress.gd -- high <输出文件绝对路径>`（约 70 秒）；
  - 不需要重跑调参集、验收集和规模测量；
  - 写复核记录，以 `[Codex][review]` 提交。
- **之后：** Claude Code 写阶段 2b 最终验收，AC-P15 记为「未达标，用户接受」，本任务结束。
