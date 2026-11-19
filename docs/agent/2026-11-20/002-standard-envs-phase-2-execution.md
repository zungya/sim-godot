# standard-envs 阶段 2 执行汇报

- 任务 ID：standard-envs
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收。AC9 的原生检查器警告需裁定
- 依据：[计划](../2026-11-19/002-standard-envs-plan.md)（`d1a6b83`）、[阶段 1 验收单](001-standard-envs-phase-1-review.md)（`ce725bd`）及本轮授权
- sim-front 基线：`ce725bd60f8e2618d1a2cbdea66bb824b7aa8cea`。正式文档、汇报与索引同提交
- sim-rl：`/Users/zungya/Project/godotProject/sim-rl` 的 main 分支，基线 `ae415acdf15b9ca02e8301b01834381c9dc6e16d`，阶段 2 提交 `b105c7e16eaf9d281f8571cf4352bf91e297733c`
- 下一接手者：Claude Code

## 完成与证据

| 验收项 | 结果与证据 | 状态 |
| --- | --- | --- |
| AC7（D5） | 支持两种 learners，默认红蓝双方。只在内存副本更换选中行为树角色的控制器并经 parse_scene 复验。九个任务的三张地图均检查阵营与优先级命名、info 和原始文件及清单字节 | 已完成 |
| AC8（D6） | 九个场景登记两方任务，工具包按方建账。三族均走通红胜和蓝胜并核对双方终局奖励。实测据点只移除被击倒的守卫，追逃红方被抓时全局结束。原阶段 1 测试及 key_door 回归通过 | 已完成 |
| AC9（D7、D8、D9） | 原生 ParallelEnv 与 parallel_to_aec。九个任务 × 两种 learners 共 90 次标准检查通过功能断言。不同步的决策明确报错。四项检查无警告，`api_test` 有三类额外建议，详见下节 | 功能断言通过，零额外警告未达成 |
| AC10（D9） | 红方模式与 Gymnasium 在 180 张正式测试图的 11,359 步中逐步完全一致。双方学习在九个任务上各核对三轮同 seed 完整轨迹。双方学习吞吐见下，最高包装开销 1.63% | 已完成 |
| AC11 | 两库文档同步，锁定安装及 236 项 pytest 通过，两个仓库的 diff 检查通过。key_door ×16 的指标、曲线及 12 个张量与原结果一致 | 已完成 |

## PettingZoo 标准检查

锁定 PettingZoo 1.27.0，要求 Gymnasium ≥1.0.0，与工作区的 1.4.0 相容。18 种配置各运行库自带的 api_test、parallel_api_test、seed_test、parallel_seed_test 和 render_test。只有 parallel_seed_test 不读取掩码，因此该项按 D9 用 `masked_action="wait"`。其余四项用默认的严格模式。

api_test 和 parallel_api_test 会传入与地图无关的 reset options。PettingZoo 环境读取 map_seed 并忽略其他键，Gymnasium 仍拒绝未知选项。render_test 会先用 human 参数探测元数据。测试工厂仅把这一次探测映射为默认模式，随后由原检查器实际运行 ansi 和 rgb_array。正式工厂会明确拒绝 human。

原生 api_test 的形态建议与已确认的无穷上界提示是两回事。本次捕获并逐条核对实际建议，额外类别会使测试失败。最终日志中的三类原生建议为：

| 建议 | 次数 | 对应行为 |
| --- | ---: | --- |
| Observation is not a NumPy array | 2,791 | D3 要求顶层观测为 Dict，三个成员仍为 NumPy 数组 |
| Observation space for each agent probably should be gymnasium.spaces.box or gymnasium.spaces.discrete | 36 | D3 要求 Dict 空间 |
| Action mask numpy array is all zeros (no legal actions). | 1 | 已淘汰角色的最终观测沿用内核的全零掩码，该角色已无下一步动作 |

这些警告来自 PettingZoo 1.27.0 的测试建议，未通过改空间、改内核观测或全局过滤来消除。按本轮零额外警告要求，AC9 的这部分仍未达成，请审查者裁定。

## 等价与吞吐实测

两项测量及 Gymnasium 回归复现均使用 sim-rl `b105c7e16eaf9d281f8571cf4352bf91e297733c` 和 sim-front `ce725bd60f8e2618d1a2cbdea66bb824b7aa8cea`，测量前后检查提交和已跟踪文件状态。机器为 Apple M5、macOS 26.5 arm64，Python 3.12.13、torch 2.14.1、Gymnasium 1.4.0、PettingZoo 1.27.0。测试、测量和训练顺序运行。

每个任务取正式 test 划分前 20 张，用 seed 7 的合法随机动作比较每次 reset 及 step 的全部观测、奖励、结束标志、info 和存活集合，共 180 局、11,359 步，22.80 秒。结局为 82 次超时、82 次出局、15 次警报、1 次成功。另用既有脚本重放 Gymnasium 的 c1 seed 0 检查点，三族 300 张逐图完全匹配正式记录，贪心成功数为 2 / 4 / 49。

双方学习吞吐使用每个任务的正式 train seed 0，每进程一个 torch CPU 线程，双方都从合法动作中按固定随机流采样。预热 100 步，计时 1,000 步，重复五轮取中位数。工具包和 Parallel 包装交替运行，每轮核对决策数和结束回合数相同。计入动作选择和回合重置，排除场景载入及环境构造。包装开销按工具包步/秒除以包装步/秒再减一。整组测量用时 89.87 秒。

| 任务 | MultiTaskEnv 步/秒 | Parallel 步/秒 | Parallel 智能体决策/秒 | 包装耗时差 |
| --- | ---: | ---: | ---: | ---: |
| assault_easy | 1724.3 | 1696.6 | 3393.2 | 1.63% |
| assault_medium | 1149.5 | 1150.0 | 3333.7 | −0.04% |
| assault_hard | 861.9 | 871.8 | 3421.7 | −1.14% |
| intrusion_easy | 1860.2 | 1832.8 | 3665.7 | 1.49% |
| intrusion_medium | 1093.3 | 1101.9 | 3305.8 | −0.79% |
| intrusion_hard | 778.0 | 779.0 | 3115.8 | −0.12% |
| pursuit_easy | 1776.6 | 1754.6 | 3509.2 | 1.25% |
| pursuit_medium | 1119.2 | 1126.5 | 3379.6 | −0.65% |
| pursuit_hard | 806.9 | 809.3 | 3237.4 | −0.30% |

负值表示该组包装实测中位数稍高，读数差都在约两个百分点以内。此表衡量单进程 Parallel 接口，不外推到并行训练。

## 回归、复跑与交接

- `uv sync --locked` 和 `uv run --locked pytest` 成功，最终提交 236 项通过，用时 48.38 秒。
- key_door BatchEnv ×16 按既有 seed 0 和 rollout 128 重跑，25 次更新、51,200 次决策、45.51 秒、1,124.9 决策/秒，贪心 21 步。相对 `runs/batch`，metrics 和曲线仅计时字段不同，配置、形状及 12 个权重张量相同。
- sim-rl 同步根 README、AGENTS.md、工具包说明、标准环境包和红蓝场景包。sim-front 同步根 README、导航、Python 仿真文档及中英使用说明。两个仓库的 `git diff --check` 通过。sim-front 本轮仅文档，按计划无需运行 verify.sh。
- 训练、评估、CLI、检查点与阶段 1 测试源文件未变。Gymnasium 抽图逻辑提取为共享实现，原测试及检查点回归均通过。生成器、仿真、观测编码、导出和协议源码保留基线。正式 v3 数据全程只读。

从 sim-rl 根目录复跑，原始 JSON 与日志均在 `runs/standard-envs-phase-2/`。

```sh
uv run --locked pytest -qs scenarios/redblue/tests/test_pettingzoo_envs.py -k standard_checks
uv run --locked python scenarios/redblue/tools/verify_pettingzoo.py equivalence --output runs/standard-envs-phase-2/equivalence.json
uv run --locked python scenarios/redblue/tools/verify_pettingzoo.py throughput --output runs/standard-envs-phase-2/throughput.json
uv run --locked python scenarios/redblue/tools/verify_standard_envs.py checkpoint --output runs/standard-envs-phase-2/gymnasium-checkpoints.json
uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --output runs/standard-envs-phase-2/key-door
```

请 Claude Code 复核 AC7–AC11，并单独审查 AC9 的原生检查建议。两个仓库的提交均保留在本地。
