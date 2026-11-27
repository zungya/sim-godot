# analyse-polish：阶段 2b 分帧修正、参数选择与独立验收执行汇报

- 任务 ID：analyse-polish
- 日期：2026-11-27（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现与完整验证已完成；AC-P15(c) 未达到 15% 门槛，已按 AC-P16 停止实验，待 Claude Code 核验后交 PM / 用户决策
- 依据：[阶段 2 修订计划](005-analyse-polish-plan-revision.md)（28e8df7，用户已确认），承接[阶段 2 审查](004-analyse-polish-phase-2-review.md)（6431ae9）。本次仅阶段 2b，AC-P11–AC-P17、AC-P10。
- Git 基线：28e8df7；代码参照 425d171（两次文档提交未改分析代码），中档另对照 d86aebe。
- 审查目标：实现、测试、工具、正式文档、索引与本报告同提交，实际 head 由本报告引入提交确定。
- 下一接手者：Claude Code。

## 改动与验证

| ID | 改动与证据 | 状态 |
| --- | --- | --- |
| AC-P11 / N14 | 最窄高档走廊超限时，复用中档插入等待回退，仍经内核复核并提示；使用精确恒定的缓存预演覆盖大时限分支 | 已完成（局部回归通过） |
| AC-P12 / N15 | review / preplay 两组复制导出前分别强制让出，任务记录最长普通步骤及整步的起止 phase；低、中档完整结果对照与所有规定规模预算 | 已完成：104 份低 / 中档与 425d171 相同，其中 52 份中档与 d86aebe 相同；规定测量普通步骤最长 10.930 ms |
| AC-P13 | 六名巡逻守卫、三摄像头、blue 抓捕的 30×20 固定夹具；调参 20261201、验收 20261202；按四类实测目标逐图比较 | 已完成：固定两组种子，验收仅一次 |
| AC-P14 | H0–H3 各一次调参集与 40×30 基准，按改进图数之和、平均耗时、600 秒过滤与 H0 保留规则选择 | 已完成，实际结果见下文 |
| AC-P15 / AC-P16 | 选定后依次规模基准、700 tick、追击集与独立验收集；验收只跑一次，按结果判定或停下 | AC-P15(c) 未通过，AC-P16 已执行 |
| AC-P17 / N16 | 不承诺固定的去重续路数量；高档主要改进最快 / 按勾选，本机样本约 5–9 倍耗时；同步 UI 和正式文档 | 已完成 |
| AC-P10 | 完整 native 验证与受保护目录差异核对 | 已完成 |

## 实现

N14 删除高档直接报错分支，最窄域仍超限时复用已有的 sparse 代价与固定路线插入等待；未修改 N13 的长等待计算。新增回归在恒定空扫描场景缓存精确预演，构造零半径仍超限的设置，对中 / 高档分别运行完整任务，核对回退、提示、动作相同和真实复核轨迹。

N15 在两组 SceneAnalysis 私有副本复制 / 导出之前分别 `checkpoint(true)`，并标记 `prepare:review_copy` / `prepare:preplay_copy`；Controller 将 review 复制显示为“准备”、preplay 复制显示为“预演 · 准备”，保证短预演也能呈现该阶段。只改变分帧与测量元数据，不写入路线结果。任务公开最长普通步骤和整步的起止阶段，测量工具记录这两个字段，不读取其他模块的私有成员。

高档参数集中为 HIGH_WIDTH、HIGH_TOP、HIGH_ROUNDS、HIGH_PROPOSALS。H1–H3 在 `.godot/` 独立副本修改常量；没有增加 UI、保存字段、导出字段或常驻参数注入接口。宽度仍受 8000 万规模上限限制；弱目标候选池支持主搜索选定的复核数量，低 / 中档仍保留原有池大小和行为。选定后主仓库只保留一套常量。

新增 `AnalysisDenseFixture` 完全沿用审查 D 组的生成顺序和参数，再经 SceneTransaction 开启 blue 抓捕。仅用调参种子测试夹具可复现，选定前不生成或执行验收种子地图。`AnalysisObjectiveComparison` 使用真实路径的 AnalysisObjective.measured 键逐图判断更好 / 相同 / 更差 / 高档独有 / 中档独有 / 均无路线，输出发生变化地图的 tick、PD、PI 和目标值，不用平均 PD 代替各类目标。

## 测量纪律与顺序

环境为同一台 Apple M5（Mac17,4，24 GiB）、macOS 26.5、Godot 4.7.2。全部测量顺序执行，不与 verify.sh 并行。控制脚本 `run.py`、顺序日志 `sequence.jsonl` / `sequence.log`、屏幕锁定检查、源码哈希、逐图完整快照和报告保存在 `.godot/analyse-polish-2b/`，不入库。425d171 / d86aebe 参考副本分别在 base425 / based86，参数副本在 H0–H3，最后测量在 final。`equivalence.json` 保存 104 份完整结果的 SHA-256；`selection.json` 保存选择与所选源码哈希；`acceptance-once.json`、`gate.json` / `gate-audit.json` 记录唯一验收和完整预算审计。通过临时 caffeinate 断言避免测量期间自动锁屏，不改本机持久设置；开始和每 30 秒通过只读 CGSession 查询确认未锁定。

顺序：425d171 的低 / 中档完整结果；d86aebe 中档；本实现低 / 中档并逐字节比较；H0–H3 各一次调参与小图基准；按固定规则选择并写入代码；两张基准三档、700 tick 中 / 高档、原追击集、独立验收集；最后完整 native 验证。顺序脚本在验收调用前创建一次性标记，只有选定并确认源码哈希后才进入该调用，不重复运行。

## 参数选择

| 配置 | 宽度 / 复核 / 轮数 / 提案 | 更好图数和 | 高档平均秒 | 40×30 高档秒 | ≤600 秒 |
| --- | --- | --- | --- | --- | --- |
| H0 | 4 / 3 / 5 / 5 | 9 | 13.309594 | 57.369 | True |
| H1 | 4 / 3 / 8 / 8 | 9 | 26.259905 | 102.795 | True |
| H2 | 8 / 5 / 5 / 5 | 12 | 18.188769 | 74.930 | True |
| H3 | 8 / 5 / 8 / 8 | 12 | 29.477979 | 120.924 | True |

按 P10 规则选定 **H2**，常量为 **8 / 5 / 5 / 5**。四套配置都在 600 秒之内；H2、H3 的图数和同为最高 12，按平均耗时选 H2，未触发“都不多于 H0 则保留 H0”的分支。原始选择记录及逐图比较在 `selection.json`；选定后没有再改参数。

| 配置 / 类别 | 更好 | 相同 | 更差 | 高独有 | 中独有 | 均无路线 |
| --- | --- | --- | --- | --- | --- | --- |
| H0 / fastest | 6 | 23 | 0 | 0 | 0 | 1 |
| H0 / selected | 3 | 26 | 0 | 0 | 0 | 1 |
| H0 / stealthiest | 0 | 29 | 0 | 0 | 0 | 1 |
| H0 / weakest | 0 | 29 | 0 | 0 | 0 | 1 |
| H1 / fastest | 6 | 23 | 0 | 0 | 0 | 1 |
| H1 / selected | 3 | 26 | 0 | 0 | 0 | 1 |
| H1 / stealthiest | 0 | 29 | 0 | 0 | 0 | 1 |
| H1 / weakest | 0 | 29 | 0 | 0 | 0 | 1 |
| H2 / fastest | 8 | 21 | 0 | 0 | 0 | 1 |
| H2 / selected | 4 | 25 | 0 | 0 | 0 | 1 |
| H2 / stealthiest | 0 | 29 | 0 | 0 | 0 | 1 |
| H2 / weakest | 0 | 29 | 0 | 0 | 0 | 1 |
| H3 / fastest | 8 | 21 | 0 | 0 | 0 | 1 |
| H3 / selected | 4 | 25 | 0 | 0 | 0 | 1 |
| H3 / stealthiest | 0 | 29 | 0 | 0 | 0 | 1 |
| H3 / weakest | 0 | 29 | 0 | 0 | 0 | 1 |

## 最终规模测量

| 规模 / 档位 | 秒 | 预演 / 搜索 / 复核秒 | 修正：选 / 快 / 隐 / 脆 | 普通最长 ms | 普通最长起止阶段 | Godot / RSS MB |
| --- | --- | --- | --- | --- | --- | --- |
| small-low | 1.712 | 0.111 / 1.373 / 0.188 | 0 / 0 / 0 / 0 | 8.404 | low:search -> low:search | 81.69 / 169.85 |
| small-medium | 8.532 | 0.111 / 7.904 / 0.471 | 1 / 2 / 0 / 0 | 8.432 | repair:fastest:1 -> repair:fastest:1 | 97.32 / 197.18 |
| small-high | 75.166 | 0.109 / 72.475 / 2.494 | 2 / 5 / 0 / 0 | 8.539 | high:search -> high:search | 164.23 / 309.28 |
| large-low | 19.408 | 3.256 / 14.642 / 1.151 | 0 / 0 / 0 / 0 | 8.428 | prepare -> prepare | 160.46 / 278.68 |
| large-medium | 71.862 | 3.232 / 64.051 / 4.189 | 0 / 0 / 0 / 0 | 9.529 | medium:search -> medium:search | 375.69 / 515.47 |
| large-high | 419.100 | 3.269 / 404.127 / 11.150 | 0 / 0 / 0 / 0 | 10.930 | high:search -> high:search | 646.64 / 881.15 |
| large-700-medium | 80.509 | 6.027 / 72.947 / 1.148 | 0 / 0 / 0 / 0 | 8.447 | medium:search -> medium:search | 334.31 / 489.64 |
| large-700-high | 604.333 | 6.000 / 589.557 / 8.150 | 0 / 0 / 0 / 0 | 10.148 | review:selected:1 -> high:search | 731.91 / 987.05 |

单次内核初始化、推进的既有例外单独记录在每份 JSON 的 max_init_usec / max_kernel_usec；上述“普通最长”已扣除它们，未扣除普通复制、搜索或释放。MB 按 1,000,000 字节计。

## 原追击集（20261130，非门槛）

| 类别 | 更好 | 相同 | 更差 | 高独有 | 中独有 | 均无 | 两档都有 | 改进比例 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| fastest | 2 | 28 | 0 | 0 | 0 | 0 | 30 | 6.67% |
| selected | 1 | 29 | 0 | 0 | 0 | 0 | 30 | 3.33% |
| stealthiest | 1 | 29 | 0 | 0 | 0 | 0 | 30 | 3.33% |
| weakest | 1 | 29 | 0 | 0 | 0 | 0 | 30 | 3.33% |

平均耗时：中档 2.371509 秒，高档 19.180725 秒（8.09 倍）。比例按 `(更好 + 高档独有) / 两档都有路线` 计算，符合 AC-P15(c) 的口径；原始表同时保留所有计数。

| 类别 / 地图 | 比较 | 中档 tick / PD / PI | 高档 tick / PD / PI |
| --- | --- | --- | --- |
| fastest / 13 | better | 48 / 0.922240000 / 0.922240000 | 48 / 0.870400000 / 0.870400000 |
| fastest / 17 | better | 48 / 0.953344000 / 0.922240000 | 48 / 0.870400000 / 0.784000000 |
| selected / 13 | better | 56 / 0.748000000 / 0.748000000 | 53 / 0.748000000 / 0.748000000 |
| stealthiest / 13 | better | 56 / 0.748000000 / 0.748000000 | 53 / 0.748000000 / 0.748000000 |
| weakest / 13 | better | 56 / 0.748000000 / 0.748000000 | 53 / 0.748000000 / 0.748000000 |

## 独立验收集（20261202，仅一次）

| 类别 | 更好 | 相同 | 更差 | 高独有 | 中独有 | 均无 | 两档都有 | 改进比例 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| fastest | 4 | 24 | 0 | 0 | 0 | 2 | 28 | 14.29% |
| selected | 1 | 27 | 0 | 0 | 0 | 2 | 28 | 3.57% |
| stealthiest | 0 | 28 | 0 | 0 | 0 | 2 | 28 | 0.00% |
| weakest | 0 | 28 | 0 | 0 | 0 | 2 | 28 | 0.00% |

平均耗时：中档 2.503180 秒，高档 20.554553 秒（8.21 倍）。比例按 `(更好 + 高档独有) / 两档都有路线` 计算，符合 AC-P15(c) 的口径；原始表同时保留所有计数。

| 类别 / 地图 | 比较 | 中档 tick / PD / PI | 高档 tick / PD / PI |
| --- | --- | --- | --- |
| fastest / 6 | better | 52 / 0.784000000 / 0.784000000 | 49 / 0.870400000 / 0.870400000 |
| fastest / 19 | better | 67 / 0.000000000 / 0.000000000 | 64 / 0.400000000 / 0.400000000 |
| fastest / 24 | better | 53 / 0.400000000 / 0.400000000 | 52 / 0.640000000 / 0.640000000 |
| fastest / 29 | better | 60 / 0.000000000 / 0.000000000 | 51 / 0.640000000 / 0.640000000 |
| selected / 9 | better | 63 / 0.000000000 / 0.000000000 | 58 / 0.300000000 / 0.300000000 |

## 门槛判定

AC-P15(a)=True，(b)=True，(c)=False，(d)=True；总体 **False**。
包括规模图、追击集及验收集的普通步骤最大值为 10.930 ms，阶段 `high:search -> high:search`。完整预算审计为 `gate-audit.json`；没有改变门槛或重跑验收。



## 完整验证

最终命令：

```sh
SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node caffeinate -di ./tools/verify.sh --native
git diff --check
git diff 425d171 -- pysim editor/core/sim editor/core/scene
```

最终完整验证退出 0：**120 项 PASS，0 failed suites**，含 44 项 native。pysim 为 **704 passed in 174.53s**；原静态 analysis、dynamic（15,746 checks）、polish（19）、polish_high（21）、polish_ui（headless 23 / native 24）、原 analysis_ui（headless 227 / native 235）均通过。最终日志为 `.godot/analyse-polish-2b/full-native-final.log`，各套件日志在 `.godot/verification/`。

测量前、每次开始及每 30 秒的锁屏记录均为未锁定；native 前与运行中亦只读确认未锁定，并用临时 caffeinate 防止自动锁定。真实 sim-front settings.cfg 和 ~/.config/sim-front 的 SHA-256、mtime 前后完全相同（settings-before.json / settings-after.json）。36 个测量相关源码文件与 selection.json、H2 原测量副本逐个哈希相同。验收只有一次 START / DONE。

`git diff --check` 通过；工作树相对 425d171 的 pysim、editor/core/sim、editor/core/scene 差异为空，docs/scene_format.md 与两份计划也未修改。没有打开真实浏览器、写真实 sim-front 设置或关闭用户的 Godot 编辑器。

## 测试与交接

局部 `./tools/verify.sh analysis_polish_high analysis_polish analysis_dynamic`：原动态 15,564 checks、polish 19 checks 通过。新回归初次因夹具遗漏必需 wait 动作报错，修正夹具后 `analysis_polish_high` 共 21 checks 通过；未放宽模型校验。新增覆盖回退、复制前让出与取消、密守卫抓捕夹具和按目标判优。高档预算断言改为引用所选常量，以对应 H0–H3 的计划授权范围；其他原断言不改。

初次完整验证发现 analysis_ui 的原断言“Live status presents preplay and numbered native reviews”失败：短预演可在一个分片内完成，preplay_copy 若只显示“准备”，观察者就看不到“预演”阶段。保留原断言，将 Controller 的该阶段显示为“预演 · 准备”，再完整重跑。此修正仅改 UI 阶段格式化，没有改分析核心、参数、数据或预算，也没有重跑验收集。初次日志保留为 full-native.log（headless / native 同一断言各失败一次），最终重跑为 full-native-final.log，全部通过。

选定 H2 后未改参数，选定源码与 H2 测量副本逐文件哈希相同；独立验收入口只有一次 START / DONE。验收 28 张两档均有路线、2 张均无路线，无中档独有或高档按目标更差的图；最快 4/28=14.29%，按勾选 1/28=3.57%，其余为 0，未达到任何一类至少 15% 的条件。未四舍五入门槛、未排除不利地图、未换种子或追加参数。AC-P16 已执行。

代码、测试、工具与文档保留本次 H2 实现和未通过证据，交 Claude Code 核验 N14–N16、结果不变、选择规则、预算和停止条件，再交 PM / 用户决定后续。完整验证已通过，AC-P11–AC-P14、AC-P17、AC-P10 已完成；AC-P15 的 (a)、(b)、(d) 通过，只有 (c) 未通过，不能宣称整体门槛达标。请 Claude Code 核验后交 PM / 用户决定；本执行不继续调参、换图或改门槛。计划未改，不推送。
