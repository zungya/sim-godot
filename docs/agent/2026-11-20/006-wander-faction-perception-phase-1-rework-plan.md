# wander-faction-perception：阶段 1 返工计划

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者；R1 的成因涉及 PM 的计划措辞，一并在此澄清
- 状态：返工。阶段 1 有 1 项返工（R1）；AC1 待 R1 修复后复审，AC2、AC3 其余部分复核通过
- 依据：
  - [计划](004-wander-faction-perception-plan.md)（交接提交 bb9aed9，用户确认）；
  - [阶段 1 执行汇报](005-wander-faction-perception-phase-1-execution.md)（Codex）。
- Git 基线：sim-front bb9aed97e44788354bc7c195c10a093f0b3eba54
- 审查目标：sim-front 56e5965704d345b22fcfe88937efdd97fad91324（实现、测试、对拍与文档）、86b58f8（汇报与索引）
- 下一接手者：Codex（只修 R1），以 `[Codex][rework]` 提交后交回 Claude Code 复审

## 审查范围

逐行阅读 bb9aed9..86b58f8 的全部 48 个文件：

- **两种内核：**
  - 随机数实现 `split_mix_64.gd` / `splitmix64.py`；
  - 行为树运行时与寻路的 wander 实现；
  - Simulation / Kernel 初始化随机流；
  - 两侧协议的 seed 校验和回合启动。
- **面板：** `gateway/hub.py` 的 start 判定与吸收、`recording.py` 的 seed 显示。
- **pysim.rl：** BatchEnv 的 seed 参数。
- **场景模型：** node_types 的两个新属性、`omit_default` 机制与导出、Schema 副本，以及 pysim 的校验。
- **编辑器：** 行为树节点名称、分组和两个新模板。
- **测试与对拍：** pysim 的 `test_wander.py`、parity 和 gateway parity 的种子用例；Godot 的运行时、模拟、格式、编解码、存取、导出、模型和行为树 UI 套件。
- **文档：** behavior_tree.md、scene_format.md、sim_protocol.md 及其 Schema 与反例、python_sim.md、README、导航。

独立核对：

1. **完整验证：** `./tools/verify.sh` 与 pysim.rl 的 torch 测试。
2. **导出字节稳定：** 用新提交的生成器重新生成全部 27 组红蓝 v3 地图集，与 sim-rl 的正式地图集逐文件比对。
3. **跨仓库影响：** sim-rl 依赖同级的 pysim，所以在新 pysim 上运行 sim-rl 的 pytest、standard-envs 的逐步等价工具和检查点复现工具。
4. **随机流派生：** 推导并实测两个角色的随机流在不同回合之间是否重合，见 R1。

## 结论

**返工 1 项（R1），其余复核通过。**

- **实现方式：** 两种内核的 SplitMix64、游走规则和取随机数的规则写法一致，并有共用的固定输入输出测试。
- **导出：** 新加的 `omit_default` 让两个游走属性取默认值时不写进导出，所以不用游走的已有场景导出逐字节不变。这一点计划没有写到，但它是满足 AC3 所必需的，做法正确，文档也已同步。
- **对拍：** 随机对拍用例中，每 4 个有 1 个加入行为树控制的游走角色，惯性取 0、65、100，种子显式给出，并包含非法种子的拒绝记录；三条链路逐字节一致。
- **问题：** 每个角色随机流的派生方式会让不同回合、不同角色的随机流完全重合（R1）。

## 独立实测

| 核对 | 结果 |
| --- | --- |
| `./tools/verify.sh` | 66 个套件全部 PASS，0 个失败；pysim 749 passed；用时 229 秒 |
| pysim.rl torch 测试 | 38 passed |
| 重新生成 27 组 v3 地图集 | 6,327 个文件（6,300 张图和 27 份清单）与 sim-rl 正式地图集逐字节相同 |
| 新 pysim 上的 sim-rl pytest | 236 passed |
| standard-envs 逐步等价工具 | 180 张正式测试图、11,359 步与 Gymnasium 相同 |
| 检查点复现工具 | c1 三族易档 300 行与正式评估相同，成功数 2 / 4 / 49 |

`./tools/verify.sh --native behavior_tree_ui` 没有复跑。这一处 UI 改动只是名称和分组字典里各加一项，执行者已运行 headless 与 native 各 63 项检查。

## 问题与处置

| ID | 位置与问题 | 证据 | 预期 | 验收方式 | 负责者 |
| --- | --- | --- | --- | --- | --- |
| R1 | **问题：** 角色随机流的初始状态是「回合 seed + 行动优先级」，导致不同回合、不同角色的随机流重合。<br>**位置：**<br>- `editor/core/sim/simulation.gd` 的 `seed + int(props.action_priority)`；<br>- `pysim/src/pysim/kernel.py` 的 `seed + props['action_priority']`；<br>- `docs/behavior_tree.md` 的规则说明。<br>**原因：** 初始状态相加，所以 (S, p) 与 (S+1, p−1) 得到同一条随机流。不传 seed 时种子就是回合号；评估中也常用 0、1、2…… 这样连续的 seed。这两种情况下，下一回合的某个守卫会逐个重复上一回合另一个守卫的随机数。计划 D1 写成了「回合种子 + 角色的行动优先级」，措辞像一个加法公式，执行者按字面实现；本意是每个角色一条独立的随机流，这是 PM 措辞的问题 | 审查脚本 `r1_overlap.py`：<br>- 两个守卫的区域形状相同、惯性都是 65，优先级分别为 2 和 3，使用默认种子；<br>- 守卫 A 在第 2 回合的 30 个动作，与守卫 B 在第 1 回合完全相同；<br>- 直接比较随机流时，(5, 2) 与 (6, 1) 的输出也完全相同 | **派生方式：** 初始状态改为 seed 与优先级的单射组合，即 `seed × 2³² + action_priority`，也就是 `(seed << 32) \| action_priority`。<br>- 种子上限为 2³¹−1，结果不超过有符号 64 位；<br>- 两种内核写法相同。<br>**文档：** behavior_tree.md 改为这条规则，并说明这样做的原因。<br>**不改：** 其他规则（取数顺序、高 32 位取模、默认种子取回合号）保持不变 | **固定向量：** 共用的 splitmix64 夹具增加至少一组「seed、优先级 → 前几个输出字」，两种内核都要测。<br>**派生测试：** 两种内核都测试 (S, p) 与 (S+1, p−1) 的随机流不同；测试种子 0–20 × 优先级 1–10 的所有组合，初始状态互不相同。<br>**回归：**<br>- `r1_overlap.py` 中的情形不再重复，可改写成一条 pysim 测试；<br>- 对拍重新运行，三条链路逐字节一致；<br>- `./tools/verify.sh` 通过，torch 测试通过，`git diff --check` 通过 | Codex |

**返工范围：** 只修 R1，不改其他行为。下列「后续项」不在本轮处理。

## 非阻塞后续项

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N1 | **默认种子在批量副本之间相同：**<br>- 不传 seed 时，BatchEnv 每个副本都从第 1 回合开始，种子都等于回合号，所以同一时刻各副本的守卫随机流完全一样；<br>- sim-rl 每抽一张图都新建环境，回合号从 1 重新开始，于是每张图的第一个回合都用种子 1；<br>- 这符合 D1「不传时取回合号」的规定，但用于训练会让多样性大幅下降 | 在阶段 3（D5）落实：工具包的训练环境，以及 Gymnasium / PettingZoo，都按副本从独立的随机流派生种子并显式传入，同时不改变选图的抽取顺序。下达阶段 3 指令时写明 |
| N2 | **GDScript 依赖 64 位整数溢出回绕：** 加法和乘法依赖有符号 64 位整数溢出后回绕。本机上已由 20 个完整输出字的夹具和对拍证实 | 以后在其他平台构建时，先跑同一夹具 |

## 验收证据与交接

审查脚本与日志在 `.godot/review-wander-faction-perception/phase1/`，都不入库：

| 核对 | 脚本 | 日志 / 产物 |
| --- | --- | --- |
| 完整验证、torch 测试、地图集重新生成、sim-rl 的测试和两个工具 | `rerun.sh` | `rerun.log`、`verify.log`、`torch-tests.log`、`regen-compare.json`、`sim-rl-pytest.log`、`sim-rl-equivalence.json`、`sim-rl-checkpoints.json` |
| R1 实测 | `r1_overlap.py` | `r1_overlap.log` |

- **测试环境：** 测试使用空闲端口；没有打开浏览器，也没有写入真实设置；没有关闭用户的编辑器或面板。
- **卫生检查：** 没有残留进程；sim-rl 只有 Finder 生成的 .DS_Store 未跟踪文件；sim-front 工作区只有本返工计划和索引的改动。

**交接：** Codex 只修 R1，写返工汇报并以 `[Codex][rework] wander-faction-perception: 阶段 1 修复 R1 …` 提交，然后交回 Claude Code 复审。阶段 2 等 R1 复审通过后再下达。两个仓库都不推送。
