# redblue-scenarios 阶段 2 执行汇报

- 任务 ID：redblue-scenarios；阶段 2（D6–D8、D10；AC8–AC12）。
- 日期：2026-11-18（Asia/Singapore）。
- 内容作者：Codex；当前角色：执行者。
- 状态：实现与固定预算实验已交付；AC11 未达标族按 D8 交 PM，待 Claude Code 验收其余 AC。
- 依据：[原计划](001-redblue-scenarios-plan.md)，计划提交 `10b70195c2a322dd1b4a471274c54a7631a131b6`；[阶段 1 验收](005-redblue-scenarios-phase-1-review.md)，用户本轮只授权阶段 2。
- sim-front 基线：`463fcecca04d735f5600bbba3124f07a5bff9e7d`；本次仅正式文档、汇报、索引，head 为本报告所在提交，不预填自身 SHA。
- sim-rl 路径：`/Users/zungya/Project/godotProject/sim-rl`；分支 main；基线 `323d326c72e1c23588399963adaac07a7df894db`；本次全部代码提交：`d6bea2428b7a68274039d7fe69556b0f69f55dc5`。
- 下一接手者：Claude Code；可学习性未达标的族另交 PM 决定，不自行调整计划或扩大训练。

## 完成与证据

| AC | 实际结果与证据 | 状态 |
| --- | --- | --- |
| AC8 | DatasetSpec 调用 v2 Godot 生成器；Mapset 校验身份、划分、文件 SHA-256、路径、种子和布局；每槽独立抽图流，按回合更换并重建任务。测试覆盖复现、reset 顺序独立、拒绝损坏、同场景换清单 / 换档拒绝。key_door ×16 与 runs/batch 除计时外逐项一致，12 张量相同 | 已完成 |
| AC9 | scenarios/redblue 的 common 和三族目录；九个红方 entry points；三种 BlueTask 不登记，覆盖脚本对局、胜负互补、超时、警报、抓捕、伤亡、同刻胜负与奖励；依赖方向测试通过 | 已完成 |
| AC10 | 9 组 × 2 基线 × 100 测试图，各有逐图与汇总 JSON / CSV，95% CI；三族易档直冲均在 10%–90%，三档不升高 | 已完成 |
| AC11 | 3 族易档 × seed 0/1/2，全部完成固定 100 更新、逐图评估；未达标：intrusion, assault。数值与分析见下，不宣称可学习性通过 | 未达标，按 D8 交 PM |
| AC12 | 工作区、锁文件、文档与 D10 路径同步；uv sync --locked、pytest、两仓 git diff --check 通过；data/runs 不入库 | 已完成 |

## 实现与契约

- 地图集位于 `data/redblue/v2/<族>/<档>/<train|test>/`，共 4500 张训练图、900 张测试图；每组默认种子 train=0–499、test=1000000–1000099。18 份清单逐文件校验，九组划分无布局交集。生成日志：`runs/redblue-scenarios-phase-2/generate*.log`；完整图集绑定与 27 份报告清单在同目录 `artifacts.json`，本机版本在 `environment.json`。
- DatasetBatchEnv 组合单图公开 BatchEnv；每槽 Random(seed + slot × 1000003)，每次 reset 均匀有放回抽图，不消耗 torch RNG。测试评估清单全遍历，不随机抽测试图。面板仍为单图演示与评估。
- 工具包新增 MaskedCNN、StaticPaths / distance_potential、终止辅助、随机 / 静态直冲策略和逐图报告。九个任务各自登记，红蓝规则留在场景包，工具包不导入场景。
- 掩码 CNN 沿用既有两层 32 通道卷积与 256/128 全连接结构；key_door 的任务、网络源文件未改，PPO 运算顺序未改。奖励为终止 ±10、每 tick −0.01、失败动作 −0.05、拾取 +1；可选最短路势能系数 −0.1。
- 外部任务若同刻成功与警报 / 红方出局，按失败优先；追逃超时存活成功，据点消灭全部守卫成功。仿真输出与事件顺序不变。正式判定及可用动作顺序与阶段 1 摸底脚本不完全相同，因此本表基线独立保存，不覆盖摸底结果。
- 检查点升为 sim-rl-policy v3：单图绑定 kind=scene / sha256；图集绑定 kind=dataset、生成器版本、族、档、网格、train/test 清单 SHA-256；场景 id 和编码形状同时核对。旧 v1/v2 明确拒绝并提示重新训练，不迁移旧 runs。
- 不修改 sim-front 生成器、仿真、pysim、导出、观测、事件、协议；不登记蓝方训练，不推进主线后续步骤。

## 基线与校准

每项 100 图；表内为成功率 [Wilson 95% CI]。随机 seed=0，每张图的 RNG seed=图种子+0；直冲按 up/down/left/right 打破静态 BFS 平局，忽略对手和检测。hard 的直冲拥有完整静态地形，不等同 local 观测学习者。

| 场景 | 随机 | 直冲 |
| --- | --- | --- |
| intrusion_easy | 1.0% [0.2%, 5.4%] | 46.0% [36.6%, 55.7%] |
| intrusion_medium | 0.0% [0.0%, 3.7%] | 11.0% [6.3%, 18.6%] |
| intrusion_hard | 0.0% [0.0%, 3.7%] | 10.0% [5.5%, 17.4%] |
| pursuit_easy | 38.0% [29.1%, 47.8%] | 74.0% [64.6%, 81.6%] |
| pursuit_medium | 27.0% [19.3%, 36.4%] | 69.0% [59.4%, 77.2%] |
| pursuit_hard | 23.0% [15.8%, 32.2%] | 46.0% [36.6%, 55.7%] |
| assault_easy | 12.0% [7.0%, 19.8%] | 70.0% [60.4%, 78.1%] |
| assault_medium | 0.0% [0.0%, 3.7%] | 34.0% [25.5%, 43.7%] |
| assault_hard | 0.0% [0.0%, 3.7%] | 23.0% [15.8%, 32.2%] |

全部产物：`runs/redblue/<场景 id>/baselines/<random|greedy>/test/` 下的 `per_map.json`、`per_map.csv`、`summary.json`、`summary.csv`。除了共同成功率、回合长度与回报，包含入侵检测 / 抓捕 / 首次检测，追逃抓捕 / 存活，据点红方 / 守卫伤亡与占领时间。未发生的条件指标为 null，均值与区间单独报告有效 n；布尔指标 Wilson，其余均值正态近似，单个条件样本不估计区间。

## 固定预算训练与可学习性

每次 204800 决策、100 更新、BatchEnv ×16、rollout=128、CPU 4 线程；seed=0/1/2。gamma=.99、lambda=.95、clip=.2、epochs=4、minibatch=256、entropy=.01、lr=.0003、max_time=3600、shaping=true。新任务选择 100 更新固定预算；网络、PPO 参数与奖励在九次运行中一致，未为任何 seed 改网络或调参，未加示范、课程或策略输入。

```sh
uv run --locked sim-rl train <族>_easy --backend batch --seed <0|1|2> --output runs/redblue/<族>_easy/ppo-seed<k>
uv run --locked sim-rl evaluate <族>_easy runs/redblue/<族>_easy/ppo-seed<k>/policy.pt --backend batch --output runs/redblue/<族>_easy/ppo-seed<k>/eval/test
```

训练时只定期检查第一张训练图，不用测试集提前停止。下表时间与吞吐来自 metrics，包含采样、更新和定期训练图评估，不含进程启动；完整命令和 subprocess wall time 另在 experiments.json。每次结束后贪心评估全部 100 张测试图；三个 seed 分别比较 CI，不把相同地图的三次结果当作 300 个独立样本。

| 场景 | seed | 训练秒 | 决策/s | 测试成功率 [95% CI] | CI 下界高于随机上界 |
| --- | --- | --- | --- | --- | --- |
| intrusion_easy | 0 | 325.56 | 629.1 | 0.0% [0.0%, 3.7%] | 否 |
| intrusion_easy | 1 | 336.86 | 608.0 | 0.0% [0.0%, 3.7%] | 否 |
| intrusion_easy | 2 | 336.01 | 609.5 | 0.0% [0.0%, 3.7%] | 否 |
| pursuit_easy | 0 | 318.58 | 642.8 | 70.0% [60.4%, 78.1%] | 是 |
| pursuit_easy | 1 | 313.02 | 654.3 | 67.0% [57.3%, 75.4%] | 是 |
| pursuit_easy | 2 | 355.27 | 576.5 | 67.0% [57.3%, 75.4%] | 是 |
| assault_easy | 0 | 325.99 | 628.2 | 6.0% [2.8%, 12.5%] | 否 |
| assault_easy | 1 | 322.12 | 635.8 | 26.0% [18.4%, 35.4%] | 否 |
| assault_easy | 2 | 322.76 | 634.5 | 18.0% [11.7%, 26.7%] | 否 |

曲线与检查点：`runs/redblue/<族>_easy/ppo-seed<k>/curve.csv`、`metrics.json`、`status.jsonl`、`policy.pt`；测试在 `eval/test/`。核对清单：`runs/redblue-scenarios-phase-2/experiments.json`，驱动与逐次命令日志同目录；原有 runs 不覆盖。训练、基线和 pytest 顺序运行，未与其他测量并行。

### 结果分析与 PM 事项

- intrusion seed 0：测试结局 {'timeout': 63, 'eliminated': 37}；最终第一张训练图贪心动作计数 {'wait': 17}。
- intrusion seed 1：测试结局 {'timeout': 63, 'eliminated': 37}；最终第一张训练图贪心动作计数 {'wait': 17}。
- intrusion seed 2：测试结局 {'timeout': 63, 'eliminated': 37}；最终第一张训练图贪心动作计数 {'wait': 17}。
- pursuit seed 0：测试结局 {'success': 70, 'eliminated': 30}；其中到达时限的成功 70 图，时限前出口成功 0 图；最终第一张训练图贪心动作计数 {'up': 60}。
- pursuit seed 1：测试结局 {'eliminated': 33, 'success': 67}；其中到达时限的成功 67 图，时限前出口成功 0 图；最终第一张训练图贪心动作计数 {'down': 60}。
- pursuit seed 2：测试结局 {'eliminated': 33, 'success': 67}；其中到达时限的成功 67 图，时限前出口成功 0 图；最终第一张训练图贪心动作计数 {'down': 60}。
- assault seed 0：测试结局 {'timeout': 94, 'success': 6}；成功中有占领信号 0 图，无占领信号而消灭全部守卫 6 图；最终第一张训练图贪心动作计数 {'right': 60}。
- assault seed 1：测试结局 {'timeout': 70, 'eliminated': 4, 'success': 26}；成功中有占领信号 0 图，无占领信号而消灭全部守卫 26 图；最终第一张训练图贪心动作计数 {'up': 32, 'down': 28}。
- assault seed 2：测试结局 {'timeout': 82, 'success': 18}；成功中有占领信号 0 图，无占领信号而消灭全部守卫 18 图；最终第一张训练图贪心动作计数 {'right': 60}。

未达标族为 intrusion, assault。这些证据不足以证明三族易档均可学习；保留失败曲线与逐图结果交 PM。追逃的所有成功均为存活至时限，未证明出口导航；入侵表现为被动等待，据点的部分策略在两个方向摆动或重复撞墙。当前固定 CNN / 奖励与预算在多地图上出现低成功率，至少存在探索与空间目标泛化不足的迹象；这是从动作、回报与结局作出的分析，未进一步区分探索不足、训练 / 测试泛化或随机采样 / 贪心动作差异，也未修改观测 / 网络。已执行的尝试为预先固定的三个 seed，未追加预算或调参。若要课程、网络结构或奖励调整，由 PM 另作决策。

## key_door 回归与验证

`uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --output runs/redblue-scenarios-phase-2/key-door-regression`：25 更新、51200 决策、45.02 秒、1137.3 决策/s；最终 21 步成功。metrics 与曲线递归排除 seconds / decisions_per_second 后与 runs/batch 完全相同；12 个 state 张量逐个 torch.equal，配置与编码尺寸相同。原始产物保留，新增 comparison.json 和训练日志。

- `uv sync --locked`：通过，日志 `runs/redblue-scenarios-phase-2/uv-sync.log`。
- `uv run --locked pytest`：153 passed, 1 warning in 17.52s；日志 `runs/redblue-scenarios-phase-2/pytest.log`。包含全部既有回归与新增图集、指标和场景测试。
- 两仓 `git diff --check`：退出 0。sim-front 只有文档改动；本阶段未重跑 verify.sh（用户本阶段要求 RL 测试与两仓 diff 检查，生成器 / 对拍未改）。
- 端口均为空闲 loopback；未使用 5577/5578/8765/8766，未打开真实浏览器或改真实配置，未关闭用户进程。环境继承 HOME，未改全局 Git 身份。

## 文档同步与交接

- sim-rl：根 README 的结构、入口与检查点；工具包 README 的 dataset / outcome / CNN / 指标接口；红蓝包 README 的任务、奖励、蓝方、参数、命令、基线与结果限制；key_door README 当前命令与检查点 v3（历史 v2 实验段落保留）；AGENTS 的可选通用网络与检查点说明。
- sim-front：README、docs/README 导航、docs/redblue_scenarios 技术说明、docs/python_sim、docs/roadmap、使用说明中英两版；本报告和代理索引。冻结计划、旧交接记录均未改。
- Claude Code 请复核 AC8–AC10、AC12 与 D8 失败交回记录；AC11 未达标族需要 PM 决定下一步，不作为已通过。两个仓库均未推送；本轮到此停止。
