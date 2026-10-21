# python-sim：阶段 3 验收

- 任务 ID：python-sim
- 日期：2026-10-21（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 3；python-sim 三个阶段全部完成）
- 依据：[计划](../2026-10-20/002-python-sim-plan.md)（交接时的提交 d3596ee）；[阶段 2 复审](../2026-10-20/010-python-sim-phase-2-review.md)（0779278）；[Codex 阶段 3 执行汇报](../2026-10-20/011-python-sim-phase-3-execution.md)
- Git 基线：0779278c591689422e99180aa48983ff06150222
- 审查目标：5fca1d6f6934f0839deec0c1bd877d967a8d7333（python-sim 阶段 3 执行提交）
- 下一接手者：用户（任务完成；新需求从 PM 讨论开始）

## 审查范围

0779278..5fca1d6 的 32 个文件：

- pysim.rl：encoding（36 个网格通道、108 个向量特征、9 个动作的掩码）与 environment（BatchEnv、ObservationBatch、RewardContext、StepResult）；`pysim[torch]` 可选依赖与 uv.lock。
- 示例：Godot 夹具 rl_example.gd 生成的 5×5 fps 场景、train_fps.py（带掩码的 actor-critic 与 fps 示例奖励）、benchmark.py（先逐字节核对，再计时）。
- 测试：torch_tests（编码权限、批量环境与独立会话对照、时限 / 自动 reset / 奖励、示例训练）；核心测试新增可选依赖隔离，以及提交的示例场景与 Godot 实际导出逐字节一致；根目录 pytest.ini 把默认收集限定在核心测试。
- 文档：python_sim.md 新增 PyTorch 适配、通道 / 特征表、时限与奖励、训练与性能、GPU 向量化可行性；AGENTS.md、README、architecture、development、roadmap、sim_protocol、pysim/README 同步；训练曲线图。

逐行阅读编码与环境代码，对照协议文档中各观测等级的权限、计划的 D4、D5、P10 与 AC3.1–AC3.7。另做七项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 安装 torch 可选依赖，运行 torch 测试。
3. 权限探针：在阶段 2 独立对拍用的 240 份真实导出上，检查每个外部角色在三种等级下的静态通道。
4. 复现 CPU 与 MPS 训练。
5. 复跑基准（含 100 个决策批次的逐字节核对）。
6. 在全新、不含 torch 的虚拟环境中使用 pysim。
7. 向 rl 层注入 5 种错误，检验 torch 测试的检出能力。

## 结论

通过。AC3.1–AC3.7 全部满足。python-sim 的三个阶段均已验收通过，任务完成。

| AC | 核对结果 |
| --- | --- |
| AC3.1 | 满足。`uv sync --project pysim --extra torch --locked` 可用，锁定 PyTorch 2.14.1，MPS 可用。全新虚拟环境只安装 pysim 时没有 torch：导入 pysim 不会导入 torch，导入 pysim.rl 给出安装命令，核心 Session 照常推进到 60 单位 |
| AC3.2 | 满足。编码只读取网格大小、公共 rule、自身静态属性和该角色的观测。local 没有开局地图通道；map 读取开局地图中除角色外的内容；只有 global 读取 observation.global。这与 sim_protocol.md 早已规定的等级权限一致。权限探针覆盖 240 份导出中的 345 个外部角色、每人三种等级：去掉其他全部角色后静态通道完全不变；local 的静态通道只有 home、route、route_wait，删去全部地图节点也不变。python_sim.md 列出了全部通道与特征 |
| AC3.3 | 满足。九个动作编号固定；掩码逐项等于 observation.actions 的 enabled；需决策槽位选了被屏蔽动作、编号越界、dtype 或形状错误、不需决策的槽位没填 -1，都会整批拒绝，任何环境都不推进 |
| AC3.4 | 满足。BatchEnv 用 N 个独立 Session 推进，槽位按 Priority 固定，出局不挤占槽位；有需决策与在场掩码、精确时限截断（同刻自然结束优先）、自动或指定 reset，自动 reset 前保留终局观测与 reset 消息；奖励来自用户回调，回调拿到的是副本。torch 测试在 CPU 与 MPS 上逐条比较批量环境与独立会话的消息、世界事件和结束标记 |
| AC3.5 | 满足。示例场景由 Godot 事务生成，提交文件与真实导出逐字节一致；对手是带 cooldown 的行为树射手。按文档命令复现：CPU 随机策略 -1.7613、训练后 5.5500；MPS 随机策略 -1.7449、训练后 5.5500，与汇报完全相同；参数确有更新，吞吐与汇报一致（CPU 每秒 3,049 次决策，MPS 每秒 1,042 次）。奖励只在示例回调中计算 |
| AC3.6 | 满足。python_sim.md 记录了单环境 JSON 行接口与 Godot TCP 的对比、批量吞吐和 GPU 向量化可行性分析，并写明计时口径。复跑基准：100 个决策批次的 SHA-256 与汇报相同；Python 每秒约 3,973 批次（汇报 4,192.5），Godot 每秒 120.8 批次；批量吞吐 CPU 每秒约 4,700–4,900 次环境决策，MPS 为 367 / 1,646 / 1,850（N=1 / 16 / 64），与汇报一致 |
| AC3.7 | 满足。按文档命令运行 torch 测试，34 项通过（CPU 与 MPS）；全量验证见下文 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 5fca1d6）：56 个 headless、34 个 native 共 90 个 Godot 套件 10,824 项检查，核心 pytest 424 项（153.1 秒）全部通过，与汇报一致；日志中没有 SCRIPT ERROR / ERROR，整轮 7 分 28 秒；结束后工作区没有新增改动。日志在 `.godot/python-sim-review/p3/full-native.log`。
- torch 测试：`uv run --project pysim --extra torch --locked pytest pysim/torch_tests`，34 项通过，3.7 秒。
- rl 层注入检查（`rl_mutations.py`）：5 种中 4 种被 torch 测试检出，包括把其他角色写进开局地图、掩码忽略 enabled、时限不截断、接受被屏蔽动作。剩下 1 种见非阻塞说明 1。
- 训练、基准、权限探针与纯核心环境的脚本和输出在 `.godot/python-sim-review/p3/`，不纳入 Git。
- `git diff --check 0779278..5fca1d6` 通过；变更文档的 228 个本地链接与锚点全部有效。

## 非阻塞说明

1. torch 测试没有断言「local / map 等级的 global_* 通道全为零」。把 seen 内容重复写入 map 角色的 global 通道这一注入没有被检出。由于 local / map 的观测里没有 global 字段，这种错误只会把已允许的信息写错位置，不会泄漏信息。下次修改 rl 编码时建议补上这条断言。
2. 环境里没有 NumPy 时，导入 torch 会打一条初始化 NumPy 的警告，不影响功能；如果嫌干扰，可以把 numpy 加入 torch 可选依赖。
3. docs/images 下的训练曲线图会被 Godot 当作贴图资源导入（已提交 .import 文件）。不需要的话，以后可以在 docs/images 放 .gdignore。
4. Godot 命令行的单环境基准稳定在每秒约 120 批次，项目设置中没有帧率上限，应主要受宿主循环轮询与 TCP 往返节奏限制。文档已说明这个数字不是内核速度；如果以后外部程序经 Godot 命令行训练、对吞吐有要求，可以另立任务排查。
5. Godot 读取浮点不精确的既有问题，仍由 PM 决定是否另立任务。

## 交接

阶段 3 验收通过，python-sim 三个阶段全部完成。今后任何影响导出、仿真语义、观测或协议的功能，按 AGENTS.md「Python 仿真同步」在同一任务中同步 pysim、测试与对拍；影响策略输入时同步 rl 通道 / 特征 / 掩码与 torch_tests。新需求从 PM 讨论开始。
