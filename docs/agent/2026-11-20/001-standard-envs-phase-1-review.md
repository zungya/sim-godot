# standard-envs：阶段 1 验收

- 任务 ID：standard-envs
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者；「AC2 的警告：计划澄清」一节以 PM 身份撰写
- 状态：通过（阶段 1）。AC1–AC6 通过；AC2 的「无警告」按 PM 澄清判定；阶段 2 等待用户下达执行指令
- 依据：
  - [计划](../2026-11-19/002-standard-envs-plan.md)（交接提交 d1a6b83，用户确认）；
  - [阶段 1 执行汇报](../2026-11-19/003-standard-envs-phase-1-execution.md)（Codex）。
- Git 基线：sim-front d1a6b83e793e41f0b98fa8d847011c9da4e57227；sim-rl 66b6bb52a68c75f279aaba7852e1a55b621ad458
- 审查目标：
  - sim-rl a22a4bf02fe8f776b1c9754b76c06d92f008b366、c23bfdaa9874b00aa32c8171095d71fc9b35ac2e、ae415acdf15b9ca02e8301b01834381c9dc6e16d（实现、两处修正；测量使用 ae415ac）；
  - sim-front b0a7b7d（执行汇报、正式文档与索引）。
- 下一接手者：用户（决定何时下达阶段 2 执行指令）；阶段 2 由 Codex 在 sim-rl 执行

## 审查范围

逐行阅读 66b6bb5..ae415ac 的全部 14 个文件：

- **新包：** `packages/sim-rl-env` 的 pyproject、`gymnasium.py`、`rendering.py`、README；
- **登记：** `sim_rl_redblue/envs.py`，以及红蓝场景包和根工作区的 pyproject、uv.lock；
- **测试与工具：** `test_gymnasium_envs.py`、`tools/verify_standard_envs.py`；
- **文档：** sim-rl 的根 README、AGENTS.md、红蓝场景包 README。

sim-front 的 d1a6b83..b0a7b7d 只改了文档、汇报和索引。

独立核对五项：

1. **测试：** `uv sync --locked`、`uv run --locked pytest`、两个仓库的 `git diff --check`。
2. **复跑执行者的证据：** 检查点贪心复现、吞吐测量、key_door ×16 回归。
3. **扩大等价比对：** 在正式 v3 测试集上，9 个任务各取前 20 张图，用带种子的随机合法动作，把 Gymnasium 环境与 BatchTaskEnv 逐步比对，并检查每个观测都在声明的观测空间内。
4. **采样口径复现：** 计划只要求复现贪心结果。我另外按工具包的采样方式驱动 c1 的 seed 0 检查点：每张图开局设 torch 种子为「地图种子 + 0」，每次决策采样一次。然后与正式的采样评估逐图比对。
5. **依赖与锁文件：** 核对各包依赖、锁定版本，以及依赖方向测试是否覆盖新包。

## 结论

**通过。**

- **实现方式：** 新包以单个 BatchTaskEnv 为底层，只做张量到 numpy 的转换、掩码处理、选图和渲染，奖励与结局全部来自工具包。所以逐步等价是由实现结构保证的，测试和我的复跑都证实了这一点。
- **复现：** c1 检查点在新环境里的贪心和采样两种口径，都与正式评估逐图相同。
- **开销：** 包装层开销约 1.5%。
- **底层不变：** 工具包的依赖、训练、评估和检查点都没有变；key_door 回归通过。
- **测量纪律：** 执行者按 redblue-learnability 验收单 N1 的要求，先提交再测量；两次测量脚本出错后，都是提交修正再重测，汇报只用最终提交的数据。

## 验收项

| AC | 复核与证据 | 结论 |
| --- | --- | --- |
| AC1 | **依赖：**<br>- sim-rl-env 依赖 sim-rl 和 gymnasium，锁定为 1.4.0，numpy 2.5.5 随之进入；<br>- 工具包 sim-rl 的 pyproject 没有变化；<br>- stable-baselines3 和 sb3-contrib 锁定为 2.9.2，只在根工作区的 dev 依赖组里。<br>**依赖方向：** 已有的工作区测试遍历全部成员，新包也在其中，检查它不导入任何场景包。<br>**登记：** 9 个 id 在导入 `sim_rl_redblue.envs` 后可直接创建，带模块前缀的写法也可用，两种都有测试 | 通过 |
| AC2 | **观测与动作：**<br>- 观测为 grid、features、action_mask；二值项上界为 1，可累加的项为 +inf；vision_range、awareness_range 的上界按网格换算；<br>- 动作为 Discrete(9)。<br>**掩码：**<br>- 严格模式下，被掩码的动作和越界动作都报错，并且不改变回合；<br>- `masked_action="wait"` 时执行等待，并记录 original_action；<br>- `action_masks()` 返回副本。<br>**回合与参数：**<br>- 三种地图来源、reset 的 seed 和 map_seed、info 字段都有测试；<br>- 任务到时限为 terminated，纯内核的时间上限为 truncated；<br>- 10 种非法参数都会报错。<br>**check_env：** 9 个任务都通过；每次出现两条 +inf 上界提示，处理见下节 | 通过（按 PM 澄清） |
| AC3 | **执行者测试：** 9 个任务 × 3 张生成图逐步相同。<br>**我的扩大比对：** 9 个任务 × 20 张正式测试图，共 180 个回合、11,359 步：<br>- 观测、奖励、结束标志与 success / reason / metrics 全部相同；<br>- 每个观测都在观测空间内；<br>- 结局覆盖成功、被抓、警报和超时。<br>**检查点复现：** 我复跑贪心复现，三族 300 行与正式评估逐图相同，成功数为 2 / 4 / 49；我另做的采样口径复现也是 300 行全部相同，成功数为 6 / 13 / 85，与正式的主口径结果一致 | 通过 |
| AC4 | **确定性与向量化：**<br>- seed 相同，回合序列相同；<br>- SyncVectorEnv 和 AsyncVectorEnv（spawn）的轨迹与单独运行时相同，测试中考虑了 Gymnasium 1.x 的下一步自动重置。<br>**吞吐：** 我复测的包装层开销为 1.51%，执行者测得 1.31%，都在 10% 以内；吞吐表见「独立实测」 | 通过 |
| AC5 | **渲染：**<br>- ansi 和 rgb_array 都取自世界状态，包括摄像头当前的扫描格、开 / 毁的地形、物品和双方角色；<br>- 测试把观测清零后再渲染，画面中仍有双方角色、地形和摄像头。<br>**第三方库：** MaskablePPO（严格掩码）和 PPO（等待回退）各完整训练 256 步 | 通过 |
| AC6 | **文档：**<br>- 新包 README 写明 id、空间、掩码、选项、info、结束的含义、版本规则，以及 make、AsyncVectorEnv、SB3 三类示例；<br>- sim-rl 的根 README、AGENTS.md（包列表和依赖规则）、红蓝场景包 README，以及 sim-front 的 README、导航、Python 仿真文档和使用说明中英两版都已同步。<br>**验证：** pytest 190 passed；两个仓库的 `git diff --check` 都通过。<br>**key_door 回归：** 复跑后 metrics、曲线除计时外相同，12 个张量相同 | 通过 |

## AC2 的警告：计划澄清

- **矛盾：** 计划自相矛盾。D3 规定可累加的项以 +inf 为上界，AC2 又要求 check_env「没有警告」；而 Gymnasium 1.4 的 check_env 对每个含 +inf 上界的 Box 都会提示一次。grid 和 features 各一次，所以按 D3 实现一定会出现两条提示。这是计划的疏漏，不是执行问题。
- **执行者的处理：** 按 D3 实现，测试把提示限定为恰好这两条且内容一致，其他检查全部通过，并在汇报中如实说明。处理正确。
- **PM 澄清：** AC2 的「没有警告」理解为「除 D3 必然产生的两条上界提示外，没有其他警告」，AC2 判定通过，不返工。
- **不改用有限上界：** 有些项（事件计数、路线等待累计）没有自然的有限上界，硬写一个大数只是为了消掉提示，反而不真实。Gymnasium 中观测上界为无穷大的环境很常见，这类提示只是建议。
- **适用范围：** 阶段 2 的 PettingZoo 检查同样适用这条澄清。

## 独立实测

**测试：** `uv sync --locked` 正常；`uv run --locked pytest` 190 passed，用时 29.7 秒。

**吞吐：** 我复跑执行者的脚本，场景为入侵易档的训练种子 2，固定执行等待，每轮 4,000 次调用，共五轮，取中位数。测量时两个仓库都没有未提交的改动，提交号为 sim-rl ae415ac、sim-front b0a7b7d；整机空闲，顺序运行。

| 方式 | 执行者：步 / 秒 | 复测：步 / 秒 |
| --- | ---: | ---: |
| BatchTaskEnv ×1 | 1,528.0 | 1,592.8 |
| Gymnasium 单进程 | 1,508.2 | 1,569.0 |
| AsyncVectorEnv ×1 | 1,386.1 | 1,432.3 |
| AsyncVectorEnv ×4 | 4,210.6 | 4,627.2 |
| AsyncVectorEnv ×8 | 4,903.0 | 5,307.0 |

复测整体比执行者的结果高 3%–10%，相对关系一致。开到 8 个进程后增长放缓：4 个进程到 8 个进程只提高约 15%。

**扩大等价比对：** 下表是每个任务 20 个回合中的结局分布。

| 任务 | 步数 | 结局 |
| --- | ---: | --- |
| intrusion_easy | 485 | 被抓 12、警报 5、超时 3 |
| intrusion_medium | 460 | 被抓 12、警报 6、超时 2 |
| intrusion_hard | 703 | 被抓 16、警报 4 |
| pursuit_easy | 858 | 超时 10、被抓 10 |
| pursuit_medium | 1,105 | 被抓 13、超时 7 |
| pursuit_hard | 1,543 | 被抓 14、超时 6 |
| assault_easy | 1,150 | 超时 18、成功 1、出局 1 |
| assault_medium | 1,936 | 超时 17、出局 3 |
| assault_hard | 3,119 | 超时 19、出局 1 |

## 非阻塞后续项

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N1 | **吞吐的测量条件较窄：** 只测了入侵易档的一张图，而且固定执行等待。等待会让回合时长和守卫的行为都很单一，作为论文的环境性能数据代表性不足 | 第 4 步出图时，三族三档都用随机合法动作测量，按档报告；保留执行者的脚本作为基准 |
| N2 | **扩展到 8 个进程收益有限：** 吞吐从 4 个进程的约 4,600 步 / 秒只升到约 5,300，与本机核心类型有关（复测机为 Apple M5） | 论文中报告进程数与吞吐的关系时，写明机器配置 |

## 验收证据与交接

审查脚本在 sim-front 的 `.godot/review-standard-envs/phase1/`，产物在 sim-rl 的 `runs/review-standard-envs-phase-1/`，都不入库。

| 核对 | 脚本 | 日志 / 产物 |
| --- | --- | --- |
| pytest、检查点复现、吞吐、key_door 回归、扩大比对 | `rerun.sh`（复用执行者的 `verify_standard_envs.py`，以及上一任务的 `compare_runs.py`） | `rerun.log`；sim-rl 侧的 `uv-sync.log`、`pytest.log`、`checkpoint.json`、`throughput.json`、`key-door/`、`key-door-compare.json` |
| 逐步等价（正式测试集）与采样口径复现 | `broad_checks.py` | `broad-checks.log`、`broad-checks.json` |

- **测试环境：** 测试使用空闲端口；没有打开浏览器，也没有写入真实设置；没有启动面板或 Godot 编辑器。测试夹具用 Godot 无界面模式生成小地图集。
- **卫生检查：** 没有残留进程；sim-rl 工作区只有 Finder 生成的 .DS_Store 未跟踪文件；sim-front 工作区只有本验收单和索引的改动。

**交接：** 阶段 1 验收通过。阶段 2（PettingZoo 多智能体与控制分配）等待用户下达执行指令，由 Codex 在 sim-rl 执行。两个仓库都没有推送。
