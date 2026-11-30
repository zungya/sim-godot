# analyse-risk-cost：风险代价与路线合并说明执行汇报

- 任务 ID：analyse-risk-cost
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：执行完成，待 Claude Code 验收
- 依据：[已确认计划](001-analyse-risk-cost-plan.md)（c5deaf2），以及用户本次执行指令；前序 [analyse-polish 最终验收](../2026-11-27/010-analyse-polish-final-review.md)（4ac5379）。
- Git 基线：sim-front `31c87e768cbff06e070498d56e523f6f44ead050`。它比计划提交多两份 local-cleanup 交接，代码与计划基线相同。
- 审查目标：代码、测试、正式文档、本报告和索引同提交；实际 head 由本报告的引入提交确定，不预填自身 SHA。
- 下一接手者：Claude Code（独立验收 AC-W1–AC-W6）

## 完成与证据

| AC | 改动与实际结果 | 证据 | 状态 |
| --- | --- | --- | --- |
| AC-W1 | 面板删除 PD / tick 勾选框及两个权重输入，只保留风险代价，默认 10；允许小数，范围为 (0, 100000]。换算例子随未提交文本变化，非法输入拒绝并恢复原值。很小的正数用科学计数法显示换算，避免全部显示成 0。 | `analysis_ui` 的真实键鼠输入：默认换算、20.5 的即时换算、0 / 负数 / 超上限 / 非数字的拒绝恢复，以及大小窗口布局。 | 已完成 |
| AC-W2 | 折中保持内部标识 `selected`，始终同时比较耗时与风险，等价于 `tick + risk_cost × 风险`，相同时取 tick 更少者。默认归一化系数 `1 / 10` 与原 0.1 的二进制表示相同。其余三类不使用风险代价。 | `analysis`：系数逐位比较、同代价时间优先、同图小 / 大风险代价取最快 / 最隐蔽动作；无 jump / 有 jump 各 100 张独立穷举、每图三种风险代价及其余三类动作不变，120 张真实内核回放。`analysis_dynamic`：100 张准确预演小图的独立穷举等原有核对。 | 已完成 |
| AC-W3 | 默认低、中档的 50 张质量图及两张基准，共 104 份完整结果的 SHA-256 全部与指定清单相同。40×30 高档的全部分析结果字段一致；静态原有指标、动作与回放断言保留。 | `.godot/analyse-risk-cost/full-results-comparison.json`、`high-comparison.json`、`outputs/`、`measurement-sequence.jsonl`。具体高档比较范围见下。 | 已完成 |
| AC-W4 | 项目清单升为 v10，使用 `risk_cost`，不迁移 v9；开发预览改为 `user://workspace_preview_v10`。合法输入规范化为浮点数；缺失 analysis 干净打开、非法结构逐图回退与定位警告、二次保存字节稳定、失败与外部冲突保留均延续。 | `analysis_settings`、`analysis_settings_ui`、`project_storage`、`project_manager`、`workspace_preview`、`logic_rules`；节点文件和导出字节隔离核对。 | 已完成 |
| AC-W5 | 结果短标签为「折」，完整名称为「折中」，时间链及事件明细共用名称表。完成状态报告实际成功的自动类别数、不同路线数及相同类别；自定义路线不计入四类。未合并时明确说明各类路线不同。 | `analysis_ui` 真实运行覆盖合并与四条不同路线，检查状态区、结果 tooltip、时间链；另覆盖四类合一及只有三类成功的说明。动态原有缓存说明保留。 | 已完成 |
| AC-W6 | 正式文档与开发预览说明已同步；未改 Python 仿真、仿真核心或场景模型。 | 完整验证、保护目录与设置指纹核对见下。 | 已完成 |

## 实现与测试口径

- `AnalysisSettings` 与 `AnalysisRequest` 删除四个旧字段，统一 `risk_cost` 的默认值与校验；静态搜索、动态静态候选、目标键和插入等待去掉旧勾选分支。
- 常规目标键仍按 `风险 + (1 / risk_cost) × tick` 的原计算顺序求值。为覆盖允许范围内的极小正数，倒数超过 `1e280` 时改用等价的未归一化式，避免倒数乘整数时间溢出；不夹取输入。静态测试覆盖 `1e-280`、`1e-300` 的可达路线及有限目标值。默认路径未进入该分支。
- 表单边界将合法整数风险代价规范化为浮点，避免保存重开后整数 / 浮点字典表示不同。输入仍通过原修改标记、保存、外部变化与取消流程，未添加状态或撤销项。
- 原只勾一项的断言已按 W2 删除，替换为风险代价取舍、独立穷举及另外三类动作不变；设置与 UI 夹具同步新字段。某些地图存在多条动作不同但耗时 / 风险相同的最优路线，普通 UI 用例比较最优指标；动作一致性另用最优避险路径唯一的地图验证。
- 格式断言仅把项目版本从 9 改为 10；节点仍为 9，导出仍为 8，协议仍为 5。版本拒绝覆盖 v9、未来版本、浮点版本、字符串和 null。

## 默认结果对拍

测量依次执行，没有与 verify 并行。使用 Godot 4.7.2，同一工作区的基线 revision 为 `31c87e7`，包含本次未提交实现；实际分析源码哈希记录在 `measurement-source-hashes.json`，测量开始、各组结束及完成后均核对一致。完整验证结束后再次核对，交付分析源码与该指纹一致。

复跑脚本为 `.godot/analyse-risk-cost/equivalence.py`，调用现有 `tools/measure_analysis_dynamic.gd`：

1. `quality --levels=low,medium`，种子 20261127，保存 100 份完整快照。
2. `benchmark small low`、`small medium`、`large low`、`large medium`，保存另 4 份完整快照。
3. 对照 `.godot/analyse-polish-2b/equivalence.json` 逐文件 SHA-256：**104 / 104 相同**，没有删字段或归一化完整结果。
4. `benchmark small high` 对照指定高档基准：`corrections`、`corridor`、`failures`、`horizon`、`ok`、`paths`、`repair_log`、`reviews`、`scale`、`searches`、`strength`、`warnings` 的规范 JSON 投影逐字节相同。全部路径指标与目标键、41 次复核、25 次搜索及各类修正轮数均不变。

高档基准文件还含运行测量与来源元数据，未将它们宣称为相同：耗时及最长步骤阶段、内存峰值、revision 和 source_hashes 全部单列在 `high-comparison.json`。高档内核分析耗时为 74.912394 秒（原 75.165797 秒），内存峰值 164,223,079 字节（原 164,228,120 字节）；不把这两个单次数据解释为性能改进。低、中档的完整结果比较不排除任何字段。

两份受保护基线内容与修改时间均保留：

| 文件 | SHA-256 |
| --- | --- |
| `.godot/analyse-polish-2b/equivalence.json` | `75bf1d1a76dd2177a4552462818a5bbcb2696e8c1a7919e2c5286be2c13d9cc9` |
| `.godot/analyse-polish-2b/final/benchmark-small-high.json` | `a95ced4193bf48e9bbf43eb26bf46fb3caea068b568a9940fbdb20cba2da02a5` |

## 文档同步

- `docs/scene_format.md`：v10 清单示例、risk_cost 固定字段 / 范围 / 默认值、v9 拒绝与 v10 缺失 analysis 的处理。
- `docs/instruction/usage.zh.md` / `usage.en.md`：新输入、换算与目标公式、新名称 / 短标签、合并说明、缓存、保存及版本口径。
- `docs/architecture.md`：核心输入与目标键、极小正数计算、输入规范化、状态说明、缓存身份及项目版本。
- `docs/development.md`：v10 / 开发预览、表单与穷举验证、版本拒绝列表、设置持久化口径。
- `README.md`、`tests/fixtures/workspace/README.md`：开发预览 v10、风险代价与合并说明、私有项目版本。
- `docs/behavior_tree.md`、`docs/interaction_rules.md`、`docs/sim_protocol.md`：仅同步它们提及的私有项目版本；节点、行为树、交互与协议规则不变。

## 完整验证与约束

执行命令：

```sh
SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node /usr/bin/caffeinate -di ./tools/verify.sh --native
git diff --check
git diff 4ac5379..HEAD -- pysim editor/core/sim editor/core/scene
```

- 完整验证：**120 PASS、0 FAIL**，包含 44 个 native 套件；pysim **704 passed in 171.76s**。日志：`.godot/analyse-risk-cost/full-native-final.log`。
- 关键套件：analysis 5,046 项；analysis_dynamic 15,746 项；analysis_settings 119 项；analysis_ui headless 237 / native 245 项；analysis_settings_ui 两种模式各 44 项；project_storage 505 项；project_manager headless 21 项；workspace_preview 11 项；logic_rules 153 项，全部零失败。
- 两次完整验证启动前均通过 CoreGraphics 会话字典确认 `screen_locked=false`；`caffeinate -di` 只在验证进程期间抑制空闲睡眠 / 锁屏，不写持久设置。
- `git diff --check` 通过；对 `4ac5379` 的三个受保护目录差异为空（也检查了工作区内容）。计划文件未改。
- 两份基线的 SHA-256 和 mtime_ns 均不变；真实 `settings.cfg` 及 `~/.config/sim-front/` 文件集合、内容与 mtime_ns 均不变；用户原 Godot 编辑器 PID 81476 仍在。证据为 `.godot/analyse-risk-cost/final-checks.json`、`settings-before.json` / `settings-after.json`、`baselines-before.json`。
- 测试未打开真实浏览器，设置 / 项目使用现有临时夹具，网络测试沿用空闲端口。分析设置隔离的节点 / 导出字节断言通过。
- 本次未涉及 Python / 仿真 / 观测编码变动；没有运行独立的可选 torch 套件。

首次完整验证在 headless 的 `logic_rules` 中发现遗漏的项目 v9 断言，已仅更新该断言到 v10，主动停止本次验证进程树后重新完整运行；用户的 Godot 编辑器未停止。开发期局部失败记录保留在同一 `.godot/analyse-risk-cost/` 目录，最终结果以下方完整验证为准。

未改计划，未处理 N13，未修改 sim-rl；不推送。完成后停止，交 Claude Code 独立验收。
