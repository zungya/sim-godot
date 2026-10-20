# python-sim：Python 原生仿真（pysim）

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-20 确认全部范围，含 D1–D8、默认处理与细化 P1–P10 和三个阶段）
- 依据：用户 2026-10-20 对话中的需求与答复，逐条记录在「需求与决策」；[interaction-rules 计划](../2026-10-19/001-interaction-rules-plan.md)「不做」中 Python 仿真另立任务的约定；对外契约 [场景格式](../../scene_format.md)（含「外部读取与校验」）、[协议 v3](../../sim_protocol.md)、[行为树](../../behavior_tree.md)、[交互规则](../../interaction_rules.md)
- Git 基线：7f612385c84c408390b08bb3fd34c789412f4087
- 下一接手者：用户向 Codex 下达阶段 1 执行指令后由 Codex 执行

## 需求与决策

目标：在仓库根目录新建 Python 包 pysim，用 uv 管理。它直接读取编辑器导出的场景文件，复刻 Godot 仿真，供强化学习等外部程序在不启动 Godot 的情况下运行，并适配 PyTorch。以后添加任何功能都要同步更新 pysim。

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 接口与协议 v3 相同：进程内提供 hello / start / actions / observe / end / reset / close，返回与命令行运行器相同的 JSON 消息。现有外部程序几乎不用改就能从 Godot 切到 pysim；PyTorch 适配建在这层之上 |
| D2 | 与 Godot 命令行逐字节一致：同一导出场景、同一串客户端消息，pysim 的全部服务端消息（包括 error 的中文 message）都与 `tools/run_sim.gd` 相同，由自动对拍保证 |
| D3 | 同步要求写进 AGENTS.md，作为硬规则（内容见「同步规则」）；roadmap 与 README 各加一句；对拍进入 `./tools/verify.sh` 的默认流程，没同步就验证失败 |
| D4 | PyTorch 做适配层：torch 是可选依赖；观测编码成固定形状的张量（网格通道 + 向量特征）和动作掩码；多环境批量运行，仿真在 CPU 上，张量可以放 CPU / MPS / CUDA；附小场景示例训练，记录回报曲线与吞吐。仿真整体用张量在 GPU 上向量化只写可行性分析，不实现 |
| D5 | 仿真不计算奖励。PyTorch 环境接受用户提供的奖励函数（读取世界事件与状态），示例脚本带一个 fps 示例奖励 |
| D6 | 导出文件按 scene_format「外部读取与校验」完整校验；不认识的版本、类型或字段直接拒绝，提示「pysim 需要更新」，不静默忽略 |
| D7 | 三个阶段，逐阶段验收：① uv 工程、导出加载与校验、核心内核、观测与消息接口、对拍接入 verify、同步规则；② 行为树与交互规则，全部功能对拍；③ PyTorch 适配、示例训练与性能记录 |

### 写计划时发现（用户已确认）

| ID | 决策 |
| --- | --- |
| D8 | 阶段 1 先修复 Godot 写出 JSON 时不转义控制字符的问题。名称规则允许名称中间出现 CR / LF 以外的控制字符（例如在 Script 中写 `"a\u0001b"`），但 Godot 的 `JSON.stringify` 把 U+0001–U+0007、U+000E–U+001F 原样写出，把 U+000B 写成 JSON 不允许的 `\v`。写计划时用探针确认：名称含 U+0001、U+0007、U+000B 或 U+001F 的物品都能通过校验，但写出的节点文本无法读回，导出文本和协议消息也无法被严格解析。保存后再打开，该节点会损坏；pysim 也无法读取这样的导出，更无法逐字节一致。修复后，节点文本、导出和协议统一按 JSON 标准转义全部控制字符：`\b \f \n \r \t` 用短转义，其余写成小写的 `\u00xx`，与 Python `json.dumps(ensure_ascii=False)` 相同；项目清单使用同一写法，一并检查。只改变原来无法读回的输出，各格式版本不变 |

### 默认处理（用户已确认）

| ID | 处理 |
| --- | --- |
| P1 | 根目录新建 `pysim/`，导入名 `pysim`；Python 固定 3.12（`.python-version`），`requires-python >= 3.12`；核心不依赖第三方库，测试用 pytest（开发依赖组），torch 在阶段 3 作为可选依赖 `pysim[torch]` 加入；提交 `uv.lock`。`pysim/.gdignore` 让 Godot 不扫描这个目录（虚拟环境与缓存），`.gitignore` 忽略 `.venv`、`__pycache__`、`.pytest_cache` |
| P2 | 控制方式与命令行运行器一致：formatInput 由调用方控制，directInput 原地 wait，behaviorTree 自动执行；没有 formatInput 角色的场景拒绝建立会话 |
| P3 | 不做 Python 版 TCP 服务端 |
| P4 | 对拍：Godot 端脚本按种子生成随机场景（项目目录 + 导出文件）和定点场景；Python 端启动 run_sim.gd 作为 TCP 客户端，与 pysim 同步交换消息并逐条比对。pysim 内置的 schema 副本、导出与协议版本号也与 Godot 的输出比对 |
| P5 | `./tools/verify.sh` 默认运行 pysim 测试（因此需要 uv）；torch 测试单独运行，不进入日常验证 |
| P6 | Godot 侧只做 D8 的修复，仿真内核与协议字段不改。对拍发现文档没写清、或 Godot 的结果依赖未规定的顺序时，写明问题交回 PM |
| P7 | 纯 Python 的速度不设硬指标，阶段 3 记录实测结果 |

### 写计划时补充的细化（用户已确认）

| ID | 处理 |
| --- | --- |
| P8 | 命令行入口：`python -m pysim check <导出文件>` 校验并概括场景；`python -m pysim run <导出文件> --steps N --seed S` 用随机可用动作跑一回合，策略与 `tools/sim_client_example.py` 相同。用来确认一份导出能被 pysim 读取和运行 |
| P9 | 对拍规模：阶段 1 默认不少于 60 个随机会话，阶段 2 不少于 120 个（行为树角色与三种规则都要有足够占比），另加定点场景；可用环境变量放大规模。失败时把两边的消息记录和第一处差异写到 `.godot/pysim-parity/` |
| P10 | PyTorch 环境：九个动作固定编号（八种标准动作 + attack）；策略选了被掩码的动作时报错，不替换成别的动作；回合除了自动结束，还按用户给的最长时间截断；每个 formatInput 角色占一个固定槽位（按 Priority 排列），附「本步需决策」与「在场」掩码 |

## 范围与行为

### 做

- `pysim/` 包：读取 sim-scene 6 导出文件并完整校验；按 Godot 内核规则运行，包括调度、动作、占位、视野、检测、事件、timer、开门、拾取、摧毁、jump、行为树和交互规则；进程内的协议 v3 消息接口；命令行入口。
- 对拍框架、Godot 端场景生成脚本，以及 verify.sh 接入。
- D8 的 Godot JSON 写出修复。
- PyTorch 适配层、示例训练、性能记录、GPU 向量化可行性分析。
- 文档：新建 `docs/python_sim.md`；AGENTS.md 写入同步规则；README、docs/README、roadmap、development、architecture、scene_format、sim_protocol 同步更新。

### 不做

- Python 版 TCP 服务端；读取编辑器项目目录（pysim 只读导出文件）。
- 奖励与胜负判定（D5）；GPU 向量化仿真的实现（D4）。
- 改动仿真规则、观测或协议字段（P6）；性能优化（P7 只记录）。
- 发布到 PyPI。

### 用户流程（全部阶段完成后）

1. 在编辑器中导出场景（Mod+E），或用 `tools/export_scene.gd` 从命令行导出。
2. 准备环境：`uv sync --project pysim`；训练时加 `--extra torch`。
3. 校验与试跑：`uv run --project pysim python -m pysim check scene.simscene.json`，以及 `run scene.simscene.json --steps 10 --seed 0`。
4. 在 Python 中用 `pysim.load_scene` 读取场景，建立会话后按协议消息驱动，写法和连接命令行运行器相同；其他工程可以用 `uv add --editable <仓库>/pysim` 引用。
5. 训练：批量环境给出张量观测、动作掩码与自定义奖励，参照示例脚本。
6. 以后改仿真时，在同一任务里同步 pysim；`./tools/verify.sh` 对拍不一致就失败。

## 实现与阶段

### 目录与模块

模块名是建议，可以调整，但 python_sim.md 要写清它们与 Godot 源码的对应关系：

```text
pysim/
  pyproject.toml  uv.lock  .python-version  .gdignore  README.md
  src/pysim/
    __init__.py      公开接口与版本常量
    json_text.py     严格 JSON 解析与 Godot 兼容编码      ← StrictJson、JSON.stringify
    scene.py         导出加载与校验，内置 schema.json      ← scene_format「外部读取与校验」
    cells.py         网格几何、占位、视野                  ← core/cells
    kernel.py        调度、动作、检测、事件、timer         ← Simulation
    observation.py   角色观测、世界事件与状态              ← SimulationObservation
    protocol.py      会话与协议 v3 消息                    ← SimulationProtocol
    behavior.py      行为树执行与寻路（阶段 2）            ← BehaviorRuntime、BehaviorNavigation
    rules.py         交互规则登记表与两个规则（阶段 2）    ← InteractionRules、CaptureRule、FpsRule
    __main__.py      check / run 命令
    rl/              张量编码、批量环境（阶段 3）
  tests/             单元测试与对拍
  examples/          示例训练脚本与小场景（阶段 3）
tests/pysim_parity/  Godot 端场景生成脚本（pysim/ 被 .gdignore 排除，Godot 脚本放在这里）
```

### 消息接口

- 会话由已校验的导出场景建立，交互与协议 v3 完全相同：
  - 行接口：输入一行客户端消息文本，返回服务端消息行列表，包括 malformed_json 等全部错误，供对拍逐字节比较。
  - 字典接口：输入消息字典，返回消息字典列表；另有 hello、start、actions、observe、end、reset、close 便捷方法。
- 回合、事件游标、episode、自动结束和错误优先级，都按 sim_protocol.md 中命令行宿主的规则；close 之后会话不再接受消息。
- sim_protocol.md 的完整交互示例由 pysim 测试逐字节检查。

### 导出加载与校验

- 读取 UTF-8 文本，按 StrictJson 的规则解析：重复键（包括转义后重复）、注释、尾随逗号、非标准数字、超过 64 层嵌套、值后多余内容、无效 UTF-8、未转义控制字符都拒绝；属性不接受 null；区分整数与浮点记号；数值绝对值不超过 1e15。
- 按「外部读取与校验」逐项检查：
  - 七个顶层字段，format / version、uid、name、grid、rule。
  - 节点的 type / parent / id / 名称。
  - 按 schema 与 requires 确定的属性集合及范围，terrain 随种类变化的字段。
  - 引用、数量上限与 unique。
  - 格子的边界、排序与重复，路线与行为树中的格子。
  - 行为树结构（behavior_tree.md「树节点」），占位冲突。
- 每个错误给出稳定代码、JSON 路径（如 `nodes[3].properties.cells[2]`）和说明；不认识的版本、类型或字段报「pysim 需要更新」（D6）。
- `schema.json` 是 `tools/dump_schema.gd` 输出的副本，对拍测试检查两者逐字节相同。
- 校验通过后，仿真部分只读已校验的数据，不重复检查。

### 对拍

- Godot 端：`tests/pysim_parity/` 的脚本按种子生成随机有效场景（经 SceneTransaction 校验，写出项目目录，并用 SceneExport 写出导出文件），以及定点场景。随机场景覆盖当前阶段支持的全部功能：
  - 地形与门、可摧毁对象、camera 帧与检测、detection。
  - eventTrigger / passEvent / signalEvent / noticeCli、timer、物品拾取与摧毁触发、jump。
  - Quota 1–5 与不满一 tick 的时刻、三种观测等级、formatInput / directInput 混合。
  - 名称与 notice 文字含中文、emoji 和控制字符；cell_m 取小数及范围端点。
- Python 端：启动 `run_sim.gd`（Godot 路径的查找方式与 verify.sh 相同，可用 SIM_FRONT_GODOT 指定），作为 TCP 客户端与 pysim 会话交换同一串客户端消息，从 hello 起逐条比较全部服务端消息。客户端消息由种子决定，包括：
  - 随机选择的可用动作，以及少量不可用或未列出的动作。
  - 缺漏的动作批次、未知角色、非法 JSON 与字段错误。
  - observe，包括查询非 formatInput 角色。
  - 回合中途的 end / reset、多个回合与 close。
- 另比对 schema 副本与 sim-scene / sim-protocol 版本号。
- 对拍需要 Godot：单独运行 pytest 时找不到 Godot 则标为跳过并说明原因；在 verify.sh 中不允许跳过。

### 同步规则（写入 AGENTS.md）

在 AGENTS.md 新增「Python 仿真同步」一节，要点如下：

- `pysim/` 读取导出文件、复刻 Godot 仿真，与命令行运行器逐字节一致。
- 以后添加任何功能，都先判断是否影响 Python 仿真。凡改变下列任一项，都必须在同一任务中同步修改 pysim 及其测试，扩展对拍场景覆盖新行为，并通过 `./tools/verify.sh`：
  - 导出格式或 schema。
  - 仿真语义：调度、动作、占位、视野、检测、事件、timer、行为树、交互规则。
  - 观测、世界事件或协议。
- 纯编辑器界面或工具改动，在计划中注明不涉及。
- 计划的验收标准要包含这一项，验收时核对。
- 「新增对象类型与属性」的步骤和「验证与资源」各补一句。

roadmap 的「编辑器内仿真与外部控制」和 README 的使用说明各加一句，链接 python_sim.md。

### 阶段 1：工程、加载校验、核心内核与对拍

- D8 修复，以及相应的 Godot 测试；scene_format「通用 JSON」一节补写写出时的转义规则。
- uv 工程（P1）、json_text、导出加载与校验、cells / kernel / observation / protocol（行为树与交互规则除外）、命令行入口（P8）。
- 本阶段内，行为树控制的角色和 capture / fps 规则明确报「阶段 2 支持」，拒绝建立会话；场景中没被引用的 behaviorTree 节点可以加载。
- 对拍框架、Godot 端生成脚本，接入 verify.sh。
- 文档：python_sim.md（安装、加载与校验、消息接口、控制方式、对拍、版本对应、模块对应）、AGENTS.md 同步规则，以及其余文档的同步。

### 阶段 2：行为树与交互规则

- behavior 与 rules 模块，取消阶段 1 的临时拒绝。
- 对拍生成脚本覆盖行为树（四个模板、随机树、路线与巡逻模式、记忆、各观测等级）和三种规则，并增加定点场景。
- 文档更新为全部功能。

### 阶段 3：PyTorch 适配

- 加入可选依赖 `pysim[torch]`；按观测等级做张量编码；动作编号与掩码、批量环境（P10）；奖励函数接口与 fps 示例奖励。
- 示例训练脚本与小场景；性能记录：单环境与 Godot 命令行的对比、批量吞吐；GPU 向量化可行性分析。
- torch 测试及运行命令。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | uv 工程按 P1 建立：干净检出后，`uv run --project pysim --locked pytest` 可以直接运行；Godot 的资源导入与全量验证不扫描 pysim | 实际命令；verify 日志 |
| AC1.2 | D8：名称、notice 文字等字符串含任一控制字符时，节点文本保存后能读回，第二次保存字节稳定；导出文本与协议消息能被 StrictJson 和 Python json 严格解析；项目清单同样如此 | node_codec、project_storage、scene_export、sim_protocol 补充用例 |
| AC1.3 | pysim 的严格解析与编码：StrictJson 的每条拒绝规则都有用例；编码结果与 Godot 输出逐字节相同，包括浮点（含 1e15 端点）、中文、emoji 和全部控制字符 | 单元测试；对拍 |
| AC1.4 | 导出加载与校验覆盖「外部读取与校验」的每一类规则，错误给出代码与路径；不认识的版本、类型、字段报需要更新；编辑器与 export_scene.gd 导出的文件可以读取；schema 副本与 dump_schema.gd 的输出相同 | 单元测试；对拍 |
| AC1.5 | 核心内核对拍：不少于 60 个随机会话加定点场景，全部服务端消息与 run_sim.gd 逐字节相同；覆盖本阶段全部功能、三种观测等级、全部协议错误代码（busy 除外）、end / reset / close 与多个回合；文档的完整交互示例逐字节相同；行为树角色与 capture / fps 规则被明确拒绝 | 对拍日志 |
| AC1.6 | 消息接口：行接口、字典接口与便捷方法的语义与命令行宿主一致；`python -m pysim check / run` 能处理编辑器导出的真实文件，对错误文件给出路径 | 单元测试；实际命令 |
| AC1.7 | verify.sh 默认运行 pysim 测试，也可单独指定；缺少 uv 时明确失败；对拍在 verify.sh 中不能被跳过 | 实际运行 |
| AC1.8 | AGENTS.md 写入同步规则；新建 python_sim.md；README、docs/README、roadmap、development、architecture、scene_format、sim_protocol 同步，链接有效 | 文档审查 |
| AC1.9 | `./tools/verify.sh --native` 全部通过；汇报附 Godot 与 Python 的检查数和对拍规模 | 日志 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | 行为树：四个模板、随机树、全部节点类型、路线与巡逻模式、记忆与地图知识、各观测等级的感知以及 reset，均与 Godot 逐字节一致 | 对拍 |
| AC2.2 | 交互规则：capture / fps 的动作、结算、出局、掉落、检测退出、自动结束、observe 出局错误与 health 字段，均与 Godot 逐字节一致 | 对拍 |
| AC2.3 | 不少于 120 个随机会话，行为树角色与三种规则都有足够占比；定点场景至少覆盖：同刻互相击倒、一步抓到多个逃方、逃方撞进捕方、掉落物再被拾取并再次触发、时刻中途自动结束、锁定目标走出视野、target_missing、jump 抓捕、等距目标、各种 Quota 下不满一 tick 的时刻、同刻完成按 Priority 结算；全部一致 | 对拍日志 |
| AC2.4 | 阶段 1 的临时拒绝已移除；python_sim.md 更新为全部功能；`./tools/verify.sh --native` 全部通过 | 文档审查；日志 |

### 阶段 3

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC3.1 | `uv sync --project pysim --extra torch` 在本机可用；没装 torch 时导入适配层给出明确提示，核心不受影响 | 实际命令 |
| AC3.2 | 张量编码：文档列出每个通道与特征；每个观测等级只使用该等级允许的信息——local 不随视野外的变化而变，map 含开局地图但不含其他角色，global 再加 global 字段 | torch 测试 |
| AC3.3 | 动作编号与掩码（P10）：掩码与 observation.actions 的可用项一致；选了被掩码的动作时报错 | torch 测试 |
| AC3.4 | 批量环境：N 个环境与 N 个独立会话在相同动作下，观测、事件与结束完全一致；覆盖自动 reset、最长时间截断、需决策与在场掩码、奖励函数；在 CPU 与本机 MPS 上运行 | torch 测试 |
| AC3.5 | 示例训练脚本在附带的小 fps 场景（对手为行为树）上完整运行；汇报记录回报曲线、随机策略对照与吞吐 | 实际运行；汇报 |
| AC3.6 | python_sim.md 记录单环境与 Godot 命令行的速度对比、批量吞吐，以及 GPU 向量化可行性分析 | 文档审查 |
| AC3.7 | torch 测试按文档命令通过；`./tools/verify.sh --native` 全部通过 | 日志 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 1 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收，上一阶段通过后由用户下达下一阶段的执行指令。规则、格式或协议需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`（含 pysim 测试）和 `git diff --check`；执行汇报逐项对应 AC；对拍有差异时不能标为通过。
- 风险：
  - 逐字节一致依赖 JSON 细节：浮点格式（Godot 把 1e15 写成 `1e+15`，Python 写成 `1000000000000000.0`）、字符转义、字典顺序与数组排序。对拍场景必须覆盖这些边界。
  - Godot 的 sort_custom 不保证同键元素的顺序。若某处输出依赖同键排序，说明 Godot 自身的确定性有缺口，应交回 PM，不在 pysim 里猜测。
  - 两套实现要长期同步维护，同步规则和 verify 中的对拍是主要防线；生成脚本必须随功能一起扩展，否则对拍发现不了新功能的差异。
  - 对拍要反复启动 Godot 进程，规模大时较慢，需要并行运行或控制默认规模。
  - torch 的锁文件包含各平台的安装包，体积大；本机是 macOS arm64（MPS），CUDA 只能在其他机器上验证。
  - 纯 Python 的速度可能不够大规模训练，阶段 3 根据实测决定后续是否优化。
