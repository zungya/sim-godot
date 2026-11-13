# rl-monitor：阶段 2 训练状态规范与监控面板执行汇报

- 任务 ID：rl-monitor
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 已完成，待 Claude Code 验收
- 依据：[已确认计划](009-rl-monitor-plan.md)，计划提交 `cfdad313c327399e7578366186a33a068b696027`；[阶段 1 验收单](011-rl-monitor-phase-1-review.md)，提交 `40a19bfb8a80f85e670ad761f3c82f13245c9da8`。本次只授权 D7–D10、AC7–AC13，按 D11 同步前端说明。
- sim-front 用户基线：`40a19bfb8a80f85e670ad761f3c82f13245c9da8`。交付父提交为 `97608b9a55d8e8a817f6156e3206ed70824c739a`，保留其独立的 grid-rl-papers 文档提交，不纳入本任务实现。正式说明、索引与本报告同提交，不预填自身 SHA。
- sim-rl 路径：`/Users/zungya/Project/godotProject/sim-rl`；保持既有 main 分支，没有改名或建立远程。
- sim-rl 基线：`fdb412a1a681c0add6f9c7c56746ddae2547e885`。
- sim-rl 交付：`323d326c72e1c23588399963adaac07a7df894db`，本阶段唯一代码提交，范围 `fdb412a..323d326`。
- 下一接手者：Claude Code。

## 完成与证据

| AC / 决策 | 改动与实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC7 / D7 | 独立监控包内发布 rl-status v1、rl-control v1 规范和 JSON Schema 2020-12；定义全部字段、空值、编码、兼容、流顺序及指标声明约束 | 12 个文档 JSON 示例、实际 PPO 记录及反例校验；wheel 包含规范和两个 Schema | 已完成 |
| AC8 / D7、D10 | PPO 两种后端写 run、逐更新 progress、贪心 evaluation、状态和心跳；无回合时成功率 / 平均回报为 null；有回合时与既有指标一致 | 默认测试覆盖两后端及 failed / interrupted；完整训练 progress 与 metrics 逐字段相等，stdout / CSV 除计时外相同 | 已完成 |
| AC9 / D8 | 决策前协作暂停，最多每 0.2 秒检查变化文件，更新期间不打断 PPO；暂停排除于计时、吞吐和预算。新训练重写状态，以旧控制序号为基线，不继承 pause | 两后端短训练默认回归；两次完整训练通过 HTTP 暂停六秒再继续，确认均 <1 秒，结果 / 权重相同；虚拟时钟验证暂停时间排除与读取限频 | 已完成 |
| AC10 / D9 | 固定 loopback、ready JSON、不打开浏览器；有深度上限的目录发现、列表 / 详情 / 曲线、无响应与暂停等待状态；增量读取 / 传输、有界曲线缓存 | HTTP、符号链接、祖先目录替换、控制能力重读、末行不完整 / UTF-8 分段、截断 / 新运行、十万行测试；Chrome 无头检查 | 已完成 |
| AC11 / D2、D10 | 标准库标量优化示例与仿真无关；监控依赖为空，不导入 torch / pysim / sim_rl / 场景 | 源码依赖检查和违规反例、新解释器导入、独立 wheel 在仅装监控包的新环境中导入与运行示例 | 已完成 |
| AC12 | BatchEnv ×16 与阶段 1 交替各三次，训练用时中位数 45.3295 → 45.6144 秒，增加 0.6287%，低于 3%；所有训练结果保持一致 | measure.log、measurements.json、measurement-summary.json、artifact-validation.json | 已完成 |
| AC13 / D11 | 根、基础工具、监控包、场景 README 和 AGENTS 同步；前端 README / docs 导航 / roadmap 同步；锁与测试通过 | uv sync --locked；pytest 107 passed；两仓 diff 检查通过 | 已完成 |

## 实现边界

- **监控包**：`packages/rl-monitor`，import `rl_monitor`，命令 `rl-monitor`。protocol 只在 JSON 边界校验；writer 负责追加 / flush、心跳、原子控制与暂停计时；reader 增量消费完整行；server 提供标准库 HTTP 和包内静态网页。规范、Schema 与静态资源随包发布。
- **状态输出**：run 首行仅一次；新运行原子替换为新文件。每次更新写 progress，额外指标声明 PPO loss；每次既有贪心评估写 evaluation。后台线程在五秒无其他记录时写 heartbeat，终态后停止。上下文记录 failed / interrupted 后继续抛出原异常。
- **控制**：新运行先读取旧 seq，初始 running 确认该基线；只响应更高序号。收到暂停后在动作选择之前阻塞，暂停期间不调用环境或网络计算；继续后接原位置。计时起点保留在原训练初始化之后，所有训练用时 / 吞吐 / max_seconds 判断使用排除暂停的时钟。
- **页面与安全**：只绑定 127.0.0.1，端口 0 可自动选择；不启动真实浏览器。每 0.5 秒发现 / 读取新字节，网页每 0.75 秒请求增量；十万行不整份回传，曲线超过 1024 点均匀抽样并保留最新点，日志仍完整。心跳中的最新步数也在列表和详情显示。运行 / 暂停超过 30 秒无新记录显示「无响应」。
- **文件访问**：只按目录发现 status.jsonl，最多六层，不跟随目录 / 文件符号链接。API 使用不透明训练 ID，不接受文件路径；逐级以目录描述符打开，拒绝链接和祖先替换越界。控制前重新读取该训练的状态以核对最新能力，只向声明 pause 的活动训练原子替换 control.json；服务不读取 control.json。HTTP 校验本机 Host / 同源控制请求，没有外部资源。
- **保持不变**：PPO 数学运算、顺序、网络、奖励、超参数、协议处理、metrics.json / curve.csv 格式与 stdout 输出逻辑。evaluate / play 未接入。没有修改 pysim、导出、消息、观测、事件或仿真语义；没有修改计划或冻结的历史交接。

## 交替计时与结果核对

阶段 1 源码使用仅作源码对照的 detached worktree `runs/rl-monitor-phase-2/baseline`，固定 `fdb412a`。基线与当前版本使用同一个工作区 Python / Torch 环境，通过各自 packages/sim-rl/src 和 scenarios/key_door/src 的 PYTHONPATH 选择源码；逐次记录实际导入的 PPO / 场景路径，未在嵌套 worktree 中重新解析相对 pysim 依赖。顺序为 baseline-1、current-1、baseline-2、current-2、baseline-3、current-3。

每次命令等价于以下命令，只有源码路径和输出目录变化：

```sh
uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --threads 4 --output runs/rl-monitor-phase-2/measure-<baseline或current>-<1至3>
```

| 次数 | 阶段 1 训练秒数 | 当前训练秒数 | 阶段 1 含启动墙钟 | 当前含启动墙钟 |
| --- | ---: | ---: | ---: | ---: |
| 1 | 45.4851 | 45.5578 | 46.4567 | 46.4060 |
| 2 | 45.3295 | 45.6144 | 46.1804 | 46.4675 |
| 3 | 45.2991 | 46.2631 | 46.1614 | 47.1351 |
| 中位数 | 45.3295 | 45.6144 | 46.1804 | 46.4675 |

训练秒数中位数差 **+0.6287%**，墙钟中位数差约 **+0.62%**。六次均为 51,200 决策 / 25 次更新；当前三次吞吐分别为 1123.85、1122.45、1106.71 决策 / 秒。

六次 metrics 递归比较仅排除 seconds / decisions_per_second，CSV 仅排除这两列，其他值逐项等于 runs/batch；stdout JSON 的非计时字段也完全相同。网络、算法、seed 和任何超参数均未调整。训练期间不跑 pytest、verify.sh、其他训练或测量；子进程保留 HOME 等环境。所有输出目录创建前均检查不存在，未覆盖原有训练目录。

## 完整暂停复跑

两次训练开始前均预置 `control.json` 为 seq=77、pause=true，初始 running 确认为 77，未直接暂停。至少完成两次更新后，通过真实监控 HTTP 接口发出更高序号的暂停请求；确认后等待六秒，检查无新 progress 且出现 heartbeat，然后发继续请求。监控服务用空闲端口 61765 / 61958，未占用保留端口。

```sh
uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --threads 4 --output runs/rl-monitor-phase-2/pause-batch
uv run --locked sim-rl train key_door --backend panel --stacks 1 --rollout 2048 --seed 0 --threads 4 --output runs/rl-monitor-phase-2/pause-panel
```

| 路径 | 暂停确认 | 继续确认 | 实际暂停 | 排除暂停的训练用时 | 含启动 / 暂停墙钟 | 吞吐 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| BatchEnv ×16 | 0.1740 s | 0.1909 s | 6.1964 s | 45.8884 s | 53.1164 s | 1115.75 决策/s |
| 面板 ×1 | 0.0489 s | 0.1677 s | 6.1753 s | 59.3591 s | 66.9611 s | 862.55 决策/s |

两次均 51,200 决策、25 次更新、25 条 progress、5 条 evaluation，贪心 21 步成功，原始动作序列保持不变。分别与 runs/batch、runs/panel-1-long 及阶段 1 未暂停结果比较：metrics / CSV 除计时外一致；完整 CLI stdout 的 JSON 非计时字段一致。共八次完整训练的 96 个张量均核对键顺序、dtype、shape 与 torch.equal，完全相同。

五份当前版本训练日志（计时三份、暂停两份）共 171 条记录全部通过 Schema 和流字段校验，并逐条核对 progress 与 curve / metrics。计时日志每份 33 条；暂停日志每份 36 条，含暂停、继续确认及暂停心跳。

## 验证、文档与产物

- **最终命令**：uv sync --locked 通过（44 个锁定包）；uv run --locked pytest 最终 **107 passed，14.31 秒**，保留全部阶段 1 用例，并增加状态、暂停、HTTP、依赖、日志和 CLI 回归。唯一 warning 是已知 Torch 缺少 NumPy，未额外安装 NumPy。
- **暂停默认回归**：测试专用 counter 场景在 BatchEnv 与真实面板 ×1 均执行短训练 / 暂停 / 继续，比较指标、stdout 与权重；另测 PPO 异常 / Ctrl-C、尚无回合的 null、旧控制序号、心跳和虚拟时钟。既有编辑器结束 / R5 测试保留通过。
- **增量与安全**：十万条完整记录后只读取新增字节，末行 UTF-8 分段等待；覆盖新 inode / 截断、未知字段与类型、非法完整行、重复声明 / 未声明指标、越界 API、符号链接和祖先目录替换、控制文件链接、只读能力与运行替换后的能力重读。
- **无头页面**：Chrome headless 使用新的隔离 profile 和空闲调试端口，十万行数据下实际点击详情 / 暂停 / 继续，显示四张 SVG 曲线（含额外指标），最终仅约 884 个训练曲线点。无脚本异常，页面请求均为该 loopback 地址。没有打开真实浏览器，没有截图或真实用户配置修改。
- **独立安装**：uv build --package rl-monitor 通过；wheel 含 FORMAT.md、两个 Schema 和全部静态文件。新建 monitor-venv 仅安装这一份 wheel，确认找不到 torch / pysim / sim_rl，隔离模式导入和三步示例运行均通过。jsonschema 仅在根 dev 测试依赖，监控包运行依赖为空；Torch 仍 2.14.1，pysim 来源保持同级 editable。
- **文档逐项同步**：根 README 增加第三包、依赖方向、监控命令与独立示例；基础工具 README 写明 PPO 状态、暂停及 evaluate / play 边界；监控 README 说明安装、工具 API、增量 / 抽样、安全与示例；FORMAT 逐字段定义与示例 / 兼容；场景 README 增加查看训练、暂停和与仿真网关的区别；AGENTS 更新目录 / 依赖 / 接入范围。前端 README、docs/README、roadmap 同步入口、规范及阶段 2 完成情况。
- **两仓 git diff --check**：通过。前端只有说明和交接文档，未运行 verify.sh；本阶段也未重复阶段 1 的九组交叉评估。默认 RL 测试中的真实 Godot / pysim 回归照常通过。
- **检查脚本修正**：首轮无头检查把历史数据从写入器之外追加到同一个文件，违反单写入者约定，导致后续记录覆盖；已改由同一写入器生成十万行。重跑又遇到旧 Chrome profile 的调试端口文件，改为每次新 profile。最终页面检查通过。正式实现随后补齐能力重新核对、未知字段不覆盖内部游标、心跳最新步数及无效空对象拒绝测试，最终全套通过。

产物统一位于 sim-rl 的 `runs/rl-monitor-phase-2/`，不入库：

- `measure.py`、`measure.log`、`measurements.json`、`measurement-summary.json` 与六份 measure-* 训练目录 / stdout / stderr；
- `pause-check.py`、`pause-check.log`、`pause-results.json`、pause-batch / pause-panel 及对应 stdout / stderr；
- `validate-artifacts.py`、`artifact-validation.json` / .log；各训练目录的 curve.csv、metrics.json、policy.pt、status.jsonl；
- `browser-check.py` / .mjs / .log / .json、隔离 profile、browser-data-final；
- `final-sync.log`、`final-pytest-3.log`、`build-final.log`、`standalone.log`、`wheel-files.json`、dist-final、monitor-venv 与 standalone-example。

## 交接

本次仅交付阶段 2。sim-rl 的 main 提交为上述 `323d326`；sim-front 正式说明、本报告和索引同提交，由交接回复给出实际 SHA。两仓均不推送，计划未修改。训练、测试、监控及无头浏览器进程已结束；用户原有 Godot / 5577 网关进程保留。请 Claude Code 按 `fdb412a..323d326` 验收 AC7–AC13，并核对本报告的原始日志与结果；执行者提交后停止。
