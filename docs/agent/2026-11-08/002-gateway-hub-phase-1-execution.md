# gateway-hub：阶段 1 执行汇报（枢纽结构与两种模式）

- 任务 ID：gateway-hub
- 日期：2026-11-08（Asia/Singapore）
- 内容作者：Claude Code（执行会话）
- 当前角色：执行者（用户 2026-11-08 指定由 Claude Code 代替 Codex 执行）
- 状态：阶段 1 实现与验证完成，待 Claude Code 审查会话验收；阶段 2 未开始
- 依据：用户 2026-11-08 的阶段 1 执行指令（D1–D9、D11–D16，H1、H3–H11，AC1–AC8）；[计划](001-gateway-hub-plan.md)（计划提交 f939384，按其「执行者须知」执行，计划未修改）。
- Git 基线：f93938464042e320ddc9143561ebb88354f06c1a
- 审查目标：代码、测试、正式文档、代理索引与本汇报同一提交；实际 head 由本文件的引入提交解析（`git log -1 --format=%H -- docs/agent/2026-11-08/002-gateway-hub-phase-1-execution.md`），审查范围为基线到该提交。
- 下一接手者：Claude Code 审查会话，验收阶段 1 的 AC1–AC8，并按计划「交接 · 审查」走五个用户流程。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | 面板（`pysim.gateway`）只在 127.0.0.1 监听仿真端口、外部程序端口和网页端口。编辑器宿主、命令行运行器和 `pysim connect` 都改为主动连接：新增 [SimulationLink](../../../editor/core/sim/simulation_link.gd) 替换监听式 SimulationServer，[run_sim.gd](../../../tools/run_sim.gd) 改为 `--connect`，[pysim/link.py](../../../pysim/src/pysim/link.py) 是 Session 外的 TCP 传输。多余的仿真进程收到 `{"type":"link","status":"busy","message":"面板已有仿真接入。"}`，多余的外部程序收到原有 busy 错误，然后都被关闭 | sim_runner 用 lsof 核对运行器只有连到面板端口的 ESTABLISHED、没有 LISTEN；gateway_launcher_ui 真实启动中核对编辑器自身没有 LISTEN。test_gateway 覆盖单仿真 / 单外部程序和 busy 字节，test_gateway_parity 用真实 Godot 运行器和 pysim 各验证一次第二个仿真进程被拒（stdout 为空、非零退出、带原因） | 已完成，待审查者用 lsof 核对 |
| AC2 | 有 formatInput 的场景点「运行」由 [GatewayController](../../../editor/controllers/gateway_controller.gd).run_simulation 编排：先接入；连接被拒绝时用设置中的 uv 启动面板，就绪后重试一次并打开一次浏览器；面板正在启动时等待；编辑器启动的面板仍在另一个仿真端口时拒绝运行。运行停在 tick 0，状态文字为 H11 的四种，面板「开始」之后才收到第一条 request。uv 未设置、面板启动失败、重试仍被拒、busy 时拒绝运行并说明原因；接受后链路断开则结束运行并说明原因。没有 formatInput 的场景仍在本地运行。设置项 `external_port` 改为 `sim_port`「仿真端口」 | gateway_launcher_ui 用替身覆盖自动启动、只开一次浏览器、已运行面板直接接入、端口不一致、启动失败、未设置 uv、启动途中等待与取消；真实 uv 面板从「运行」自动启动并接入。sim_interface_ui 覆盖接入前后的状态文字、开始前不推进、busy、链路中途断开结束运行。settings_ui 覆盖改名，以及旧的 `external_port` 按未登记项报告 | 已完成，待审查者真实操作 |
| AC3 | [hub.py](../../../pysim/src/pysim/gateway/hub.py) 计算控制按钮可用性：「开始」已接入且未开始，「结束」回合进行中，「重置」已开始（含回合已结束），「关闭」已接入。「开始」带 world_state 选项，默认勾选。待回复的 request 生成人工表单，列出可用和不可用动作及原因；提交前检查是否恰好覆盖全部角色、只选可用动作；内核拒绝后表单重开并显示原因。人工输入模式下外部消息只记录为「未转发」 | test_gateway：hub 单测覆盖可用性、表单内容、提交校验和拒绝后重开；真实 `pysim connect` 经 HTTP 完成开始 / 人工提交 / 结束 / 重置 / 关闭；手动驱动的链路覆盖人工模式只记录。gateway_launcher_ui 用真实面板 API 开始并人工回答编辑器运行。headless Chrome 截图（不入库）核对页面 | 已完成，待审查者在浏览器真实操作 |
| AC4 | 外部程序连上就收到面板保存的 hello；还没有仿真时，接入后再发。外部程序模式双向原样转发，一次读到的多行合并为一次写入。切换后只转发之后到达的内核输出。会话开始后的重复 start 被吸收。外部程序断开后仿真继续等待；仿真断开时先转发最后的输出，再关闭外部连接。[tools/sim_client_example.py](../../../tools/sim_client_example.py) 只把默认端口改为 5578 | test_gateway 逐条覆盖以上规则（含批量与分片）。test_gateway_parity：示例客户端不加 `--editor`，经面板驱动 Godot 运行器和 pysim 各跑完两回合；gateway_launcher_ui：示例客户端加 `--editor`，在外部程序模式下从头控制真实编辑器跑完一回合 | 已完成，待审查者用演示剧本真实操作 |
| AC5 | 网页选择导出文件后，内容上传到面板，按 load_scene + Session 严格校验（含 NO_CONTROLLED），通过后保存为临时副本，用面板自身的 Python 运行 `python -m pysim connect`。校验失败按代码、路径、原因显示，不启动；已有仿真接入或上次启动的进程仍在运行时拒绝。进程退出码和 stderr 显示在网页上；面板退出时结束该进程并删除临时副本 | test_gateway：JSON_SYNTAX / NO_CONTROLLED 拒绝且不启动；启动后接入、临时副本内容、重复启动 409、close 后退出码 0；面板关闭后进程已结束、临时目录已删 | 已完成，待审查者核对进程列表 |
| AC6 | [recording.py](../../../pysim/src/pysim/gateway/recording.py) 升为记录 v2：会话按「一次仿真接入」组织；line 带 origin（kernel / external / panel / manual）和 status（forwarded / unforwarded / absorbed / sent）；接入、拒绝、断开、外部程序进出、hello 发送、模式切换、pysim 启动 / 退出 / 拒绝都写入记录。实时显示和离线回放共用同一投影；replay 只接受版本 2，其他版本或未知类型明确拒绝 | test_gateway：导出全部事件和全部来源 / 状态组合，`--record` 文件与导出一致，回放投影与实时一致，v1 被拒（API 返回 400）。test_gateway_updates 覆盖增量流、有界尾部、裁剪与重置 | 已完成 |
| AC7 | Session、内核、观测、导出、schema 与 pysim.rl 无改动：`git diff f939384` 对 protocol.py、kernel.py、observation.py、scene.py、schema.json、rl/、editor/core/scene/、simulation.gd、simulation_observation.gd 均为空。内部链路对拍：测试扮演面板，同时接入 run_sim.gd 和 `pysim connect`，两者都与进程内 Session 逐字节比较。经面板对拍：面板以外部程序模式运行，外部程序收到的字节与 Session 逐字节比较 | 结果见下节；两类对拍全部 complete、matched | 已完成 |
| AC8 | 同步了 sim_protocol（连接方式、内部链路、仿真进程、外部程序对照表、编辑器宿主、删除重连）、python_sim（两条路径分开写、面板中间件、`pysim connect`、记录 v2、两类对拍）、architecture、development、README、roadmap 和 pysim/README。verify.sh 的 Godot 套件列表不变（没有增删套件）；pysim 删除了 test_gateway_polish.py，新增 test_link.py，由默认 pytest 收集 | 完整验证、`git diff --check`、本地链接检查见下节 | 已完成 |

## 实现说明

- **pysim 面板分三层：**
  - hub：不依赖网络的状态机，负责路由、吸收、控制、表单和状态；
  - server：监听三个端口、执行 hub 的决定、管理 pysim 子进程，HTTP 只把请求提交到事件循环；
  - recording：记录 v2 与投影。
  页面只显示 Python 计算的状态并提交操作；`/api/source`、来源卡片、旧中继和 Python 来源都已删除。
- **Godot 分层：**
  - core 的 SimulationLink 只管主动连接、hello、link 行和 v5 行收发；
  - SimulationProtocol 删除编辑器重连后重发 request 的分支和 `connection_started`；
  - state 的 SimulationSession 持有链路，提供状态文字、`failure` 与 `attached`，EditorContext 新增 `refuse_simulation`；
  - 「运行」的编排在 GatewayController，state 不持有进程，也不引用控制器。
- **编辑器启动面板：** 只传 `--sim-port <仿真端口>`。控制器的 listen_port / panel_port 默认 0（不传），只有测试会设为空闲端口，避免占用默认的 5578 / 8765。就绪行按新格式校验，sim_port 必须与所传一致。
- **测试夹具：**
  - Godot 新增 SimulationPanelFixture 扮演面板，替换 SimulationClientFixture；
  - UIFixture 默认改用临时设置文件，并把面板启动和浏览器换成替身，所以任何 UI 套件意外走到自动启动时，都不会启动真实面板，也不会打开浏览器；
  - 依赖「仿真监听、测试来连」的套件全部改写。

## 验证与偏差

- 完整验证：在最终代码上运行 `./tools/verify.sh --native`，退出码 0，0 个失败套件。63 个 headless 套件共 9,302 项检查，39 个 native 套件共 2,089 项检查；638 项 pysim 测试通过（258.27 秒）。
- 内部链路对拍：120 个随机 + 35 个定点会话，310 回合，13,970 条消息；Godot 运行器和 pysim connect 都与 Session 逐字节一致，结果 complete。
- 经面板对拍：Godot / pysim 各 20 个随机 + 35 个定点会话，各 110 回合、4,150 条消息，全部 matched、complete。
- 改写的套件：sim_protocol 82 项，sim_runner 58 项，interaction_protocol 37 项，sim_interface_ui 33 项，gateway_launcher_ui 53 项，settings_ui 47 项；后三个的 native 变体也通过。
- 其他检查：运行后 `pgrep -fl "pysim.gateway|pysim connect|run_sim.gd"` 没有本次留下的进程；`git diff --check` 通过；变更 Markdown 的 276 处本地链接与锚点有效。headless Chrome 截图（`.godot/previews/hub/`，不入库）显示状态区、模式、控制、人工表单、pysim 启动和带来源 / 转发状态的时间线。
- 未运行：`--display`（没有窗口模式改动）；torch 测试（pysim.rl 无改动）；用真实浏览器点击和默认端口 5577 / 5578 / 8765 走完整流程，留给审查者，自动测试一律使用空闲端口和浏览器替身。

### 与计划的差异和需要审查者留意的地方（均未改变需求或格式契约）

1. **判断「已开始」：** 面板发出或转发一条形状与内核相同的 start（`{"type":"start","world_state":<布尔>}`，没有其他字段）时，就算会话已开始，这样紧接着的第二个 start 也会被吸收。形状不对的 start 照常转发，由内核回错，不算开始。
2. **外部程序半关闭：** 外部程序关闭写方向（EOF）就视为断开。旧中继支持半关闭后继续收回复，新面板不再支持。仓库示例客户端和测试都不依赖半关闭。
3. **人工表单的「已回复」只是展示判断：** 人工提交后，内核回 error 就重开表单并显示原因，下一条 request 或 ended 到达时更新。外部程序在同一次写入里把 actions 和其他消息一起发出时，error 可能被误归给 actions，最多短暂重开表单；结果仍由内核决定。
4. **「运行」页签的面板地址：** 只有编辑器自己启动的面板才知道地址；接入别人启动的面板时只显示「外部程序端口请在面板中查看」。计划固定了 link 行的格式，没有地址字段。
5. **面板自动启动途中取消运行：** 运行结束，已在启动的面板继续运行，就绪时照常打开浏览器；关闭项目或退出编辑器时停止它。
6. **busy 的关闭方式：** 面板拒绝多余的仿真进程或外部程序时，先写 busy 行，再读完对方已发的数据，然后关闭，避免连接被重置导致对方读不到 busy 行。关闭面板时先取消连接任务，再等待监听关闭；Python 3.12 的 wait_closed 会等全部连接结束，原顺序会卡住。
7. **测试结构：**
   - test_gateway_polish.py（来源切换、中继归因、半关闭）随旧中继删除，仍适用的错误摘要、Origin、回放版本检查并入 test_gateway.py；
   - 经面板对拍以进程内 Session 为基准，内部链路对拍已证明两种仿真进程都与 Session 一致，所以不再为每个案例另起一个直连进程；
   - 示例客户端的检查从 sim_runner 移到 pysim 对拍（不加 `--editor`）和 gateway_launcher_ui（加 `--editor`）。
8. **本机残留的旧面板：** 执行中发现 PID 5273 / 5274 一直在运行旧版面板，命令行是 `--godot 5577 --listen 5578 --panel 8765`，早于本次测试，应是 gateway-launcher 验收时留下的。我没有动它。新版编辑器的「运行」会连到 5577，而旧面板不监听 5577，所以编辑器会自己启动新面板；但新面板需要 8765，会因端口被占而启动失败。真实操作前请先结束这个旧进程。

## 交接

- Git 基线 f939384；代码、测试、文档、代理索引与本汇报同一提交，不预填自身 SHA。
- **新增：**
  - `editor/core/sim/simulation_link.gd`
  - `pysim/src/pysim/link.py`、`pysim/src/pysim/gateway/hub.py`
  - `pysim/tests/test_link.py`
  - `tests/helpers/simulation_panel_fixture.gd`（均含 uid）
- **删除：**
  - `editor/core/sim/simulation_server.gd`
  - `tests/helpers/simulation_client_fixture.gd`（均含 uid）
  - `pysim/tests/test_gateway_polish.py`
- **修改：**
  - 面板的 server / recording / static / `__main__`、pysim `__main__`；
  - SimulationProtocol、SimulationSession、EditorContext、GatewayController、Workspace、SimulationPanel、LocalSettings、run_sim.gd、示例客户端；
  - 12 个 Godot 套件与 UI / 替身夹具，pysim 的 gateway、updates 与两类对拍测试；
  - 文档。
- **请审查会话验收阶段 1 的 AC1–AC8，并按计划「交接 · 审查」：**
  - 用真实点击和浏览器走完五个用户流程，第 3 个流程中的「手动转发」属于阶段 2，本阶段只核对之前的步骤；
  - 用 lsof 核对端口表；
  - 核对进程列表和对拍日志。
- 阶段 2（D10、H2、外部程序端口设置）未开始；未推送。
