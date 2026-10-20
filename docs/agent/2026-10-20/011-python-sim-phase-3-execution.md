# python-sim：阶段 3 执行汇报

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待验收
- 依据：用户授权「开始阶段 3，按 docs/agent/2026-10-20/002-python-sim-plan.md 执行」；[原计划](002-python-sim-plan.md)（交接提交 `d3596ee001d5ec323b767dcdbd2faea64706f697`）；[阶段 2 复审](010-python-sim-phase-2-review.md)。
- Git 基线：`0779278c591689422e99180aa48983ff06150222`
- 审查目标：代码、测试、示例、正式文档及本报告同提交；实际 head 由本报告引入提交解析。
- 下一接手者：Claude Code（阶段 3 验收）。

## 完成与证据

| AC | 结果与证据 | 状态 |
| --- | --- | --- |
| AC3.1 | `uv sync --project pysim --extra torch` 成功，锁定 PyTorch 2.14.1；核心依赖仍为空。另建只安装 pysim 的虚拟环境，实际确认没有 torch、导入适配层提示安装、Session 仍推进到 60 单位；核心测试亦覆盖依赖隔离 | 已实现，待验收 |
| AC3.2 | rl.encoding 提供 36 个网格通道、108 个向量特征及精确动作掩码。local 不读取初始地图，map / global 初始地图不含其他角色，global 动态信息只来自 observation.global。CPU / MPS 测试核对隐藏角色、隐藏拾取 / 开门、可见变化、32 位掩码与快照隔离；完整表见 [Python 仿真](../../python_sim.md) | 已实现，待验收 |
| AC3.3 | 九个动作编号固定；action_mask 仅依 observation.actions，移动不额外预判占位或越界。非决策槽位必须为 -1，全部批次校验通过后才推进；错误索引、形状、dtype、被屏蔽动作与多余提交均拒绝 | 已实现，待验收 |
| AC3.4 | BatchEnv 复制 N 个独立 Session，固定 Priority 槽位、需决策 / 在场掩码、自然终止 / 精确时限截断、自动 / 选择性 reset、用户奖励回调、完整终局与 reset 消息。CPU / MPS 上与独立 Session 比较消息、世界事件及状态；覆盖部分出局、不同 Quota、自然结束与时限同刻、25 单位截断前 12 / 24 单位自动动作等 | 已实现，待验收 |
| AC3.5 | 附 Godot 事务生成的 5×5 fps 导出和行为树对手；masked actor-critic 示例在 CPU / MPS 各完成 150 次更新。随机策略平均回报约 -1.75，训练后贪心评估为 5.55，实际参数更新非零。曲线和吞吐见下 | 已实现，待验收 |
| AC3.6 | 基准先核对 100 个决策批次全部服务端字节，再独立计时：Python JSON 行接口 4,192.5 批次/s，Godot TCP 120.8 批次/s；批量吞吐、计时口径及 GPU 向量化可行性已写入 python_sim | 已实现，待验收 |
| AC3.7 | CPU / MPS 可选测试 34 项通过；全量 native 的 90 个 Godot 套件 10,824 项检查及核心 pytest 424 项通过，没有 SCRIPT ERROR / ERROR | 已实现，待验收 |

## 训练与性能

环境：Apple M5，macOS 26.5 arm64，Python 3.12.13、uv 0.11.5、PyTorch 2.14.1、Godot 4.7.2。MPS 实测可用；CUDA 设备未在本机验证。

训练命令：`uv run --project pysim --extra torch --locked python pysim/examples/train_fps.py --device cpu --output .godot/python-sim-phase-3/train-cpu.json`；MPS 将 device 改为 mps。两次均为 seed=7、N=16、rollout=8、150 updates、每回合最长 300 单位；随机 / 训练后各评估 128 回合。

| 设备 | 随机策略平均回报 | 训练后贪心平均回报 | 训练决策数 | 训练秒数 | 决策/s |
| --- | --- | --- | --- | --- | --- |
| CPU | -1.7613 | 5.5500 | 19,200 | 6.4713 | 2,966.9 |
| MPS | -1.7449 | 5.5500 | 19,200 | 18.7898 | 1,021.8 |

![CPU / MPS 训练回报曲线](../../images/python-sim-training.png)

曲线为最近 100 个完成回合的平均回报，虚线为随机策略约 -1.75；完整 JSON、CSV、checkpoint 在 `.godot/python-sim-phase-3/train-{cpu,mps}.*`。这是固定小场景的训练示例，不代表其他地图上的策略效果。奖励只在示例回调中计算：攻击 +1、击倒 +3、自己受击 -0.2 / 出局 -2、耗时与失败动作小额扣分。

基准命令：`uv run --project pysim --extra torch --locked python pysim/examples/benchmark.py --output .godot/python-sim-phase-3/benchmark.json`。每次预热 20 批次，计时 300 批次，重复 3 次取中位数；排除 Godot 启动、资源导入、项目生成；设备计时前后同步。单环境比较包含两端 JSON 行编码 / 解码，Godot 另含 TCP 与宿主轮询；不能据此推算 Godot 内核本身的速度。

| 张量设备 | N=1 环境决策/s | N=16 环境决策/s | N=64 环境决策/s |
| --- | --- | --- | --- |
| CPU | 4,835.4 | 4,793.4 | 4,653.6 |
| MPS | 373.2 | 1,626.3 | 1,816.3 |

批量测试包含 CPU 会话、字典消息、张量打包 / 设备传输和自动 reset，不含策略网络或梯度更新。CPU 会话仍逐环境推进，MPS 放置张量不会并行化仿真；小网络及小批次下 MPS 的传输 / 调度开销占比高。可行性分析记录固定容量状态、稳定 ID 与事件顺序、规则时序、行为树与 BFS 分支、MPS float64 限制及逐字节对拍要求，没有实现整核 GPU 向量化或改动 Godot 仿真规则。

## 验证与偏差

- 可选测试命令：`uv run --project pysim --extra torch --locked pytest pysim/torch_tests`，34 项通过（CPU / MPS，2.77 秒），日志 `.godot/python-sim-phase-3/torch-final.log`。该环境未装 NumPy，PyTorch 发出一条初始化 NumPy 的 warning；本适配器未使用 NumPy，测试和训练均完成。
- 基准正确性：100 个决策批次（含自然结束与 reset）逐字节相同；完整流 SHA-256 为 `6ac1c12b288c976e0efbafd2891ca0ecfcf575ee7f27eb1fe2436b21cf407882`。原始计时样本在 `.godot/python-sim-phase-3/benchmark.json`。
- 全新 `git clone --no-local` 基线应用本阶段差异后，`uv sync --project pysim --extra torch --locked` 成功，CPU 可选测试 17 项通过（17 项非 CPU 被显式筛除，2.42 秒）；日志 `.godot/python-sim-phase-3/clean-install.log`、`clean-tests.log`。
- 独立 core-only 虚拟环境仅安装 pysim，`find_spec('torch') is None`；导入 pysim.rl 返回明确安装提示，核心 Session 仍完成 start / wait 并推进到 60 单位。日志 `.godot/python-sim-phase-3/core-only.log`。
- 默认 pytest 由根 pytest.ini 和 pysim 的配置限定在核心 tests；tools/verify.sh 仍显式只运行核心 tests，torch_tests 需单独指定。新增核心回归验证可选依赖隔离和提交的训练场景与 Godot 实际导出字节一致。
- 全量 `./tools/verify.sh --native`：资源导入、56 个 headless / 34 个 native Godot 套件共 10,824 项检查，以及核心 pytest 424 项（153.10 秒）全部通过；对应当轮套件日志没有 SCRIPT ERROR / ERROR。总日志 `.godot/python-sim-phase-3/full-native.log`，分套件日志 `.godot/verification/`。对拍 120 随机 + 26 定点会话、292 回合、13,847 条服务端消息全部逐字节相同，统计快照 `.godot/python-sim-phase-3/parity-summary.json`。
- 全量验证后的基准脚本收尾仅调整错误日志初始化和显式 IO 校验，并移动曲线图例；使用 `python -O` 重跑基准 smoke（CPU，steps=3、repeats=1、warmup=1），包括 Godot 重新导入和完整 100 批次对拍，通过且 SHA-256 不变。预先写入的旧 ERROR 日志已清理，Godot stderr 为空；日志 `.godot/python-sim-phase-3/benchmark-smoke/run.log`。正式性能表仍使用前述 300 × 3 计时结果。
- 228 个本地文档链接 / 锚点、`bash -n tools/verify.sh` 与 `git diff --check` 通过。训练曲线用 Matplotlib 生成并目视检查。MPS float64 的运行探针实际返回不支持该 dtype，日志 `.godot/python-sim-phase-3/mps-float64.log`。
- 开发中修正了测试夹具的 kind 参数同名、保留 id，以及评估样本数不足一个批次时的计数；后续受影响测试通过。Godot / pysim 核心运行语义、数据格式、协议字段均未修改。

## 交接

请 Claude Code 以本报告引入提交为 head，核对上述基线以来 AC3.1–AC3.7，重点审查权限隔离、时限处的终局 / 事件游标、自动 reset 的最终观测、跨环境输入拒绝及示例奖励与仿真内核的分离。阶段 1–2 的计划、返工及验收记录保持冻结。用户的 `.kernel.py.swp` 未修改、未暂存。
