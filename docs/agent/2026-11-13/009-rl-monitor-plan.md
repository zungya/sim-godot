# rl-monitor：sim-rl 分包整理与训练监控面板

- 任务 ID：rl-monitor
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-11-13 确认按本计划执行；两个阶段，逐阶段验收）
- 依据：
  - **需求：** 用户 2026-11-13 要求做一个只读网页面板，监控强化学习的轮次、步数和成功率，可以加暂停。面板应尽量适用于所有强化学习程序，因此要规范强化学习对外输出当前状态的接口，并声明结构方便以后适配，做在 sim-rl 下。
  - **方案确认：** 用户对 Claude 提出的监控方案回复「可以」。
  - **分包要求：** 用户同时要求「把 sim-rl 整理一下，分成几块部分，监控面板包、基础工具包、场景-训练包（按场景分的文件夹，每个下面都是一个完整的外部强化训练程序或者只写关键训练架构、网络等等然后用基础工具包构建完整程序，这样好区分）等等」。
  - **计划确认：** 用户 2026-11-13 回复「可以，就按这个计划来」，确认 D1–D11 和两个阶段的验收标准。
  - **前序：**
    - [rl-keydoor 计划](../2026-11-11/002-rl-keydoor-plan.md)与[阶段 2 验收单](../2026-11-11/006-rl-keydoor-phase-2-review.md)（sim-rl 的建立）；
    - [transport-perf 阶段 3 验收单](005-transport-perf-phase-3-review.md)（编辑器结束的收尾，R5）；
    - [transport-rl-polish 验收单](008-transport-rl-polish-review.md)。
- Git 基线：sim-front 21fa8899697d73e1a93f4957b8b6dde42fbe2cbf；sim-rl 45a2f4a1eb679946d4e408bb7e9f97dbcc89a360（main）
- 下一接手者：用户在 Codex 对话中下达阶段 1 执行指令

## 目标

1. **分包：** 把 sim-rl 整理成监控面板包、基础工具包和场景-训练包三类；每个场景一个文件夹，边界清楚。
2. **状态规范：** 定义强化学习对外输出训练状态的规范 rl-status v1。任何训练程序按规范写文件，就能被监控。
3. **监控面板：** 提供只读网页面板，显示更新次数、回合数、步数、成功率等；可选暂停 / 继续。

## 现状

以下都已对照当前代码核实。sim-rl 目前只有一个包 `src/sim_rl`，约 1,000 行代码、61 项测试。钥匙开门场景专用的内容散落在通用代码里：

- `batch_env.py`、`panel_env.py` 直接导入 KeyDoorTask；
- `launch.py` 写死了钥匙开门的 Godot 生成脚本 `key_door_example.gd` 和地图 uid；
- `cli.py` 的默认场景文件和 uid 都是钥匙开门的；
- `ppo.py` 的完成判定写死为「贪心 ≤ 23 步」；
- `transitions.py` 为钥匙奖励保存 picked 集合，每 tick −0.01 的时间惩罚也写在记账里；
- `__init__.py` 按包文件的目录层级推算 sim-front 的位置。

训练只输出三样东西：每次更新整体重写的 metrics.json、curve.csv，以及每次贪心评估时 stdout 打印的一行 JSON。没有统一的状态格式，也不能暂停。

## 决策

**D1 目录与包：使用 uv 工作区**

```text
sim-rl/
├── pyproject.toml     工作区根：不发布，只声明成员、开发依赖和 pytest 配置
├── uv.lock            整个工作区共用一份锁文件
├── packages/
│   ├── sim-rl/        基础工具包：import sim_rl，提供 sim-rl 命令
│   └── rl-monitor/    监控面板包：import rl_monitor，提供 rl-monitor 命令（阶段 2）
└── scenarios/
    └── key_door/      场景-训练包：钥匙开门，场景 id 为 key_door
```

- **各自独立：** 每个包和每个场景都有自己的 pyproject.toml、README 和测试。在根目录运行 `uv run --locked pytest` 会跑全部测试。
- **为什么用工作区：** 不做成一个大包，是为了让依赖边界写在各自的 pyproject 里。监控面板包不声明任何依赖，可以单独装进别的项目；某个场景需要额外的库时，也只影响它自己。

**D2 依赖方向**

- **rl_monitor：** 只用 Python 标准库，不导入 torch、pysim、sim_rl 或任何场景。
- **sim_rl（工具包）：**
  - 可以依赖 pysim[torch] 和 torch，阶段 2 起依赖 rl_monitor 写状态；
  - 不导入任何场景；
  - 不含任何场景专用的 id、规则、阈值或路径。
- **场景包：** 依赖 sim_rl 和自己需要的库；场景之间互不导入。
- **检查方式：** 自动测试检查以上依赖方向。另外在新的解释器中导入 rl_monitor，确认不会加载 torch 或 pysim。

**D3 工具包与场景包的分工**

用户给了两种做法：场景文件夹本身是完整程序，或者只写关键部分、再用工具包组装成完整程序。本计划默认采用后者，同时允许前者。

- **工具包提供通用部件：**
  - 协议客户端，以及编辑器结束时的处理；
  - 面板与进程内两种环境，以及向量化；
  - 自动启动面板和仿真进程（Stack）；
  - 观测编码的衔接；
  - 转移记账、评估回合、检查点读写；
  - 可复用的 PPO 训练器；
  - 统一的命令行框架与场景登记。
- **场景包提供场景专属部分：**
  - 场景文件，以及 Godot 项目的生成方式（脚本、地图 uid）；
  - 任务定义：奖励、塑形、成功与终止判定，包括每回合的任务状态（例如是否已拿过钥匙）；
  - 策略网络；
  - 默认超参数和「训练完成」判定；
  - 场景说明。
- **PPO 为什么放进工具包：** 目前只有一个场景，PPO 本身与场景无关，所以作为可选部件放在工具包。以后某个场景需要别的算法，可以在自己的文件夹里写训练循环，环境和客户端仍复用工具包——这就是「完整程序」的做法。
- **搬迁清单：** 以下内容都归场景包：
  - KeyDoorTask 和钥匙开门的网络；
  - 生成脚本和地图 uid；
  - 完成判定「贪心 ≤ 23 步，且最近 50 回合成功率 ≥ 90%」；
  - picked 状态和时间惩罚。

**D4 统一命令与场景登记**

- **登记方式：** 场景包通过 entry points 登记，组名为 `sim_rl.scenarios`。`sim-rl scenarios` 列出所有已登记的场景。
- **命令格式：** 改为显式写出场景，其余参数含义不变：
  - `sim-rl train key_door --backend batch …`；
  - `sim-rl evaluate key_door <检查点> …`；
  - `sim-rl play key_door <检查点> --port 5578 …`。
- **例外：** 以后自己写训练循环的「完整程序」型场景，可以另设命令，不强制接入统一命令。

**D5 检查点版本**

- **格式：** 检查点增加场景 id，格式版本升为 2。评估时场景 id、场景文件摘要或网络尺寸任一项不符，都拒绝加载。
- **旧版本：** 版本 1 的检查点明确拒绝，并提示重新训练。开发阶段不做兼容。
- **不变：** 张量内容不变。
- **影响：** `runs/` 下现有的检查点需要重新训练才能用于 play / evaluate（BatchEnv 约 45 秒）。

**D6 阶段 1 行为不变**

- **范围：** 阶段 1 只做搬迁和划分。不改算法、网络、奖励、超参数和协议处理；除 D4、D5 规定的部分外，命令的其余行为也不变。
- **验收：** 用同样的参数训练，结果必须与搬迁前逐项相同。编辑器结束时的提示与收尾（含 R5）保持不变。
- **注意：** 搬迁时要保持浮点运算的顺序，否则结果会出现细微差异。

**D7 训练状态规范 rl-status v1（阶段 2）**

- **文件：** 每次训练在输出目录写一个只追加的 JSON Lines 文件 `status.jsonl`。一行一条记录，UTF-8 编码，以 LF 结尾。
- **记录类型与必需字段：**

  | type | 必需字段 | 说明 |
  | --- | --- | --- |
  | run | format = `rl-status`、version = 1、run_id、time、program{name}、algorithm、environment、success_window、capabilities、metrics、budget、config | 第一行，只写一次。<br>- capabilities 可以包含 pause；<br>- metrics 声明额外指标，每项含 key、label、better（higher / lower / none），unit 可选；<br>- budget 可以包含 max_iterations、max_env_steps、max_seconds；<br>- config 为任意对象 |
  | progress | time、iteration、env_steps、episodes、elapsed_seconds、steps_per_second、success_rate、return_mean、metrics | 每次更新至少写一条。<br>- elapsed_seconds 不含暂停时间；<br>- success_rate 和 return_mean 按 success_window 内的最近回合计算，还没有回合时为 null；<br>- metrics 里的键必须已在 run 中声明 |
  | evaluation | time、iteration、env_steps、episodes、success_rate | return_mean、length_mean 可选 |
  | state | time、state | state 取 running、paused、finished、failed、interrupted 之一。可选字段：<br>- reason；<br>- control_seq：确认已执行的控制序号；<br>- result：任意对象，例如是否达到完成判定 |
  | heartbeat | time、env_steps | 运行或暂停期间，如果 5 秒内没有写过其他记录，就写一条 |

- **time 字段：** 用 Unix 秒，浮点数。
- **兼容策略：**
  - 读取方忽略未知字段和未知的记录类型，只有不兼容的改动才升 version；
  - 最后一行不完整时等它写完，不当作错误。
- **存放位置：** 规范文档和 JSON Schema 2020-12 放在监控面板包内，随包发布。

**D8 暂停（可选能力）**

- **开关：** 训练程序在 run 记录的 capabilities 里声明 pause，面板才显示暂停按钮。
- **控制文件：** 面板用原子替换的方式，在同一目录写 `control.json`，字段为 format = `rl-control`、version = 1、seq（递增）、pause（true / false）。
- **生效时机：**
  - 训练程序每次决策前检查控制文件：按修改时间判断，最多每 0.2 秒读一次；
  - 收到暂停后，在下一次决策前停下；如果正在做 PPO 更新，就在更新完成后停下；
  - 停下时写 state = paused、control_seq = seq；继续时写 state = running。
- **计时：** 暂停时间不计入 elapsed_seconds、吞吐和 `--max-seconds`。
- **结果不变：** 同一 seed 下，中途暂停再继续，训练结果与不暂停逐项相同。
- **新训练：** 开始时重写 `status.jsonl`，并以当时 `control.json` 的 seq 为起点，只响应之后的控制，以免上次留下的暂停立刻生效。
- **不做：** 只有暂停 / 继续，没有停止或修改参数。Ctrl-C 照旧可用，记为 interrupted。

**D9 监控面板**

- **启动：** `rl-monitor --root runs [--port 8766]`，`--port 0` 表示自动选空闲端口。
  - 只监听 127.0.0.1；
  - 启动后在 stdout 打印一行 ready JSON，包含网址；
  - 不自动打开浏览器。
- **查找训练：** 在 root 下递归查找 `status.jsonl`，有深度上限，不跟随符号链接。
- **训练列表：** 每行显示：
  - 名称、程序、算法、环境；
  - 状态，包括「无响应」：state 为 running / paused，但 30 秒没有新记录；
  - 最近更新时间；
  - 更新次数、步数、回合数、成功率。
- **单次训练页：**
  - 基本信息与配置；
  - 更新次数、回合数、步数、用时、吞吐；
  - 曲线：窗口成功率与评估成功率、平均回报、吞吐，以及每个声明过的指标；
  - 暂停 / 继续按钮，控制已发出但还没确认时显示「等待中」。
- **性能：** 2 秒内反映新记录，增量传输；十万条记录时仍然流畅。
- **安全：**
  - 不使用外部网络资源；
  - 只读取 root 下的 `status.jsonl`，只写已声明 pause 的训练目录下的 `control.json`；
  - 拒绝其他路径。

**D10 接入范围**

- **先接入：** 阶段 2 只让工具包的 PPO 训练器（BatchEnv 与面板两种后端）写 `status.jsonl` 并支持暂停。evaluate / play 暂不接入。
- **保持不变：** metrics.json、curve.csv 和 stdout 输出。
- **通用性示例：** 监控面板包附带一个最小示例训练程序，只用标准库，与仿真无关，用来验证面板对其他程序同样适用。

**D11 不涉及 sim-front 的仿真**

- **不改：** pysim、导出格式、协议、仿真语义。
- **sim-front 只做两件事：** 存放计划与交接记录；按需同步 README、docs/README.md、roadmap.md 中提到 sim-rl 的说明。

## 阶段与验收

两个阶段，逐阶段验收。

### 阶段 1：分包整理（行为不变）

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | **目录与测试：** 目录按 D1 组织。在根目录运行 `uv sync --locked`、`uv run --locked pytest` 都通过；原有 61 项测试按归属迁移后全部保留，只允许把调用改成新命令形式 | 测试日志；审查者复跑 |
| AC2 | **依赖方向（D2）：**<br>- 由自动测试保证，在测试中故意加入违规导入时会失败；<br>- 工具包源码不含钥匙开门专用的 id、uid、生成脚本名和完成阈值 | 测试；审查者变异 |
| AC3 | **工具包的通用性：** 测试中登记一个只存在于测试里的最小场景（任务和网络都与钥匙开门不同），经同一套工具包完成短训练、保存检查点和评估 | 测试 |
| AC4 | **命令与检查点（D4、D5）：**<br>- `sim-rl scenarios` 列出 key_door；<br>- train / evaluate / play 都带场景名运行；<br>- 检查点版本 2 包含场景 id；<br>- 场景不符的检查点和版本 1 的检查点都被拒绝，并给出可读提示 | 测试；审查者运行 |
| AC5 | **结果不变（D6）：**<br>- **训练：** 按新命令，用 rl-keydoor 的参数和 seed 训练三次：BatchEnv ×16 rollout 128、面板 ×4 rollout 512、面板 ×1 rollout 2048。metrics.json 除计时字段外、curve.csv 除计时列外，与 `runs/batch`、`runs/panel-4`、`runs/panel-1-long` 逐项相同；检查点逐张量相同。<br>- **交叉评估：** 三个检查点在 BatchEnv、面板 + pysim、面板 + Godot 上全部 21 步成功，pysim 与 Godot 两条路径的结果 JSON 相同。<br>- **回归：** 编辑器结束测试与 R5 回归照常通过 | 训练与评估日志；审查者复跑 |
| AC6 | **文档：**<br>- 根 README 说明结构、快速开始和新增场景的步骤；<br>- 工具包和场景各有 README，钥匙开门的任务、奖励、网络、超参数、命令、编辑器演示与吞吐记录迁入场景 README；<br>- AGENTS.md 写明目录规则与依赖方向；<br>- sim-front 中提到 sim-rl 的说明同步更新；<br>- 两个仓库的 `git diff --check` 都通过 | 文档审查 |

### 阶段 2：状态规范与监控面板

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC7 | **规范（D7）：** 文档和 JSON Schema 2020-12 定义 rl-status v1 与 rl-control v1，包含字段说明、示例和兼容策略；文档示例和工具包实际写出的记录都通过 Schema 校验 | 测试 |
| AC8 | **写入：** 两种后端的训练都写出符合规范的 `status.jsonl`：<br>- run；<br>- 每次更新的 progress，有回合之后数值与 metrics.json 的对应字段一致；<br>- 每次贪心评估的 evaluation；<br>- 状态变化（running / paused / finished / failed / interrupted）与 heartbeat。<br>metrics.json、curve.csv 和 stdout 都保持不变 | 测试；审查者核对 |
| AC9 | **暂停（D8）：**<br>- 面板发出暂停后，训练在 1 秒内、下一次决策前停下并写确认；继续后接着训练；<br>- 暂停时间不计入用时、吞吐和时间预算；<br>- BatchEnv 与面板 ×1 两种后端中途暂停再继续，训练结果都与不暂停逐项相同；<br>- 新训练不受上次遗留的 `control.json` 影响 | 测试；审查者在面板上实际操作 |
| AC10 | **面板（D9）：**<br>- 只监听本机；列表和详情的内容、状态（含「无响应」）、曲线和按钮都按 D9 实现；<br>- 2 秒内更新，增量传输；<br>- 能处理不完整的最后一行、正在写入的文件，以及十万条记录；<br>- 拒绝越界路径，不访问外部网络 | 接口测试，不开浏览器；审查者用无头浏览器检查页面 |
| AC11 | **通用性：** 监控面板包的最小示例程序只用标准库，面板能正确显示它；在新的解释器中导入 rl_monitor 不会加载 torch、pysim 或 sim_rl | 测试 |
| AC12 | **开销：** BatchEnv ×16 训练与阶段 1 交替各测 3 次，用时中位数相差不超过 3%；训练结果仍与 `runs/batch` 相同 | 计时日志；审查者复跑 |
| AC13 | **文档与验证：**<br>- 监控面板包有 README 和规范文档；<br>- 根 README 和场景 README 写明如何查看训练；<br>- sim-front 相关说明同步更新；<br>- `uv sync --locked`、`uv run --locked pytest` 通过，两个仓库的 `git diff --check` 都通过 | 文档审查 |

## 不做

- **训练本身：** 不改训练算法、网络、奖励和超参数，也不加新场景；测试用的最小场景只存在于测试中。
- **评估命令：** evaluate / play 不接入状态输出。
- **面板控制：** 只有暂停 / 继续，不做停止和改参数。
- **远程访问：** 不做远程访问、登录、多用户。
- **sim-front：** 不改 pysim 和协议。
- **仓库：** 不推送，不为 sim-rl 建远程仓库。

## 风险

- **结果一致：** 搬迁奖励和时间惩罚时，浮点运算顺序一变就会出现细微差异。AC5 用逐项比较把关。
- **工作区与锁文件：** 改成 uv 工作区会改动锁文件，pysim 的 editable 来源要在工作区层面保持。AC1 要求 `uv sync --locked` 通过。
- **sim-front 的位置：** 搬迁后不能再按包文件的目录层级推算。建议改为从已安装的 pysim 的位置推导，因为 pysim 以 editable 方式来自 `../sim-front/pysim`。
- **暂停与面板后端：** 暂停期间仿真进程一直等待动作，协议本身不设超时。要验证长时间暂停后能正常继续。
- **页面验证：** 测试和审查都不打开真实浏览器，页面用无头浏览器检查。

## 交接

- **状态：** 已确认，待执行。
- **执行：** Codex 按阶段执行，Claude Code 逐阶段验收。
- **返工：** 由 Codex 修复，以 `[Codex][rework]` 提交。

## 执行者须知（Codex）

### 角色与记录

- **授权：** 每条执行指令只授权一个阶段。需求、格式或范围需要变化时，写明问题交回用户与 PM，不要自行扩大范围。
- **执行汇报：**
  - 每个阶段一份，写到 sim-front 的 `docs/agent/<用户时区当日>/NNN-rl-monitor-phase-N-execution.md`；
  - 按 `.agents/skills/sim-front-workflow/references/templates.md` 的执行汇报模板；
  - 内容作者写「Codex」，角色写「执行者」；
  - 逐项对应本阶段的 AC 与 D 项，写明测试、日志、偏差和未运行的检查。
- **提交：**
  - **代码：** 在 sim-rl 的 main 分支，以 `[Codex][execute] rl-monitor: 阶段 N …` 提交；
  - **汇报与索引：** 在 sim-front 另外提交，写明 sim-rl 的基线和提交号；
  - 汇报不预填自身 SHA。
- **冻结与推送：** 本计划交接后冻结，不要修改。两个仓库都不推送。

### 先读

1. sim-front 与 sim-rl 的 `AGENTS.md`、`.agents/skills/sim-front-workflow/SKILL.md`、本计划。
2. sim-rl 的 `README.md`，以及 `src/sim_rl/` 下的全部模块和 `tests/`。
3. 「依据」中列出的 rl-keydoor 计划、验收单和 transport-perf 阶段 3 验收单。
4. **阶段 2 的写法参考：** sim-front 面板 `pysim/src/pysim/gateway/server.py` 及 `static/` 的标准库 HTTP 写法和页面风格。只作参考，不作为依赖。

### 环境事实

- **本机程序：**
  - uv 在 `/opt/homebrew/bin/uv`；
  - Godot 在 `/Applications/Godot.app/Contents/MacOS/Godot`，可用 `SIM_FRONT_GODOT` 覆盖；
  - macOS 没有 `timeout` 命令，需要限时可以用 `perl -e 'alarm 秒数; exec @ARGV' 命令…`。
- **子进程环境：** 保留 HOME 等原有环境变量。缺少 HOME 时，Godot 会把日志写进项目根目录下的 `Godot/`。
- **torch：** 本机没有 numpy，torch 会提示「Failed to initialize NumPy」，不影响使用。
- **端口与环境：**
  - 测试一律用空闲端口，不占用 5577 / 5578 / 8765 / 8766；
  - 不打开真实浏览器，不写真实的 `user://settings.cfg` 和 `~/.config/sim-front/`；
  - 用户的 Godot 编辑器可能一直开着，不要关闭它。
- **参考结果：**
  - `runs/batch`、`runs/panel-4`、`runs/panel-1-long` 是 rl-keydoor 的原始训练结果，transport-perf 复跑时已确认可以复现；
  - 不要覆盖或删除 `runs/` 下已有的目录，新的训练用新目录。
- **测量：** 训练和计时在空闲机器上进行，不与 verify.sh 或其他训练同时跑。
- **产物：** sim-front 的临时产物放 `.godot/`，sim-rl 的放 `runs/`，都不入库。
