# standard-envs：Gymnasium 与 PettingZoo 标准接口

- 任务 ID：standard-envs
- 日期：2026-11-19（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-11-19 确认全部 D1–D9；两个阶段，逐阶段验收）
- 依据：
  - 用户 2026-11-19：「开始规划第 2 步吧」；
  - 用户 2026-11-19 确认：「确认，就按这个计划来」；
  - [红蓝攻防场景集计划](../2026-11-18/001-redblue-scenarios-plan.md#主线)的主线第 2 步；
  - [redblue-learnability 阶段 2 验收单](001-redblue-learnability-phase-2-review.md)（52a51ab）的用户决定：默认网络在规划第 3 步时再定，入侵可学习性放到主线之后。
- Git 基线：sim-front 52a51ab；sim-rl 66b6bb52a68c75f279aaba7852e1a55b621ad458
- 下一接手者：用户在 Codex 对话中下达阶段 1 执行指令

## 主线位置

本任务是主线第 2 步。产出供后续使用：

- **第 3 步（多智能体与自博弈）：** PettingZoo 环境、红蓝双方的控制分配、按阵营计算奖励的多方任务。
- **第 4 步（批量实验与出图）：** Gymnasium 环境可接第三方算法库作对照；本任务测得的吞吐数据可直接用于论文。
- **第 5 步（开源整理）：** 对外包名、英文文档、地图集分发方式都留到第 5 步，本任务不做。

## 目标

1. **单智能体：** 9 个红蓝任务都能用 `gymnasium.make` 创建，并直接接入 Gymnasium 生态：向量化、包装器、Stable-Baselines3。
2. **多智能体：** 提供 PettingZoo 的 Parallel 和 AEC 两种接口，支持只训练红方、或红蓝双方同时训练，作为第 3 步的环境。
3. **与现有工具链一致：** 包装后的环境与工具包环境逐步等价，已训练的检查点在包装环境中能复现正式评估结果。

## 现状

以下都已对照两个仓库的代码核实，部分做了实测。

- **工具包环境：**
  - BatchTaskEnv 和 DatasetBatchEnv 收发 torch 张量，没有决策的槽位填 -1，不是 Gymnasium / PettingZoo 接口；
  - 一个环境只有一个任务；DatasetBatchEnv 只支持一个学习角色。
- **场景登记：** 每个红蓝任务只登记红方任务类。三族各自的蓝方任务类已经实现并有测试，但没有登记：
  - 终局 ±10；
  - 每 tick −0.01；
  - 失败动作 −0.05；
  - 没有势能塑形。
- **依赖：** sim-rl 工作区没有 gymnasium、pettingzoo，也没有 numpy；torch 启动时会提示找不到 NumPy。
- **角色控制：**
  - 红方由外部程序控制（controller=formatInput），没有行为树；
  - 蓝方守卫由行为树控制，带巡逻路线；
  - 所有角色每 tick 配额为 1，每个动作消耗 1。
- **实测：**
  - 把蓝方守卫改为 formatInput 后，可以通过 pysim 公开的 `parse_scene` 校验；
  - 三族困难档规范示例中，改后连续 200 步每次请求都同时包含 4 个角色，说明各角色每 tick 同时决策。
- **对拍覆盖：** sim-front 的随机对拍用例中，每个用例都有一个红方和一个蓝方 formatInput 角色。所以红蓝双方都由外部控制的情况，已经在两种内核之间逐字节核对过。
- **观测与动作：**
  - 观测为 36 个网格通道和 108 个特征；
  - 动作为 9 个：up、down、left、right、wait、pick、destroy、jump、attack；
  - 摄像头的扫描格不在观测中，本任务不改。
- **库的当前版本（2026-11-19 查询 PyPI）：**

  | 库 | 版本 | 发布日期 | 备注 |
  | --- | --- | --- | --- |
  | gymnasium | 1.4.0 | 2026-10-05 | |
  | pettingzoo | 1.27.0 | 2026-08-13 | 要求 gymnasium ≥ 1.0 |
  | stable-baselines3、sb3-contrib | 2.9.2 | 2026-10-26 | 要求 torch ≥ 2.8；工作区为 2.14.1 |

## 决策

**D1 位置与依赖**

- **新包：** 新增工作区包 `packages/sim-rl-env`，导入名为 `sim_rl_env`。它提供通用的 Gymnasium / PettingZoo 适配，适用于任何登记的 sim-rl 场景。
- **依赖：**
  - sim-rl-env 依赖 sim-rl 和 gymnasium 1.4.x；pettingzoo 1.27.x 在阶段 2 加入；numpy 随这两个库进入工作区；
  - 工具包 sim-rl 的依赖不变；sim-rl-env 不导入具体场景。
- **登记：** 红蓝场景包新增登记模块 `sim_rl_redblue.envs`，依赖 sim-rl-env。
- **兼容性冒烟：** stable-baselines3 和 sb3-contrib 2.9.x 只放进根工作区的 dev 依赖组，不作为任何包的依赖。
- **锁定：** 所有版本以 uv.lock 锁定。

**D2 环境标识与版本**

- **Gymnasium：** 9 个环境 id 为 `redblue/<族>-<档>-v0`，例如 `redblue/intrusion-easy-v0`。导入 `sim_rl_redblue.envs` 后即可 `gymnasium.make`，也可以写成 `gymnasium.make("sim_rl_redblue.envs:redblue/intrusion-easy-v0")`。
- **PettingZoo：** 用 `sim_rl_redblue.envs.parallel_env(<场景 id>, **选项)` 创建 Parallel 环境，用 `env(...)` 创建 AEC 环境；metadata 中的名称为 `redblue_<族>_<档>_v0`。
- **版本：** v0 对应以下各项的当前状态：
  - 生成器 v3；
  - 任务定义；
  - pysim.rl 的编码和动作集；
  - 控制分配的语义。

  其中任何一项改变，版本号加 1，旧版本不保留。

**D3 观测、动作与掩码**

- **观测：** 一个 Dict，包含三项：
  - `grid`：float32，形状 [C, H, W]，C = len(CHANNELS)，目前为 36；
  - `features`：float32，长度 F = len(FEATURES)，目前为 108。时间两项按时限归一，与工具包训练时相同；
  - `action_mask`：MultiBinary(9)。

  Box 的上下界按编码器的实际取值设定：二值项为 [0, 1]；可以累加的项，例如 route_wait 和事件计数，为 [0, +inf)。
- **动作：** Discrete(9)，顺序同 ACTIONS。
- **被掩码的动作：**
  - 默认拒绝并报错，沿用 sim-rl「禁止静默替代动作」的规则；
  - 构造时显式设置 `masked_action="wait"`，则改为执行等待，并在 info 中记录原动作，供不支持掩码的算法使用。
- **掩码查询：** Gymnasium 环境另提供 `action_masks()`，兼容 sb3-contrib 的 MaskablePPO。

**D4 回合、地图与时间**

- **一步的含义：** 学习方做一次决策。两次决策之间，行为树角色、摄像头和规则由内核推进。红蓝场景中每个角色每 tick 决策一次。
- **地图来源：** 由构造参数决定，三种方式互斥：
  - `split`：train（默认）/ validation / test，读取场景的 v3 地图集，`dataset` 可以另指根目录；
  - `map_seed`：固定使用该划分中的这一张图；
  - `scene`：直接使用一份导出文件，例如规范示例或编辑器导出；网格尺寸必须与该档一致，任务也必须能识别其中的角色和目标。
- **reset(seed, options)：**
  - seed 设置环境的随机流；
  - 没有固定地图时，每回合从划分中有放回地抽一张图；
  - `options={"map_seed": k}` 指定本回合用哪张图；
  - seed 相同，回合序列完全相同。
- **结束：**
  - 任务判定结束时 terminated=True。到时限按任务失败结算，也记为 terminated，因为时限是任务本身的一部分，观测中也有时间特征；
  - 内核的时间上限只作兜底，触发时 truncated=True。
- **奖励：**
  - 与工具包训练时完全相同；
  - `gamma` 只影响势能塑形，默认取场景的默认配置，即 c1 的 0.999；
  - `shaping` 可以关闭。
- **info：**
  - reset 时：map_seed、场景 id、学习方；
  - 每一步：elapsed_ticks 和 discount（γ 的 elapsed/60 次方，供半马尔可夫算法使用）；
  - 回合结束时：success、reason、metrics，字段与逐图评估一致。
- **非法参数：** 以下情况都在构造或 reset 时明确报错：未知划分、map_seed 不在划分内、scene 网格不符、learners 非法。

**D5 控制分配（阶段 2）**

- **选项：** 新增 `learners`，取值为阵营名组成的元组：
  - ("red",)：只有红方学习，蓝方保持行为树，与现有任务相同；
  - ("red", "blue")：红蓝双方都学习。PettingZoo 环境默认用这一种。
- **实现：** 读取导出时，把选中阵营中由行为树控制的角色改为 formatInput，再用 `parse_scene` 校验。地图文件、清单和摘要都不变，info 记录 learners。
- **约束：** 红方没有行为树，所以 learners 必须包含 red。只训练蓝方需要红方的对手策略，留到第 3 步。
- **智能体名：** 按阵营和内核的优先级排序，命名为 red_0、blue_0、blue_1……；不同地图之间保持稳定，不使用角色 id 或名称。

**D6 多方任务（阶段 2）**

- **奖励与结果：** 每个学习角色按所属阵营的任务计算：
  - 红方沿用红方任务；
  - 蓝方沿用已实现的蓝方任务，终局结果与红方互补。
- **登记：** 场景同时登记红、蓝两方的任务类。
- **实现位置：** 多方支持放在工具包的环境层，而不是包装层，供第 3 步的训练复用。只有一方学习时，行为与现在逐项相同。
- **淘汰：** 被淘汰的角色（如据点中被击倒的守卫）从 agents 中移除，并标记 terminated。红方出局或任务结束时，所有智能体一起结束。

**D7 PettingZoo 接口（阶段 2）**

- **Parallel：** 原生实现 ParallelEnv。红蓝场景中，所有存活的学习角色每 tick 同时决策，与 Parallel 接口的语义一致。某一步待决策的角色与存活的学习角色不一致时，明确报错，不自动补动作。
- **AEC：** 用 PettingZoo 自带的 parallel_to_aec 转换得到，不另写一套。
- **空间：** 观测、动作和掩码同 D3，每个智能体的空间相同。
- **全局状态：** 集中式评论家要用的 `state()` 不在本步实现，留到第 3 步按算法需要设计。

**D8 渲染**

- **模式：** render_mode 支持 rgb_array 和 ansi。
- **内容：** 取自世界状态，不用学习方的观测：地形、目标区、物品、检测区、摄像头和双方角色。
- **不做：** 不支持 human 模式；要在编辑器中观看，仍用 `sim-rl play` 等现有的面板流程。

**D9 兼容性与等价性验证**

- **标准检查：**
  - Gymnasium 的 check_env；
  - PettingZoo 的 api_test、parallel_api_test、seed_test、parallel_seed_test、render_test。

  检查工具如果按动作空间随机采样、不读取掩码，该项检查就改用 `masked_action="wait"`，并在汇报中说明。
- **与工具包等价：**
  - 同一张图、同一组动作序列，包装环境与工具包 BatchTaskEnv 每一步的观测、奖励、结束标志和结局都逐项相同；
  - 用 c1 的 seed 0 检查点在三族易档的测试集上做贪心评估，success、decisions、return、reason 与正式评估逐图相同。
- **第三方库冒烟：** sb3-contrib 的 MaskablePPO（使用掩码）和 stable-baselines3 的 PPO（使用 `masked_action="wait"`）各训练几百步。只证明能运行，不报告学习结果。
- **吞吐：**
  - 报告单进程，以及 AsyncVectorEnv 开 1、4、8 个进程时的每秒步数，作为论文的环境性能数据；
  - 包装层的开销不超过工具包同等环境的 10%。

## 范围

**做：** D1–D9，分两个阶段，逐阶段验收。

**不做：**

- **底层：** 不改 pysim、仿真语义、观测编码、导出格式、协议、生成器和地图集。
- **工具包：** 不改现有的训练、评估、CLI 和检查点。key_door 的任务、网络和结果都不变。
- **留给第 3 步：** 只训练蓝方、对手策略、自博弈、全局状态 `state()`、多智能体训练算法、蓝方观测与奖励的重新设计。
- **其他：**
  - 不做原生的向量化环境，向量化用 Gymnasium 自带的 Sync / AsyncVectorEnv；
  - 不做面板或 Godot 后端的包装；
  - 不做新的训练实验；
  - 对外包名、英文文档、地图集分发和 PyPI 发布，留到第 5 步。
- **仓库：** 不推送。

**Python 仿真同步：** 不涉及。

- **控制分配：** 只是把有效导出中已有的 controller 取值改为 formatInput。两种内核都支持这个取值，而且随机对拍用例已覆盖红蓝双方都由外部控制的情况。
- **不需要新增对拍：** 导出格式、仿真、观测、事件和协议都不改。
- **sim-front：** 只改文档，用 `git diff --check` 检查，不需要运行 verify.sh。

## 阶段与验收

### 阶段 1：Gymnasium 单智能体（红方）

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | **包与登记：**<br>- 新包 sim-rl-env 加入工作区，gymnasium 版本锁定；<br>- 工具包 sim-rl 的依赖不变，sim-rl-env 不导入具体场景；<br>- 9 个环境 id 都能 `gymnasium.make`，两种写法都可用 | 测试；审查者复跑 |
| AC2 | **接口语义（D3、D4）：**<br>- 观测、动作空间与上下界；<br>- 掩码的两种模式和 `action_masks()`；<br>- reset 的 seed、options 和三种地图来源；<br>- terminated / truncated 的含义和 info 字段，都有测试；<br>- 非法参数明确报错；<br>- 9 个任务都通过 check_env，且没有警告 | 测试；审查者复跑 |
| AC3 | **与工具包等价（D9）：**<br>- 9 个任务各取若干张图、各跑随机动作序列，逐步与 BatchTaskEnv 相同；<br>- c1 的 seed 0 检查点在三族易档测试集上的贪心结果与正式评估逐图相同 | 测试；审查者复跑 |
| AC4 | **确定性、向量化与吞吐：**<br>- seed 相同，回合序列相同；<br>- SyncVectorEnv 与 AsyncVectorEnv（spawn）都能运行，每个子环境的轨迹与单独运行时相同；<br>- 给出单进程和 Async ×1、×4、×8 的吞吐表；<br>- 包装层开销不超过 10% | 测试；吞吐日志；审查者复测 |
| AC5 | **渲染与第三方库（D8、D9）：**<br>- rgb_array 和 ansi 渲染；<br>- MaskablePPO 和 PPO 的冒烟训练能完整运行 | 测试 |
| AC6 | **文档与回归：**<br>- 新包 README 写明环境 id、空间、选项、info、版本规则和示例（make、向量化、SB3）；<br>- 同步 sim-rl 的根 README、AGENTS.md（包列表和依赖规则）、红蓝场景包 README，以及 sim-front 的 README、导航、Python 仿真文档和使用说明中英两版；<br>- `uv sync --locked`、`uv run --locked pytest` 通过，两个仓库的 `git diff --check` 都通过；<br>- key_door 的 BatchEnv ×16 训练与 `runs/batch` 相比，除计时外逐项相同 | 文档审查；日志；审查者复跑 |

### 阶段 2：PettingZoo 多智能体与控制分配

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC7 | **控制分配（D5）：**<br>- learners 支持两种取值；<br>- 选中阵营的行为树角色改为 formatInput 后通过 parse_scene 校验；<br>- 地图文件和清单不变；<br>- 智能体名在不同地图之间稳定；<br>- 不含 red 的 learners 明确报错 | 测试 |
| AC8 | **多方任务（D6）：**<br>- 工具包环境层按阵营分配任务；<br>- 三族的红蓝奖励与结局互补，各有测试；<br>- 据点中被击倒的守卫会从 agents 中移除；<br>- 只有红方学习时与阶段 1 逐项相同，工具包现有测试和 key_door 回归通过 | 测试；审查者复跑 |
| AC9 | **PettingZoo 接口（D7、D9）：**<br>- ParallelEnv 和转换得到的 AEC 环境；<br>- 9 个任务 × 两种 learners 都通过 api_test、parallel_api_test、seed_test、parallel_seed_test 和 render_test；<br>- 决策不同步时报错，有测试 | 测试；审查者复跑 |
| AC10 | **等价与吞吐：**<br>- learners=("red",) 时，与阶段 1 的 Gymnasium 环境逐步相同；<br>- 双方都学习时，seed 相同则回合完全相同；<br>- 给出双方学习时的吞吐表 | 测试；吞吐日志 |
| AC11 | **文档与验证：**<br>- 新包 README 补充 PettingZoo 部分：选项、智能体名、奖励与结局、示例循环；<br>- 红蓝场景包 README 写明蓝方任务的奖励，以及双方学习时的局限（蓝方没有塑形，也看不到警报信号）；<br>- sim-front 文档同步；<br>- `uv sync --locked`、`uv run --locked pytest`、两个仓库的 `git diff --check` 都通过 | 文档审查；日志 |

## 风险

- **库的版本变化：** gymnasium 与 pettingzoo 用 uv.lock 锁定，锁定时核对 pettingzoo 1.27 对 gymnasium 1.4 的约束。
- **引入 numpy：** 工作区引入 numpy 后，torch 的 NumPy 互操作会启用。预期不改变计算结果，用 AC6 的 key_door 回归和 AC3 的检查点复现兜底。
- **检查工具与掩码：** 标准检查可能随机选到被掩码的动作。处理方式见 D9，汇报中如实写明。
- **AsyncVectorEnv：** macOS 默认用 spawn 启动子进程，环境的构造参数必须能 pickle，模块也必须能独立导入。
- **蓝方学习较粗：** 双方学习时，蓝方没有势能塑形，也看不到警报信号。第 3 步可能重新设计蓝方任务；届时按 D2 升级环境版本。
- **吞吐有限：** 仿真本身在 Python 中运行，单进程吞吐有限，要提速靠多进程。吞吐表如实报告。
- **SB3 依赖较重：** stable-baselines3 会带入 pandas、matplotlib 等，只放在 dev 依赖组。

## 交接

- **状态：** 已确认，待执行。按阶段执行，每条执行指令只授权一个阶段。
- **验收与返工：** Claude Code 逐阶段验收；返工由 Codex 修复，以 `[Codex][rework]` 提交。
- **冻结：** 本计划交接后冻结。两个仓库都不推送。

## 执行者须知（Codex）

### 角色与记录

- **授权：** 每条执行指令只授权一个阶段。需要改仿真语义、格式契约、观测编码，或者需要增加范围时，写明问题，交回用户与 PM。
- **执行汇报：** 每个阶段一份，写到 sim-front 的 `docs/agent/<用户时区当日>/NNN-standard-envs-phase-N-execution.md`，逐项对应 AC 与 D 项，写明数据、日志、偏差和没有运行的检查。
- **提交：**
  - 代码在 sim-rl 的 main 分支提交，标题为 `[Codex][execute] standard-envs: 阶段 N …`；
  - 汇报、sim-front 文档与索引在 sim-front 另外提交，写明 sim-rl 的基线和提交号；
  - 汇报不预填自身 SHA。
- **测量纪律（来自 redblue-learnability 验收单的 N1）：** 吞吐测量和检查点复现之前，先提交代码并记下 revision，测量期间不改源码。需要改代码时，改完重测。

### 先读

1. 两个仓库的 AGENTS.md、共享 SKILL.md、本计划。
2. sim-front 的 `docs/python_sim.md`（pysim.rl 部分）和 `docs/redblue_scenarios.md`。
3. sim-rl 的根 README、工具包 README、红蓝场景包 README，以及以下源码：
   - 环境：`batch_env.py`、`dataset_env.py`、`environment.py`、`transitions.py`、`encoding.py`；
   - 登记与评估：`scenarios.py`、`reporting.py`；
   - 红蓝任务：`sim_rl_redblue/common/` 和三族模块。
4. pysim 的 `rl/environment.py` 和 `rl/encoding.py`，以及 `parse_scene`。

### 环境事实

- **本机程序：**
  - uv 在 `/opt/homebrew/bin/uv`；
  - Godot 在 `/Applications/Godot.app/Contents/MacOS/Godot`，可用 `SIM_FRONT_GODOT` 覆盖；测试夹具要用它生成小地图集；
  - macOS 没有 `timeout` 命令，需要限时可以用 `perl -e 'alarm 秒数; exec @ARGV' 命令…`。
- **子进程环境：** 保留 HOME 等原有环境变量。
- **端口与环境：**
  - 一律用空闲端口，不占用 5577 / 5578 / 8765 / 8766；
  - 不打开真实浏览器，不写真实的 `user://settings.cfg` 和 `~/.config/sim-front/`；
  - 用户的 Godot 编辑器和用户自己启动的面板可能一直开着，不要关闭。
- **工作区：** sim-rl 中由 Finder 生成的 `.DS_Store` 不要提交。
- **数据与产物：**
  - 正式地图集在 sim-rl 的 `data/redblue/v3/`，可以读，不要改写；
  - c1 的 seed 0 检查点在 `runs/redblue-learnability/train/c1/<场景 id>/seed0/checkpoints/update-300.pt`，正式贪心结果在同一运行目录下的 `eval/test/greedy/`；
  - 本任务的产物和日志放在 `runs/standard-envs-phase-<N>/`，不入库。
- **测量：** 吞吐测量在空闲机器上顺序进行，不与 pytest 或其他测量同时跑。
