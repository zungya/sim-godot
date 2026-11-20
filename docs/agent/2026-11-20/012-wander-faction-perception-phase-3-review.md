# wander-faction-perception：阶段 3 验收

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 3），任务完成。AC8–AC10 通过；阶段 1 验收单的 N1 已在本阶段落实
- 依据：
  - [计划](004-wander-faction-perception-plan.md)（交接提交 bb9aed9，用户确认）；
  - [阶段 1 验收单](008-wander-faction-perception-phase-1-review.md)（b708d54）；
  - [阶段 2 验收单](010-wander-faction-perception-phase-2-review.md)（3955522）；
  - [阶段 3 执行汇报](011-wander-faction-perception-phase-3-execution.md)（Codex）。
- Git 基线：sim-front 3955522b4139a238be87c0de5931514710f597cc；sim-rl b105c7e16eaf9d281f8571cf4352bf91e297733c
- 审查目标：
  - sim-rl c03d6bc03e12e9d2aa831bb23e04071f1111434b（代码、测试与文档）；
  - sim-front fbdd687（执行汇报、Python 仿真文档与索引）。
- 下一接手者：用户（主线第 3 步「多智能体与自博弈训练」需要新的 PM 计划）

## 审查范围

逐行阅读 b105c7e..c03d6bc 的全部 16 个文件：

- **工具包：**
  - 新增 `seeding.py`，包含按副本的独立内核随机流 `EpisodeSeeds` 和整批校验 `slot_seeds`；
  - BatchTaskEnv、DatasetBatchEnv、MultiTaskEnv、PanelEnv / PanelVectorEnv 接受种子；Client 的 start / reset 可以带 seed；
  - PPO 在副本结束重置时传入种子；CLI 为每次训练建立按副本的种子流。
- **标准环境包：** Gymnasium 和 PettingZoo 的 reset 为内核建立独立于抽图的随机流。
- **测试与文档：** `test_episode_seeds.py`、`test_panel_seeding.py`、`test_scenarios.py` 的新增部分，以及三个包的 README。

sim-front 的 3955522..fbdd687 只改了执行汇报、python_sim.md 和索引。

独立核对四项：

1. **测试：** `uv sync --locked`、`uv run --locked pytest`，两个仓库的 `git diff --check`。
2. **回归复跑：**
   - standard-envs 的逐步等价工具和检查点复现工具；
   - key_door ×16 训练，与 runs/batch 比对。
3. **红蓝训练路径抽查：** 用 c1 配置重跑入侵易档 seed 2 的前 10 次更新，与 redblue-learnability 的正式运行比对曲线。这一项同时检查：地图集训练的抽图顺序和 PPO 结果，没有因为新增内核种子而改变。

## 结论

**通过，wander-faction-perception 任务完成。**

- **种子的来源：** 按副本从独立的随机流派生内核种子。随机流由训练种子或 reset 的 seed 加副本编号生成，与原有的抽图随机流、PyTorch 随机流完全分开。因此：
  - 含随机游走的场景，在不同副本、不同回合各不相同，同一个 seed 下可以完整复现；
  - 不含游走的场景（包括全部红蓝 v3 正式地图和 key_door）行为逐项不变。
- **阶段 1 的 N1 已落实：** CLI 训练（进程内和面板两种后端）、地图集训练和两种标准接口，都会显式传入每个副本的种子。
- **共享感知：** 在开启共享的测试场景中，PettingZoo 的蓝方学习者能看到只被摄像头发现的红方；红方在 Gymnasium 和 PettingZoo 中的观测都不受影响。

## 验收项

| AC | 复核与证据 | 结论 |
| --- | --- | --- |
| AC8 | **工具包：**<br>- BatchTaskEnv、DatasetBatchEnv、MultiTaskEnv 和面板环境在构造或 start、reset 时接受种子；<br>- DatasetBatchEnv 把首轮内核种子单独设为 `kernel_seed` 参数，与原有的抽图 `seed` 分开；<br>- 一批种子里只要有一个非法，整批都拒绝，所有副本保持原状。<br>**测试：**<br>- 同一批的两个副本游走轨迹不同；<br>- 副本反序重置、只重置部分副本时都正确；<br>- 同一种子流可以重放，下一个回合与前一回合不同；<br>- 地图集环境的抽图历史与原随机流逐项相同；<br>- 面板实际发出的 start / reset 消息带对应的 seed；<br>- CLI 训练路径中，2 次 start 和 8 次 reset 用了 10 个不同的种子。<br>**标准接口：**<br>- Gymnasium 和 PettingZoo 的 reset(seed) 可以重放，下一回合可以复现，不同 seed 结果不同；<br>- 抽图顺序与原随机流一致 | 通过 |
| AC9 | **测试场景：** 由入侵易档导出改写，红方站在摄像头的扫描格内，但在蓝方个人视野之外。<br>**结果：**<br>- 开启蓝方共享时，PettingZoo 蓝方的 seen_enemy 在该格为 1，关闭时为 0；<br>- 两种情况下，Gymnasium 的红方观测逐项相同，并且与 PettingZoo 的红方观测一致 | 通过 |
| AC10 | **复跑：**<br>- pytest 244 passed；<br>- 逐步等价工具：180 张正式测试图、11,359 步与 Gymnasium 相同；<br>- 检查点复现：300 行与正式评估相同，成功数 2 / 4 / 49；<br>- key_door ×16：metrics、曲线除计时外相同，12 个张量相同；<br>- c1 入侵易档 seed 2 的前 10 次更新，曲线与正式运行逐行相同。<br>**文档：** 三个 sim-rl README 与 sim-front 的 python_sim.md 已同步。<br>**diff 检查：** 两个仓库都通过 | 通过 |

## 独立实测

| 核对 | 结果 |
| --- | --- |
| `uv sync --locked`、`uv run --locked pytest` | 正常；244 passed，用时 48.7 秒 |
| standard-envs 逐步等价工具 | 180 张图、11,359 步与 Gymnasium 相同（sim-rl c03d6bc、sim-front fbdd687） |
| 检查点复现工具 | 300 行与正式评估相同，成功数 2 / 4 / 49 |
| key_door ×16 与 runs/batch | metrics、曲线除计时外相同，12 个张量相同 |
| c1 入侵易档 seed 2 前 10 次更新 | 曲线 10 行与正式运行逐行相同（不计时间字段） |
| 两个仓库的 `git diff --check` | 通过 |

## 非阻塞后续项

- **阶段 2 验收单的两项，留给第 3 步设计蓝方观测时一并处理：**
  - N1：检测区的覆盖格也会「看到」物品；
  - N2：开启共享后，观测生成变慢。
- **新增：直接调用 PPO 时需要自己传种子。** 不经过 CLI、直接调用 `train` 时，需要像 README 所写那样传入 `EpisodeSeeds`；不传时，各副本使用内核默认的回合号种子。这符合 D5「不传时行为和现在相同」，第 3 步写训练代码时注意即可。

## 第 2b 步收尾

主线第 2b 步交付完成。第 3 步可以直接使用：

- **带种子的守卫随机游走：** 行为树的 wander 节点，以及「游走」「游走守卫」两个模板；
- **固定循环巡逻：** 路线模式选 loop；
- **阵营共享感知：** 角色属性 faction_sharing；
- **种子可控：** 训练和两种标准接口都已按副本接入种子。

第 3 步规划时需要先定：

- **守方变体：** 红蓝生成器是否新增守方变体，包括循环路线、游走守卫和开启共享；
- **红方训练：** 红方面对多种守方的训练安排；
- **蓝方任务：** 蓝方的「防守」和「抓捕」两种任务，以及团队奖励；
- **训练基础设施：**
  - 全局状态 `state()`；
  - 默认网络选 c1 还是 c2；
  - 自博弈的形式；
  - 是否需要原生的异步 AEC 接口。

## 验收证据与交接

审查脚本与日志在 sim-front 的 `.godot/review-wander-faction-perception/phase3/`，训练产物在 sim-rl 的 `runs/review-wander-faction-perception-phase-3/`，都不入库：

| 核对 | 脚本 | 日志 / 产物 |
| --- | --- | --- |
| pytest、两个工具、key_door、c1 前 10 次更新 | `rerun.sh` | `rerun.log`、`pytest.log`、`equivalence.json`、`checkpoints.json`、`key-door-compare.json`、`c1-prefix-compare.json` |

- **测试环境：** 测试使用空闲端口；没有打开浏览器，也没有写入真实设置；没有关闭用户的编辑器或面板。
- **卫生检查：** 没有残留进程；sim-rl 只有 Finder 生成的 .DS_Store 未跟踪文件；sim-front 工作区只有本验收单和索引的改动。

**交接：** 阶段 3 验收通过，wander-faction-perception 任务完成。主线第 3 步「多智能体与自博弈训练」等待用户发起规划。两个仓库都没有推送。
