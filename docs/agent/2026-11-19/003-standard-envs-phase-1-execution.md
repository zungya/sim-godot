# standard-envs 阶段 1 执行汇报

- 任务 ID：standard-envs
- 日期：2026-11-19（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收。AC2 的零警告子项未达成
- 依据：[standard-envs 计划](002-standard-envs-plan.md)（`d1a6b83`）及本轮阶段 1 授权
- sim-front 基线：`d1a6b83e793e41f0b98fa8d847011c9da4e57227`。正式文档、汇报和索引同提交
- sim-rl：`/Users/zungya/Project/godotProject/sim-rl` 的 main 分支，基线 `66b6bb52a68c75f279aaba7852e1a55b621ad458`
- sim-rl 提交：`a22a4bf02fe8f776b1c9754b76c06d92f008b366` 实现环境与测试，`c23bfdaa9874b00aa32c8171095d71fc9b35ac2e` 修正 Async 关闭方式，`ae415acdf15b9ca02e8301b01834381c9dc6e16d` 修正吞吐计数，并作为实测版本
- 下一接手者：Claude Code

| 验收项 | 结果与证据 | 状态 |
| --- | --- | --- |
| AC1（D1、D2） | 新包 sim-rl-env 依赖 sim-rl 和 Gymnasium 1.4.0，核心包依赖保持原样。SB3、sb3-contrib 2.9.2 仅由根 dev 组引入。九个 ID 的两种创建写法均通过，依赖方向测试通过 | 已完成 |
| AC2（D3、D4、D9） | 覆盖观测上界、动作掩码、三种地图来源、种子、reset 选项、info 和非法输入。追逃任务超时返回 terminated，通用包装的纯内核时限返回 truncated。九个 ID 的 check_env 断言通过，每次有两条无穷上界警告 | 功能检查通过，零警告子项未达成 |
| AC3（D9） | 九个任务各三张生成图，用同一随机动作序列逐步比对观测、奖励、时间、结束标志及结局。三族易档检查点复现的 300 条记录与正式贪心评估逐图一致 | 已完成 |
| AC4（D4、D9） | 同种子回合序列、SyncVectorEnv 与 AsyncVectorEnv（spawn）均与独立环境轨迹一致。单进程包装开销 1.31%，Async 吞吐见下表 | 已完成 |
| AC5（D8、D9） | 世界状态渲染通过 ansi 与 rgb_array 测试。MaskablePPO 使用严格掩码、PPO 使用等待回退，各完成 256 步 CPU 冒烟训练 | 已完成 |
| AC6 | 同步两个仓库的文档。锁定安装、完整 pytest 与两库 diff 检查通过。key_door BatchEnv ×16 的指标、曲线和张量与原结果一致 | 已完成 |

## AC2 检查器警告

Gymnasium 1.4.0 的 `check_space_limit` 递归检查 Dict 中的 Box。D3 规定可累加项使用 `+inf`，因此 grid 和 features 两个 Box 各触发一次 `A Box observation space maximum value is infinity`。本阶段采用计划给定的 `+inf` 契约。测试核对两条原生警告及其内容，也检查不存在其他警告。普通 check_env 会从 Discrete 随机取动作，所以按照 D9 使用 `masked_action="wait"` 运行它，严格报错模式单独验证。

## 检查点复现与吞吐

两种测量都在 sim-rl `ae415acdf15b9ca02e8301b01834381c9dc6e16d`、sim-front `d1a6b83e793e41f0b98fa8d847011c9da4e57227` 上执行，脚本在测量前后检查提交和已跟踪文件状态。Apple M5、macOS 26.5 arm64、Python 3.12.13、torch 2.14.1、Gymnasium 1.4.0。复现、吞吐和训练顺序运行。

| c1 / seed 0 检查点 | 测试图 | 贪心成功 | 与正式记录一致 |
| --- | ---: | ---: | --- |
| intrusion_easy | 100 | 2 | 100 / 100 |
| pursuit_easy | 100 | 4 | 100 / 100 |
| assault_easy | 100 | 49 | 100 / 100 |

检查点为第 300 次更新，评估共 9.08 秒。对拍比较逐图全部字段，包括 success_rate（成功布尔值）、decisions、return、reason 和任务指标。检查点与正式评估的 SHA-256 记在 `checkpoint.json`。

吞吐使用入侵易档 train seed 2，固定 wait，每个进程一个 torch CPU 线程。每轮预热 300 次调用，再计时 4,000 次调用，重复五轮。两种单进程实现交替测量。计时包括回合重置和 Async 向量化传输，排除启动及载入。Async 的纯自动重置槽位不计入实际决策。正式测量含初始化共 109.51 秒。

| 方式 | 五轮步/秒 | 中位数步/秒 |
| --- | --- | ---: |
| BatchTaskEnv ×1 | 1530.4 / 1523.1 / 1529.5 / 1527.9 / 1528.0 | 1528.0 |
| Gymnasium 单进程 | 1508.2 / 1511.5 / 1513.3 / 1506.1 / 1502.8 | 1508.2 |
| Async ×1 | 1393.7 / 1392.1 / 1371.3 / 1386.1 / 1384.0 | 1386.1 |
| Async ×4 | 4460.0 / 4335.8 / 4210.6 / 4151.0 / 4104.6 | 4210.6 |
| Async ×8 | 4979.1 / 4903.0 / 4913.3 / 4876.7 / 4895.0 | 4903.0 |

包装耗时开销按 `1528.036 / 1508.249 − 1 = 1.31%` 计算。前两次吞吐脚本分别在 Async 资源管理与 NumPy 整数 JSON 写出时失败，日志为 `throughput-a22a4bf.log`、`throughput-c23bfda.log`。修复分别提交后，重新生成检查点复现和正式吞吐数据。上表仅使用最终提交的结果。

在 sim-rl 根目录运行：

```sh
uv run --locked python scenarios/redblue/tools/verify_standard_envs.py checkpoint --output runs/standard-envs-phase-1/checkpoint.json
uv run --locked python scenarios/redblue/tools/verify_standard_envs.py throughput --output runs/standard-envs-phase-1/throughput.json
uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --output runs/standard-envs-phase-1/key-door
```

## 回归与文档

key_door 回归沿用原参数，25 次更新、51,200 次决策，45.41 秒、1,127.4 决策/秒，贪心 21 步。与 `runs/batch` 比较时，只排除 seconds 和 decisions_per_second。metrics 和 curve 逐项相同，配置、形状与 12 个权重张量相同。训练日志、比较脚本和比较 JSON 位于 `runs/standard-envs-phase-1/`。

在 sim-rl 根 README、AGENTS.md、红蓝场景包 README 与新增 sim-rl-env README 同步包、依赖、ID、版本和用法。在 sim-front 根 README、文档导航、Python 仿真文档及中英使用说明同步外部 Gymnasium 入口。两库 `git diff --check` 通过。sim-front 本阶段只有文档变更，按计划无需运行 verify.sh。阶段 2 的 PettingZoo 验证留给该阶段。

最终提交上 `uv sync --locked` 成功，`uv run --locked pytest` 在 30.23 秒内通过 190 项。安装、pytest、检查点复现和吞吐日志在 sim-rl 的 `runs/standard-envs-phase-1/`。两个仓库的提交均在本地，等待 Claude Code 复核。
