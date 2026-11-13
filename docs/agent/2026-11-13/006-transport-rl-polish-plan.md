# transport-rl-polish：transport-perf 与 rl-keydoor 遗留项整理及文档同步

- 任务 ID：transport-rl-polish
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-11-13 要求全部按 Claude 的建议处理，并同步先前的文档说明；一个阶段，一次验收）
- 依据：
  - 用户 2026-11-13：「那就都按你的建议做了吧，记得把先前等等文档说明同步一下」。前一条回复列出了每项的建议；其中写着「以后」或「待定」的项，本计划定为具体做法，见「决策」。
  - transport-perf：
    - [阶段 1 验收单](../2026-11-12/003-transport-perf-phase-1-review.md)（N1–N6）；
    - [阶段 2 返工计划](../2026-11-12/005-transport-perf-phase-2-rework-plan.md)（N7）；
    - [阶段 2 验收单](001-transport-perf-phase-2-review.md)（N8–N9）；
    - [阶段 3 返工计划](003-transport-perf-phase-3-rework-plan.md)（N10）；
    - [阶段 3 验收单](005-transport-perf-phase-3-review.md)。
  - rl-keydoor：
    - [阶段 1 验收单](../2026-11-11/004-rl-keydoor-phase-1-review.md)（N1–N2）；
    - [阶段 2 验收单](../2026-11-11/006-rl-keydoor-phase-2-review.md)（N3–N7）。
- Git 基线：sim-front b605e435f5c18f41b4e7dae07f7c9b5a8957b6ea；sim-rl 9d05a7b281ac720a0b66b8a6b74d1f659eba6c3e
- 下一接手者：用户在 Codex 对话中下达执行指令

## 编号

两个任务的遗留项都从 N1 开始编号，本计划加前缀区分：

- **TP-N：** transport-perf 的遗留项；
- **RK-N：** rl-keydoor 的遗留项。

## 现状与处理

现状都已对照当前代码核实。

| ID | 现状 | 处理 |
| --- | --- | --- |
| TP-N1 | **慢客户端时运行器空转。** `tools/run_sim.gd` 在最近一次收发后 10 ms 内，每轮只等 20 µs，之后每轮等 2 ms。客户端每步计算 5 ms 时，运行器约占单核的 22% | 改为随空闲时间增长的退避，见 D1 |
| TP-N2 | **遗留的无用代码。** 两处都在生成没有读取方的搜索文本，搜索已改用 `JsonView.matches`：<br>① 服务端 `pysim/src/pysim/gateway/recording.py` 为每行拼接 `view['search']`，发送前又删掉；<br>② `static/panel.js` 给增量记录赋值 `row.view.search` | 删除 |
| TP-N3 | **输出未发完时也会等待。** 只要这一轮没收到输入，即使还有输出待发也会等待；超过 10 ms 窗口后每 2 ms 才写一次，几 MB 的 hello 会被拖慢 | 输出未排空时保持最短等待，见 D1 |
| TP-N4 | **吞吐余量小。** python_sim.md 与接口文档已写明测量日期、机器和空闲条件 | 已满足。本次复测更新数值时保留这些说明 |
| TP-N5 | **缺少 Node.js 时测试被跳过。** `pysim/tests/test_transport_perf.py` 的浏览器格式化测试找不到 node 时会跳过，verify.sh 仍然通过 | 完整验证要求 Node.js，见 D2 |
| TP-N6 | **多种非法内容时报错不同。** 一条消息同时有多种非法内容时，新编码器先报出的异常类型可能与旧版不同；每类单独出现时完全相同 | 不处理 |
| TP-N7 | **枚举测试依赖源码扫描。** `test_registered_enums_match_the_schema` 用 AST 扫描 pysim 的调用点，又用正则扫描 GDScript 的 `_end("…")` | 改为集中登记，测试直接读取登记，见 D3 |
| TP-N8 | **提取逻辑重复。** `test_protocol_contract.documented_values` 与 `test_protocol_schema.test_all_documented_json_blocks_and_inline_messages` 各有一套文档代码块和行内消息的提取逻辑 | 合并成一个共用函数 |
| TP-N9 | **回环接入测试偶发失败。** `tests/helpers/simulation_panel_fixture.gd` 的 `accept()` 发出接入结果后只泵一帧就返回 | 有上限地等到链路读到这条结果 |
| TP-N10 | **单套训练用时贴近门槛。** 单套面板训练只比门槛低约 0.3 秒，剩余时间主要在训练循环 | 只写入 sim-rl README 的训练吞吐一节，不改训练循环 |
| RK-N1 | **示例与生成器重复代码。** `tests/pysim_parity/generate.gd` 的钥匙开门一段，与 `key_door_example.gd` 的 `_init` 重复了底图生成、资产导入、保存和导出。<br>原先「参数不起作用、返回值被丢弃」的部分已由 transport-perf 的 R4 解决：返回值写入 key-door-case.json，seed 30000 计入覆盖完整性 | 收进 PysimKeyDoorExample 的静态方法，两处共用 |
| RK-N2 | **最短解测试不区分通道。** `pysim/tests/test_parity.py` 的 `test_key_door_has_no_shorter_solution` 遇到任意 signal 都算作到达 | 只认目标通道 `signalFormatOut` 的 signal |
| RK-N3、RK-N4 | 已由 transport-perf 阶段 3 解决：客户端改用标准库 json；编辑器结束时给出提示并正常收尾，含 R5 | 不再处理 |
| RK-N5 | **演示说明不一致。** sim-rl README 先写「点运行」，再写「按使用说明启动面板」；实际上填好 uv 路径后，点「运行」就会自动启动面板。生成目录也不同：README 用 `.godot/key-door-demo`，sim-front 的使用说明和 python_sim.md 用 `.godot/examples/key-door` | 以 sim-front 的目录与步骤为准统一 |
| RK-N6 | **仓库约定。** sim-rl 唯一的分支是 `codex/rl-keydoor`；README 第 10 行写死了 sim-front 的基线 SHA | 分支改名为 main，README 改为兼容版本说明，见 D4 |
| RK-N7 | **截断标记没有测试锁定。** `TransitionLedger.advance` 在同时终止和截断时会清除截断标记（`truncated and not terminal`），但没有测试覆盖这条规则 | 补一项单元断言 |

## 决策

**D1 运行器等待（TP-N1、TP-N3）：**

- **现状：** 按「距上次收发是否超过 10 ms」在 20 µs 和 2 ms 两档之间切换。
- **改为：** 等待时间随连续空闲的时长增长。
  - 刚有收发时等 20 µs，之后按已空闲时长的固定比例增长，上限仍为 2 ms；
  - 收到或写出数据后回到 20 µs；
  - 输出未排空时始终等 20 µs。
- **为什么不简单翻倍：** 翻倍到 2 ms 会让每步计算 5 ms 的客户端每步多等约 1.5–2 ms，约慢 30%。按比例增长可以把额外延迟限制在客户端计算时间的一小部分：比例取 1/16 时不超过约 6%，轮询次数约降到原来的 1/4。
- **由执行者定的：** 具体比例按 AC1 测定。
- **不变：** 编辑器宿主的每秒 4 tick 节奏。

**D2 Node.js（TP-N5）：**

- **完整验证：** 与 Godot、uv 的做法一致，`./tools/verify.sh` 找不到 Node.js 时失败并说明原因。
- **指定路径：** 可用 SIM_FRONT_NODE 指定，默认查 PATH。
- **局部运行：** 单独运行 pytest 时仍可跳过，并给出原因。
- **理由：** 这项测试保证面板搜索与格式化正确，本机已安装 Node.js。

**D3 协议枚举登记（TP-N7）：**

- **pysim：** protocol 模块登记客户端消息类型、错误码和 ended 原因；面板 busy 的错误码引用同一份登记；fps 规则的自动动作登记为规则模块的常量。
- **Godot：** SimulationProtocol 登记 ended 原因与错误码；`_end` 和错误消息的构造只接受登记值，调试构建中用 assert 检查。
- **测试直接读登记：**
  - Python 侧的登记直接导入；
  - Godot 侧的登记由对拍生成器导出到生成清单（例如 `protocol-registry.json`），在完整验证中读取。
- **比较：** schema 枚举、pysim 登记与 Godot 登记三者互相比较。ended 原因中的 editor 只在 Godot 中存在。
- **不再扫描：** 测试不再扫描调用点或源码文本。两种内核的输出逐字节不变。

**D4 sim-rl 分支与基线说明（RK-N6）：**

- **分支：** sim-rl 还没有远程仓库，现在把唯一的分支改名为 main 不影响任何外部引用，以后建远程直接用 main。
- **README：** 改为写明所需的 sim-front 能力（sim-protocol v5、导出版本、pysim 包路径），可附上「最后验证时使用的 sim-front 提交」，不再写成固定的「基线」。
- **历史记录：** 交接记录里的分支名保持原样。

**D5 文档同步：** 用户要求同步先前的文档说明。已发现以下过时之处：

- **docs/roadmap.md：**
  - signal-gateway 一段仍写「监控中间件与网页面板待阶段 2」；
  - gateway-hub 一段把手动转发、预检标注和外部程序端口修改列为后续阶段，这些已在 gateway-hub 阶段 2 完成；
  - 没有提到钥匙开门示例、外部训练程序 sim-rl、传输优化与机器可读协议规范、中英文使用说明。
- **docs/development.md 第 167 行：** 仍在描述 transport-perf 之前的运行器（「队列排空时休眠 1 ms」）。
- **等待策略说明：** docs/sim_protocol.md 第 72 行和 docs/python_sim.md 第 196 行，会随 D1 过时。
- **Godot 运行器的性能数值：** python_sim.md 的表格，以及接口文档中英版的 1,974 / 2,000，D1 之后需要复测。
- **sim-rl README：** RK-N5、RK-N6、TP-N10 涉及的内容。

其余正式文档按下文的「核对清单」检查。与当前实现不符的说明一并改正，只改文档、不改行为，逐条列入汇报。docs/agent/ 下的交接记录已冻结，不回改。

## 范围

**做：**

- **transport-perf：** TP-N1–N3、TP-N5、TP-N7–N10；
- **rl-keydoor：** RK-N1、RK-N2、RK-N5–N7；
- **文档：** D5 的同步。

**不做：**

- **无需处理的项：** TP-N4 已满足，TP-N6 无需处理，RK-N3、RK-N4 已解决。
- **训练循环提速：** TP-N10 只写说明。
- **契约变化：** 不改导出格式、仿真语义、观测、事件或协议消息；pysim 与 Godot 的输出必须逐字节不变。
- **其他：** 新功能、推送、为 sim-rl 建远程仓库。

**Python 仿真同步：**

- 本任务不改变导出、仿真语义、观测或协议。
- D3 只改两种内核的内部登记和测试的读取方式，必须保持全部对拍逐字节一致。
- D1 只改 Godot 命令行运行器的等待节奏。

## 验收标准

一个阶段，一次验收。

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | **运行器等待（TP-N1、TP-N3）：**<br>① **快客户端**（基准工具默认配置）：Godot 直连 ≥ 2,500、经面板 ≥ 1,800 次/秒，且不低于同机基线（b605e43）中位数的 95%；<br>② **慢客户端**（每次决策固定计算 1 ms、5 ms 两档）：决策速率不低于基线的 95%；5 ms 档的运行器平均 CPU 不超过基线的 40%（基线约为单核的 22%）；<br>③ **空闲：** 连接后空闲 10 秒，平均 CPU ≤ 单核的 5%；<br>④ **大消息：** 输出未排空时不退避。构造 hello ≥ 1 MB 的合法场景（达不到时用能构造的最大合法场景并在汇报中说明），从接入到收齐 hello 的用时不高于基线；<br>⑤ **基准工具：** `benchmark_transport.py` 增加慢客户端与大 hello 的可选测量，python_sim.md 说明用法；<br>⑥ **测试：** 命令行运行器的现有测试通过 | 基准输出。与基线交替测量，各 3 次取中位数；审查者复跑 |
| AC2 | **TP-N2：** 服务端投影与 panel.js 都不再生成 `view.search`；网页的搜索、详情、离线回放和记录文件不变 | gateway 测试、浏览器格式化测试 |
| AC3 | **TP-N5：**<br>- 完整验证找不到 Node.js 时失败并说明原因；<br>- SIM_FRONT_NODE 可以指定路径；<br>- 单独运行 pytest 时仍然跳过并提示；<br>- development.md 写明这项要求 | 审查者在找不到 node 的环境下运行 |
| AC4 | **TP-N7：**<br>- 按 D3 登记，测试不再扫描源码；<br>- 删去任一登记值，或在调用点使用未登记的值，默认测试或完整验证会失败；<br>- 全部对拍逐字节一致 | 默认测试与完整验证；审查者变异 |
| AC5 | **TP-N8：** 文档代码块与行内消息的提取只有一份实现，两处测试共用；提取到的数量与修改前相同 | 测试；汇报列出修改前后的数量 |
| AC6 | **TP-N9：** `accept()` 有上限地等到链路读到接入结果（accepted；busy 时等到链路结束）。使用该夹具的套件连续 20 轮通过 | 审查者复跑 |
| AC7 | **RK-N1：**<br>- 钥匙开门项目的底图、资产导入、保存与导出只有一份实现，示例脚本与对拍生成器共用；<br>- 已提交的 `pysim/examples/key_door.simscene.json` 和生成的 key-door-case.json 字节不变；<br>- 使用说明中的生成命令照常可用 | 完整验证；审查者运行示例命令 |
| AC8 | **RK-N2：** 只把来自 `signalFormatOut` 的 signal 算作到达 | 默认测试；审查者变异 |
| AC9 | **sim-rl：**<br>- RK-N7 补上断言；<br>- RK-N6 分支为 main，README 按 D4 修改；<br>- RK-N5 的演示目录与步骤和 sim-front 使用说明一致；<br>- TP-N10 写入训练吞吐一节；<br>- `uv sync --locked`、`uv run --locked pytest` 通过 | pytest；文档审查 |
| AC10 | **文档同步（D5）：**<br>- roadmap.md 反映已完成的阶段，只保留尚未实现的方向；<br>- development.md、sim_protocol.md、python_sim.md 的运行器等待说明与实现一致；<br>- 性能记录补充 D1 之后的复测数据，写明日期、机器与空闲条件，保留原有记录；<br>- 接口文档中英版引用的 Godot 数值同步更新；<br>- 汇报列出核对清单的结果 | 文档审查 |
| AC11 | **全套验证：** `./tools/verify.sh --native` 通过，对拍逐字节一致；两个仓库的 `git diff --check` 都通过 | 日志；审查者复跑 |

## 核对清单（D5）

除了 D5 已列出的过时之处，执行者还要检查：

- **sim-front：**
  - README.md、docs/README.md、architecture.md、development.md、sim_protocol.md、python_sim.md；
  - scene_format.md 中与本任务相关的段落；
  - `docs/instruction/` 下的四份文档。
- **sim-rl：** README.md、AGENTS.md。
- **关键词：** `1 ms`、`20 µs`、`2 ms`、`10 ms`、`待阶段`、`后续阶段`、`key-door-demo`、`codex/rl-keydoor`、`基线`、`Node`、`KeyError`、`json_text`，以及各处引用的吞吐数值。

## 风险

- **退避比例：** 太大会增加慢客户端的延迟，太小又省不下 CPU。AC1 同时约束吞吐、延迟和 CPU。
- **枚举登记：** 改动涉及两种内核的协议代码，由全部对拍逐字节一致和变异检查把关。
- **基准波动：** 交替测量、取中位数，并在空闲机器上运行。

## 交接

- **状态：** 已确认，待执行。
- **执行：** Codex 一次完成全部范围，Claude Code 一次验收。
- **返工：** 由 Codex 修复，以 `[Codex][rework]` 提交。

## 执行者须知（Codex）

### 角色与记录

- **授权：** 用户的执行指令授权本计划的全部范围。需求、格式或范围需要变化时，写明问题交回用户与 PM，不要自行扩大范围。
- **执行汇报：**
  - 写到 sim-front 的 `docs/agent/<用户时区当日>/NNN-transport-rl-polish-execution.md`；
  - 按 `.agents/skills/sim-front-workflow/references/templates.md` 的执行汇报模板；
  - 内容作者写「Codex」，角色写「执行者」；
  - 逐项对应 AC 与 TP / RK 编号，写明基准数据、测试、日志、偏差和未运行的检查。
- **提交：**
  - **sim-front：** 代码、测试、正式文档、汇报和索引以 `[Codex][execute] transport-rl-polish: …` 提交，可以分几次提交；
  - **sim-rl：** 提交使用同样的标题格式；
  - **汇报：** 写明两个仓库的基线与提交号，以及 sim-rl 分支改名的时间点；不预填自身 SHA。
- **冻结与推送：** 本计划交接后冻结，不要修改。两个仓库都不推送。

### 先读

1. AGENTS.md、共享 SKILL.md、本计划，以及「依据」中各验收单里 N 项的原文。
2. **运行器与基准：** `tools/run_sim.gd`、`pysim/examples/benchmark_transport.py`，以及 python_sim.md 的「传输性能记录」一节。
3. **枚举与生成器：**
   - `pysim/tests/test_protocol_schema.py`、`test_protocol_contract.py`、`protocol_contract.py`；
   - `pysim/src/pysim/protocol.py`、`editor/core/sim/simulation_protocol.gd`；
   - `tests/pysim_parity/generate.gd`、`key_door_example.gd`。
4. **夹具：** `tests/helpers/simulation_panel_fixture.gd`，以及使用它的套件。
5. **sim-rl：** `AGENTS.md`、`README.md`、`src/sim_rl/transitions.py`、`tests/test_learning.py`。

### 环境事实

- **本机程序：** uv 在 `/opt/homebrew/bin/uv`；Godot 在 `/Applications/Godot.app/Contents/MacOS/Godot`，可用 `SIM_FRONT_GODOT` 覆盖。macOS 没有 `timeout` 命令，需要限时可以用 `perl -e 'alarm 秒数; exec @ARGV' 命令…`。
- **子进程环境：** 保留 HOME 等原有环境变量。缺少 HOME 时，Godot 会把日志写进项目根目录下的 `Godot/`。
- **端口与环境：**
  - 测试和基准一律用空闲端口，不占用 5577 / 5578 / 8765；
  - 不打开真实浏览器，不写真实的 `user://settings.cfg` 和 `~/.config/sim-front/`；
  - 用户的 Godot 编辑器可能一直开着，不要关闭它。
- **基准：**
  - 在空闲机器上运行，不与 verify.sh 或训练同时跑，并与基线交替测量；
  - 基线可以用 `git worktree` 在 `.godot/` 下检出 b605e43，结束后移除。
- **Node.js：** AC3 的「找不到 Node.js」用不含 node 的 PATH 模拟，不要卸载 Node.js。
- **torch：** 本机没有 numpy，torch 会提示「Failed to initialize NumPy」，不影响使用。
- **产物：** sim-front 的临时产物放 `.godot/`，sim-rl 的放 `runs/`，都不入库。
