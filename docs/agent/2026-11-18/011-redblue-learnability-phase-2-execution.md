# redblue-learnability 阶段 2 执行汇报

- 任务 ID：redblue-learnability
- 日期：2026-11-18（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：工程与实测结果待 Claude Code 验收，实验停止事项待 PM 决定
- 依据：[计划](008-redblue-learnability-plan.md)（380f431）、[阶段 1 验收](010-redblue-learnability-phase-1-review.md)（7bf83ad）及本轮阶段 2 授权
- sim-front 基线：`7bf83ad9a9a17ecde4496650f66e6fb98aaf5890`，本报告、文档和索引同提交
- sim-rl：`/Users/zungya/Project/godotProject/sim-rl` 的 main 分支，基线 `d6bea2428b7a68274039d7fe69556b0f69f55dc5`，本轮提交 `66b6bb52a68c75f279aaba7852e1a55b621ad458`
- 下一接手者：Claude Code

验证集选中 `c1`，并按 D7 设为九个任务的默认配置，但最终确认有未达标运行，依 D7 停止并交 PM。受影响的运行见 experiments.json。

## 完成与证据

| 验收项 | 实际结果 | 状态 |
| --- | --- | --- |
| AC5（D3、D6） | 9 组 v3 各 train 500 / validation 100 / test 100，共 6,300 张图，27 份清单校验文件 SHA-256 与三划分去重。v4 检查点绑定三份清单、网络和 gamma，拒绝旧版或不匹配内容。key_door ×16 指标、曲线与 12 个张量核对一致 | 已完成 |
| AC6（D1、D4） | 追逃红方只在到达出口时成功，超时 reason=timeout，蓝方互补。validation / test 都输出采样和贪心，按同一参数复跑的 JSON / CSV 逐字节相同 | 已完成 |
| AC7（D5） | 99 组 × 100 张测试图的 JSON / CSV 含均值和 95% CI。记录每个任务最强平凡策略并核对难度校准 | 已完成 |
| AC8（D6–D7） | 九次单图门槛及筛选、消融的实际运行情况见下 | 已完成 |
| AC9（D7） | 验证集选中 `c1`，并按 D7 设为九个任务的默认配置，但最终确认有未达标运行，依 D7 停止并交 PM。受影响的运行见 experiments.json。 | 未达成，交 PM |
| AC10（D8、D9） | 选中配置设为九个任务默认；N1–N3 整理、指定路径、两库文档与验证已完成 | 已完成 |

## 基线与难度校准

每行基于 100 张 v3 测试图。表中为成功率及 Wilson 95% CI。最强平凡基线从随机与九条固定动作取最大值，同成功率时取登记顺序靠前者。正式直冲按既有策略走静态最短路。三族易档直冲须在 10%–90%，难度上升时成功率不得提高。本轮基线在默认配置提升前运行，折扣为 c0 的 .99；复跑显式加 --profile c0，保持 return 的口径。此选项不改变三类基线的动作。

| 任务 | 直冲 | 最强平凡策略 | 最强平凡成功率 |
| --- | --- | --- | --- |
| intrusion_easy | 53.0% [43.3%, 62.5%] | random | 1.0% [0.2%, 5.4%] |
| intrusion_medium | 19.0% [12.5%, 27.8%] | random | 0.0% [0.0%, 3.7%] |
| intrusion_hard | 6.0% [2.8%, 12.5%] | random | 0.0% [0.0%, 3.7%] |
| pursuit_easy | 72.0% [62.5%, 79.9%] | random | 2.0% [0.6%, 7.0%] |
| pursuit_medium | 55.0% [45.2%, 64.4%] | random | 0.0% [0.0%, 3.7%] |
| pursuit_hard | 55.0% [45.2%, 64.4%] | random | 0.0% [0.0%, 3.7%] |
| assault_easy | 69.0% [59.4%, 77.2%] | random | 5.0% [2.2%, 11.2%] |
| assault_medium | 42.0% [32.8%, 51.8%] | random | 1.0% [0.2%, 5.4%] |
| assault_hard | 23.0% [15.8%, 32.2%] | random | 0.0% [0.0%, 3.7%] |

逐图和汇总 JSON / CSV 位于 `runs/redblue-learnability/baselines/<场景 id>/<策略>/test/`。每次运行的命令、耗时、配置和结果记录在 `runs/redblue-learnability/experiments.json`，日志位于 `runs/redblue-learnability-phase-2/commands/`。

## 单图门槛与配置

按 train 种子升序选第一张直冲成功的图，入侵 seed 2，追逃与据点 seed 0。每次 100 更新、204,800 次决策、BatchEnv ×16、rollout 128 和 CPU 4 线程。三个配置共用 lambda=.95、clip=.2、epochs=4、minibatch=256、entropy=.01、lr=.0003 和原奖励。c0 为 MaskedCNN / gamma .99，c1 为 MaskedCNN / gamma .999，c2 为自身中心 CNN / gamma .999。易档参数量分别为 1,261,386、1,261,386、4,415,594。最近 50 个回合的成功率达到 80% 才通过单图门槛。

| 配置 | 场景 | 地图 seed | 最近 50 回合成功 | 秒 | 决策/s | 达标 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| c0 | intrusion_easy | 2 | 0.0% | 276.58 | 740.5 | 否 |
| c0 | pursuit_easy | 0 | 0.0% | 272.78 | 750.8 | 否 |
| c0 | assault_easy | 0 | 100.0% | 343.27 | 596.6 | 是 |
| c1 | intrusion_easy | 2 | 100.0% | 312.98 | 654.4 | 是 |
| c1 | pursuit_easy | 0 | 90.0% | 327.10 | 626.1 | 是 |
| c1 | assault_easy | 0 | 100.0% | 355.70 | 575.8 | 是 |
| c2 | intrusion_easy | 2 | 0.0% | 596.33 | 343.4 | 否 |
| c2 | pursuit_easy | 0 | 100.0% | 601.66 | 340.4 | 是 |
| c2 | assault_easy | 0 | 100.0% | 631.10 | 324.5 | 是 |

曲线、配置、检查点和状态在 `runs/redblue-learnability/gate/<配置>/<场景 id>/`。用时与吞吐取 metrics.json，命令墙钟时间另存 experiments.json。

- c0 / intrusion_easy：最近 50 回合的窗口最高 0.0%，末次单图贪心为 timeout，60 步，动作计数 {'wait': 60}。
- c0 / pursuit_easy：最近 50 回合的窗口最高 0.0%，末次单图贪心为 timeout，60 步，动作计数 {'wait': 60}。
- c2 / intrusion_easy：最近 50 回合的窗口最高 0.0%，末次单图贪心为 timeout，60 步，动作计数 {'down': 31, 'up': 29}。

## 筛选、确认与默认配置

验证集选中 `c1`，并按 D7 设为九个任务的默认配置，但最终确认有未达标运行，依 D7 停止并交 PM。受影响的运行见 experiments.json。

300 更新达到 614,400 决策。筛选按第 100、200、300 次更新保存检查点，单轮训练结束后顺序评估这三份参数。选择依据为第 300 次更新的采样验证结果，验证结果未反馈至该轮训练。所有筛选验证结果和测试集确认 / 消融见 experiments.json 的 screen、selection、test 记录。训练曲线在 `runs/redblue-learnability/train/<配置>/<场景 id>/seed<k>/curve.csv`。

单图门槛合格配置为 ['c1']；三族验证集采样成功率最小值为 {'c1': 0.08}，按最大最小值及既定平局规则选中 c1。测试集不参与此选择。

| 配置 | 场景 | 训练 seed | 训练秒 | 决策/s | validation 采样（100 / 200 / 300） | validation 贪心（100 / 200 / 300） |
| --- | --- | ---: | ---: | ---: | --- | --- |
| c0 | intrusion_easy | 0 | 969.64 | 633.6 | 0.0% / 0.0% / 0.0% | 0.0% / 0.0% / 0.0% |
| c0 | pursuit_easy | 0 | 966.14 | 635.9 | 0.0% / 0.0% / 0.0% | 0.0% / 0.0% / 0.0% |
| c0 | assault_easy | 0 | 991.84 | 619.5 | 37.0% / 70.0% / 86.0% | 22.0% / 40.0% / 43.0% |
| c1 | intrusion_easy | 0 | 1015.09 | 605.3 | 0.0% / 6.0% / 8.0% | 0.0% / 0.0% / 2.0% |
| c1 | pursuit_easy | 0 | 972.38 | 631.9 | 0.0% / 0.0% / 15.0% | 0.0% / 0.0% / 2.0% |
| c1 | assault_easy | 0 | 977.68 | 628.4 | 31.0% / 42.0% / 83.0% | 13.0% / 13.0% / 43.0% |
| c2 | intrusion_easy | 0 | 1878.39 | 327.1 | 0.0% / 24.0% / 38.0% | 0.0% / 18.0% / 31.0% |
| c2 | pursuit_easy | 0 | 1870.14 | 328.5 | 43.0% / 63.0% / 80.0% | 42.0% / 46.0% / 60.0% |
| c2 | assault_easy | 0 | 1833.71 | 335.1 | 44.0% / 86.0% / 90.0% | 41.0% / 53.0% / 58.0% |
| c1 | intrusion_easy | 1 | 991.54 | 619.6 | — | — |
| c1 | intrusion_easy | 2 | 998.32 | 615.4 | — | — |
| c1 | pursuit_easy | 1 | 977.76 | 628.4 | — | — |
| c1 | pursuit_easy | 2 | 997.74 | 615.8 | — | — |
| c1 | assault_easy | 1 | 987.94 | 621.9 | — | — |
| c1 | assault_easy | 2 | 987.99 | 621.9 | — | — |

| 配置 | seed 0 消融场景 | test 采样 | test 贪心 |
| --- | --- | --- | --- |
| c0 | intrusion_easy | 0.0% [0.0%, 3.7%] | 0.0% [0.0%, 3.7%] |
| c0 | pursuit_easy | 0.0% [0.0%, 3.7%] | 0.0% [0.0%, 3.7%] |
| c0 | assault_easy | 90.0% [82.6%, 94.5%] | 50.0% [40.4%, 59.6%] |
| c1 | intrusion_easy | 6.0% [2.8%, 12.5%] | 2.0% [0.6%, 7.0%] |
| c1 | pursuit_easy | 13.0% [7.8%, 21.0%] | 4.0% [1.6%, 9.8%] |
| c1 | assault_easy | 85.0% [76.7%, 90.7%] | 49.0% [39.4%, 58.7%] |
| c2 | intrusion_easy | 38.0% [29.1%, 47.8%] | 24.0% [16.7%, 33.2%] |
| c2 | pursuit_easy | 66.0% [56.3%, 74.5%] | 58.0% [48.2%, 67.2%] |
| c2 | assault_easy | 90.0% [82.6%, 94.5%] | 64.0% [54.2%, 72.7%] |

| 场景 | 训练 seed | 采样成功率与区间 | 贪心成功率与区间 | 超过平凡基线区间 |
| --- | ---: | --- | --- | --- |
| intrusion_easy | 0 | 6.0% [2.8%, 12.5%] | 2.0% [0.6%, 7.0%] | 否 |
| intrusion_easy | 1 | 7.0% [3.4%, 13.7%] | 0.0% [0.0%, 3.7%] | 否 |
| intrusion_easy | 2 | 0.0% [0.0%, 3.7%] | 0.0% [0.0%, 3.7%] | 否 |
| pursuit_easy | 0 | 13.0% [7.8%, 21.0%] | 4.0% [1.6%, 9.8%] | 是 |
| pursuit_easy | 1 | 13.0% [7.8%, 21.0%] | 2.0% [0.6%, 7.0%] | 是 |
| pursuit_easy | 2 | 25.0% [17.5%, 34.3%] | 5.0% [2.2%, 11.2%] | 是 |
| assault_easy | 0 | 85.0% [76.7%, 90.7%] | 49.0% [39.4%, 58.7%] | 是 |
| assault_easy | 1 | 86.0% [77.9%, 91.5%] | 47.0% [37.5%, 56.7%] | 是 |
| assault_easy | 2 | 78.0% [68.9%, 85.0%] | 36.0% [27.3%, 45.8%] | 是 |

- intrusion_easy seed 0 (sampled) 的逐图结局计数为 {'eliminated': 62, 'alarm': 22, 'timeout': 10, 'success': 6}。

- intrusion_easy seed 0 (greedy) 的逐图结局计数为 {'eliminated': 39, 'timeout': 45, 'alarm': 14, 'success': 2}。

- intrusion_easy seed 1 (sampled) 的逐图结局计数为 {'eliminated': 65, 'alarm': 13, 'success': 7, 'timeout': 15}。

- intrusion_easy seed 1 (greedy) 的逐图结局计数为 {'timeout': 59, 'eliminated': 33, 'alarm': 8}。

- intrusion_easy seed 2 (sampled) 的逐图结局计数为 {'timeout': 60, 'eliminated': 38, 'alarm': 2}。

- intrusion_easy seed 2 (greedy) 的逐图结局计数为 {'timeout': 62, 'eliminated': 38}。

## 未达标运行的行为复核

从每个未达标运行的正式测试结果中，按地图种子取前两张失败图，使用原检查点与原评估种子重放；核对成功、结局、步数、return 与全部指标完全相同。采样复核不更换随机种子，不训练、不选配置。完整逐步动作与位置在 `runs/redblue-learnability-phase-2/behavior-analysis.json`。

入侵 seed 0、1 的采样策略会移动，但仍大量被捕或触发警报；贪心重放出现方向重复、往返和原地等待。seed 2 的两种口径均明显退化为等待。c1 的单图门槛通过，未转化为稳定的多图入侵能力。c2 的 seed 0 多图结果较高，但它未通过入侵单图门槛，不能根据消融测试结果事后替换候选配置。后续实验由 PM 决定。

- intrusion_easy 训练 seed 0 / sampled / 地图 seed 1000000：eliminated，13 步，动作 {'up': 6, 'right': 4, 'left': 2, 'down': 1}，经过 11 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 0 / sampled / 地图 seed 1000001：eliminated，10 步，动作 {'left': 6, 'right': 2, 'up': 1, 'down': 1}，经过 5 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 0 / greedy / 地图 seed 1000000：eliminated，14 步，动作 {'up': 10, 'down': 4}，经过 8 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 0 / greedy / 地图 seed 1000001：eliminated，14 步，动作 {'left': 14}，经过 2 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 1 / sampled / 地图 seed 1000000：eliminated，24 步，动作 {'up': 6, 'right': 5, 'wait': 8, 'left': 3, 'down': 2}，经过 10 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 1 / sampled / 地图 seed 1000001：eliminated，51 步，动作 {'left': 13, 'wait': 7, 'up': 13, 'down': 16, 'right': 2}，经过 17 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 1 / greedy / 地图 seed 1000000：timeout，60 步，动作 {'wait': 60}，经过 1 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 1 / greedy / 地图 seed 1000001：eliminated，48 步，动作 {'down': 23, 'left': 3, 'up': 22}，经过 7 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 2 / sampled / 地图 seed 1000000：timeout，60 步，动作 {'wait': 58, 'right': 2}，经过 3 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 2 / sampled / 地图 seed 1000001：eliminated，13 步，动作 {'wait': 13}，经过 1 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 2 / greedy / 地图 seed 1000000：timeout，60 步，动作 {'wait': 60}，经过 1 个不同格，原地动作或往返见位置轨迹。

- intrusion_easy 训练 seed 2 / greedy / 地图 seed 1000001：eliminated，13 步，动作 {'wait': 13}，经过 1 个不同格，原地动作或往返见位置轨迹。

D7 共 24 次训练、11,059,200 次决策，命令墙钟合计 21156.52 秒（约 5 小时 53 分）；生成、基线、训练与正式评估的 174 条 CLI 命令墙钟合计 22263.60 秒（约 6 小时 11 分）。单图选择、key_door 回归与行为复核另记，未增加 PPO 训练预算。

## 回归、验证与交接

- 先将场景连接到生成器 v3，恢复 153 项 pytest 通过，见 `pytest-v3-recovery.log`。
- 最终 `uv sync --locked` 与 `uv run --locked pytest` 通过，161 passed, 1 warning in 19.52s。日志在 `runs/redblue-learnability-phase-2/`。
- 产物完整性复核通过：183 份逐图 / 汇总 JSON / CSV、18,300 个正式评估回合、24 次完整预算训练与 45 份里程碑检查点，详见 `artifact-validation.log` 及 experiments.json 的 artifact_validation。行为重放 12 回合，详见 behavior_replay。
- key_door ×16 与 `runs/batch` 对照，25 更新、51,200 决策、45.74 秒、1119.4 决策/s，贪心 21 步。除计时外 metrics 和 curve 逐项相同，12 个张量、训练配置与形状相同。日志与新产物位于同一核对目录。
- 两库 `git diff --check` 通过。sim-front 改动仅为正式文档、汇报和索引。生成器、pysim、观测编码、导出和协议源码保持基线。
- 本阶段未运行 sim-front 的 verify.sh；该仓库只有文档改动，按阶段 2 验证清单运行 sim-rl 的同步与 pytest，以及两个仓库的 diff 检查。
- 文档逐项同步：sim-rl 根 README、AGENTS.md、工具包 README、红蓝场景包 README 与钥匙开门 README 中的当前检查点版本；sim-front 根 README、docs/README.md 导航、docs/redblue_scenarios.md、docs/python_sim.md、docs/roadmap.md、使用说明中英两版。红蓝任务说明均采用追逃到出口成功的新定义，当前地图集为 v3 三划分、检查点为 v4。历史交接和明确标注的历史实验记录保持原文。
- DatasetSpec 由场景提供清单格式、种子区间和产物路径。场景复用 DEFAULT_GODOT。Wilson 的 0 与 1 端点已固定并测试。N4 留给原计划的后续步骤。
- 生成、训练、评估和验证顺序执行。原 v2 数据和旧运行目录保留。两库均为本地提交。

请 Claude Code 复核相应 AC 与实验停止或选择记录。阶段 2 之后的工作等待新的指令。
