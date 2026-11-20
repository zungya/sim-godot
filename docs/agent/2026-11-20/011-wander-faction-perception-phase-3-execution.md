# wander-faction-perception 阶段 3 执行汇报

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收 AC8–AC10
- 依据：[原计划](004-wander-faction-perception-plan.md)（`bb9aed9`）、[阶段 1 验收单](008-wander-faction-perception-phase-1-review.md)（`b708d54`）、[阶段 2 验收单](010-wander-faction-perception-phase-2-review.md)（`3955522`）和本轮阶段 3 授权
- sim-front 基线与验证版本：`3955522b4139a238be87c0de5931514710f597cc`。本次交接同提交包含 Python 仿真文档和索引
- sim-rl 基线：`b105c7e16eaf9d281f8571cf4352bf91e297733c`（main）
- sim-rl 实现与验证版本：`c03d6bc03e12e9d2aa831bb23e04071f1111434b`（main）
- 下一接手者：Claude Code

## 完成与证据

| 验收项 | 实现与验证 | 状态 |
| --- | --- | --- |
| AC8（D5、D6、阶段 1 N1） | BatchTaskEnv、MultiTaskEnv 和 DatasetBatchEnv 在构造、reset 接受内核种子。DatasetBatchEnv 的构造参数 `kernel_seed` 与原抽图参数 `seed` 分开。CLI 在 Batch、图集和面板训练中给每个副本独立派生种子，首轮以构造或 start 传入，后续按副本传入 reset。Gymnasium 和 PettingZoo 每轮也显式给内核种子。测试覆盖不同副本和回合的游走轨迹、同种子重放、不同种子分岔、反序和部分 reset、整批非法种子拒绝、面板实际 start / reset 消息与原抽图序列 | 已完成 |
| AC9（D6） | 从入侵易档导出构造临时测试场景。红方位于摄像头扫描格内，且在蓝方个人视野之外。开启蓝方共享后 PettingZoo 的蓝方 `seen_enemy` 在该格为 1。关闭共享时为 0。两次的 Gymnasium 红方网格、特征和掩码逐项相同，与对应 PettingZoo 红方也一致 | 已完成 |
| AC10（D5、D6） | key_door ×16 的训练指标、曲线和权重与历史运行一致。PettingZoo 逐步等价、Gymnasium 检查点复现和锁定依赖下的测试均通过。同步了工具包、标准环境包、红蓝场景包 README 与 [Python 仿真文档](../../python_sim.md) | 已完成 |

种子从训练或 reset 的种子按副本派生，抽图和 PyTorch 采样继续使用各自的原有随机流。程序化调用 PPO 时，可用 `EpisodeSeeds` 取首轮种子，再把同一实例传给 `train(..., episode_seeds=...)`。现有红蓝 v3 正式图沿用 v0 环境接口。

## 已提交版本的顺序验证

以下命令在 sim-rl 根目录运行，产物保存于 `runs/wander-faction-perception-phase-3/`。

```sh
uv sync --locked
uv run --locked pytest
uv run --locked python scenarios/redblue/tools/verify_pettingzoo.py equivalence --output runs/wander-faction-perception-phase-3/equivalence.json
uv run --locked python scenarios/redblue/tools/verify_standard_envs.py checkpoint --output runs/wander-faction-perception-phase-3/gymnasium-checkpoints.json
uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --output runs/wander-faction-perception-phase-3/key-door
uv run --locked python runs/wander-faction-perception-phase-3/compare.py
```

| 检查 | 结果 |
| --- | --- |
| 锁定依赖和 pytest | `uv sync --locked` 成功，244 项测试通过，用时 49.99 秒 |
| PettingZoo `equivalence` | 9 个任务、180 张图、11,359 步，红方逐步结果与 Gymnasium 一致。逐任务统计和终局分布与 standard-envs 阶段 2 相同（22.79 秒） |
| Gymnasium `checkpoint` | 300 张测试图贪心结果逐行与正式评估相同。入侵、追逃、据点各 100 张，成功数分别为 2、4、49（9.23 秒） |
| key_door BatchEnv ×16 | 25 次更新、51,200 次决策，45.78 秒，1,118.51 决策/秒，贪心 21 步成功。曲线见 `key-door/curve.csv`。沿用原网络和全部超参数 |
| Git diff 检查 | sim-front 与 sim-rl 均通过 |

key_door 的 `metrics.json` 和 `curve.csv` 与 `runs/batch` 相比只有 `seconds`、`decisions_per_second` 不同。历史 `runs/batch` 保存的是 v1 检查点，其配置、形状、权重类型和 12 个权重张量与本轮相同。本轮 v4 检查点的元数据和张量也与阶段 3 基线留下的 v4 运行逐项一致。基线三个文件的 SHA-256 复核通过。对比结果见 `comparison.json`。

本地交付请按上述两个验证版本复核 AC8–AC10。sim-rl 工作区原有的两份 Finder `.DS_Store` 保持未跟踪。
