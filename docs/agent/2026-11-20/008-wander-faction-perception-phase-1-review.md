# wander-faction-perception：阶段 1 复审与验收

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 1）。R1 已关闭；AC1–AC3 通过；阶段 2 等待用户下达执行指令
- 依据：
  - [计划](004-wander-faction-perception-plan.md)（交接提交 bb9aed9，用户确认）；
  - [阶段 1 执行汇报](005-wander-faction-perception-phase-1-execution.md)（86b58f8）；
  - [阶段 1 返工计划](006-wander-faction-perception-phase-1-rework-plan.md)（01a01f0）；
  - [阶段 1 返工汇报](007-wander-faction-perception-phase-1-rework.md)（Codex）。
- Git 基线：sim-front 01a01f02b51a3ed28a59f0853ba94156999913d8（返工基线）；阶段 1 的整体基线为 bb9aed9
- 审查目标：sim-front dab37602dfeff56243ab94a11b3b4d4f5bcdbc2b（R1 代码、测试与文档）、374c1ef（返工汇报与索引）
- 下一接手者：用户（决定何时下达阶段 2 执行指令）；阶段 2 由 Codex 在 sim-front 执行

## 审查范围

本轮只看修复本身和它影响的范围，逐行阅读 01a01f0..374c1ef 的 10 个文件：

- **两种内核：** 新增的 `SplitMix64.actor_state`，以及 Simulation 和 Kernel 改用它初始化随机流；
- **测试：** 共用夹具新增 3 组派生向量；Godot 的 `verify_behavior_runtime.gd` 与 pysim 的 `test_wander.py` 新增派生测试，以及两个守卫的回归测试；
- **文档：** behavior_tree.md 的初始化规则。

阶段 1 其余部分已在返工计划 006 中逐行审查并复核通过，本轮重新运行完整验证，确认没有回退。

## R1 处置

| ID | 修复与证据 | 结论 |
| --- | --- | --- |
| R1 | **修复：** 两种内核都用 `(seed << 32) \| action_priority` 作为角色随机流的初始状态，取数顺序、高 32 位取模和默认种子规则都没有变。<br>**固定向量：** 新增 (5, 2)、(6, 1) 和最大种子 (2147483647, 10) 三组，期望的初始状态分别为 21474836482、25769803777、9223372032559808522，都与按公式手算的结果相同；两种内核都校验初始状态和前 5 个输出字。<br>**派生测试：** 两种内核都测试 (5, 2) 与 (6, 1) 的前 5 个输出字不同，种子 0–20 × 优先级 1–10 的 210 个初始状态互不相同。<br>**回归：** 我把审查脚本改用新的派生方式重跑：(5, 2) 与 (6, 1) 的随机流不再相同；种子 0–2000 × 优先级 1–10 的 20,010 个初始状态互不相同；原来「守卫 A 第 2 回合重复守卫 B 第 1 回合」的情形不再出现。pysim 也新增了这条回归测试 | 关闭 |

## 验收项

| AC | 复核与证据 | 结论 |
| --- | --- | --- |
| AC1 | **随机数：** SplitMix64 由两种内核共用的 7 组固定向量（35 个输出字）核对，角色随机流现在是单射派生（R1）。<br>**seed：**<br>- start / reset 的 seed 可选，布尔值、浮点数、字符串、null 和越界值都会拒绝，并指出字段 seed，原回合不变；<br>- 不传时取新回合号；<br>- 面板中转 seed，记录中显示显式值；<br>- pysim 的 Session 和 BatchEnv 接受 seed；<br>- 协议仍为 v5，Schema、反例和文档都已同步 | 通过 |
| AC2 | **随机游走：**<br>- wander 节点、wander_area / wander_inertia 两个属性、「游走」和「游走守卫」两个模板，以及编辑器中的节点名和分组；<br>- 游走规则覆盖：回到区域、在区域内按四个方向筛选候选、惯性、没有候选时等待、没有引用时失败；<br>- 新属性有模型、编解码、存取、导出与 Schema 的测试；<br>- 两个属性取默认值时导出省略（`omit_default`）；<br>- behavior_tree.md 和 scene_format.md 都已同步 | 通过 |
| AC3 | **对拍：** 我复跑 `./tools/verify.sh`，66 个套件全部 PASS，pysim 751 passed。<br>- 内部链路中有 30 个含游走的会话，游走角色成功移动 793 次，start / reset 都带了 seed，60 条非法 seed 记录均被拒绝；<br>- 两条面板链路与内部链路逐字节一致。<br>**旧场景不变：** 返工计划阶段重新生成的 27 组 v3 地图集与正式地图集逐字节相同；R1 只改游走角色的随机流，不影响导出。<br>**其他：** torch 测试 38 passed；`git diff --check` 通过 | 通过 |

## 独立实测

| 核对 | 结果 |
| --- | --- |
| `./tools/verify.sh` | 66 个套件全部 PASS，0 个失败；pysim 751 passed；用时 225 秒 |
| pysim.rl torch 测试 | 38 passed |
| R1 回归脚本 `r1_recheck.py` | 三项检查都符合预期，见上表 |
| 新 pysim 上的 sim-rl pytest | 236 passed |
| standard-envs 逐步等价工具 | 180 张正式测试图、11,359 步与 Gymnasium 相同（sim-front 374c1ef） |

## 非阻塞后续项

沿用返工计划 006 中的两项：

- **N1：默认种子在批量副本之间相同。** 在阶段 3 落实：按副本从独立的随机流派生种子并显式传入，同时不改变选图的抽取顺序。下达阶段 3 指令时写明。
- **N2：GDScript 依赖 64 位整数溢出回绕。** 以后在其他平台构建时先跑共用夹具。

## 验收证据与交接

审查脚本与日志在 `.godot/review-wander-faction-perception/rework-r1/`，都不入库：

| 核对 | 脚本 | 日志 / 产物 |
| --- | --- | --- |
| 完整验证、torch 测试、R1 回归、sim-rl 测试与等价工具 | `rerun.sh`、`r1_recheck.py` | `rerun.log`、`verify.log`、`torch-tests.log`、`r1_recheck.log`、`sim-rl-pytest.log`、`sim-rl-equivalence.json` |

- **测试环境：** 测试使用空闲端口；没有打开浏览器，也没有写入真实设置；没有关闭用户的编辑器或面板。
- **卫生检查：** 没有残留进程；sim-rl 只有 Finder 生成的 .DS_Store 未跟踪文件；sim-front 工作区只有本验收单和索引的改动。

**交接：** 阶段 1 验收通过。阶段 2（阵营共享感知）等待用户下达执行指令，由 Codex 在 sim-front 执行。两个仓库都没有推送。
