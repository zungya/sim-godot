# gateway-hub：阶段 1 复审与验收

- 任务 ID：gateway-hub
- 日期：2026-11-09（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行会话）
- 当前角色：审查者
- 状态：通过（阶段 1）。R1–R4 已修复关闭，AC1–AC8 全部满足；阶段 2 待用户下达指令
- 依据：
  - [阶段 1 返工计划](../2026-11-08/003-gateway-hub-phase-1-rework-plan.md)（交接提交 5da68ef）；
  - [阶段 1 返工汇报](../2026-11-08/004-gateway-hub-phase-1-rework.md)；
  - [计划](../2026-11-08/001-gateway-hub-plan.md)（f939384）阶段 1 的 AC1–AC8 与「交接 · 审查」；[阶段 1 执行汇报](../2026-11-08/002-gateway-hub-phase-1-execution.md)（f30140d）。
- Git 基线：5da68ef8e8914dbfe190a36856b2111a1184ca5d
- 审查目标：5e440173480fa7a0426f15b30820e4b67414192c（R1–R4 返工提交）
- 下一接手者：用户（阶段 1 完成；阶段 2 等用户另行下达指令）

## 审查范围

5da68ef..5e44017 共 16 个文件，逐行阅读了全部代码、测试和文档改动：

- **R1：** `pysim/examples/benchmark.py` 的 GodotPeer。
- **R2：** GatewayController.run_simulation、EditorContext.start_simulation、SimulationSession.uses_panel。
- **R3：** hub 的 `session_detail`、panel.js、index.html。
- **R4：** sim_protocol 与 python_sim 的规则说明。
- **测试：** test_gateway 新增的 3 处，gateway_launcher_ui 新增的断言。
- **文档：** README、architecture、development 的同步改动。

受影响的部分：每次「运行」都会经过改动后的 start_simulation，面板网页的元素也改了名。因此除了逐项复核，我还在返工后的代码上重跑了全套验证和阶段 1 的整套真实操作。

## 结论

通过。R1–R4 都已修复，并有能检出原问题的测试或可运行的证据；没有发现新问题。阶段 1 的 AC1–AC8 全部满足，其中 AC2、AC4、AC8 原先未满足的部分已关闭。

| ID | 复核结果 | 状态 |
| --- | --- | --- |
| R1 | GodotPeer 改为扮演面板：监听空闲端口，以 `--connect` 启动运行器，接受连接，读 hello，回 link accepted，并核对就绪行与端口和场景一致。初始化失败和正常关闭都会释放连接、监听和进程。返工计划中的命令（小计数）以 0 退出，100 个决策批次的轨迹哈希 `fb72ef60…f70f04b` 与 f939384 上同一命令的结果相同，说明新链路上 Godot 运行器的字节没有变化。`git grep` 中已没有以 `--port` 调用 run_sim.gd 的地方 | 关闭 |
| R2 | 拒绝原因由控制器交给 start_simulation。context 在应用草稿、导出之后，按 `uses_panel` 只拒绝会接入面板的运行；拒绝时不建会话，也不连接。这样判断依据的是应用草稿后的场景，与 SimulationSession 共用同一个判断，取舍合理。真实点击核对（真实 uv 面板在 5577，设置窗口中键入 5599）：没有 formatInput 的地图在本地运行，时间推进，没有任何 TCP 连接，也没有重复启动面板或打开浏览器；formatInput 地图被拒绝，状态栏和 Output 都给出原因，编辑器没有连接，面板也没有收到接入或拒绝记录。变异核对：所有地图都拒绝、formatInput 地图不拒绝、控制器不传原因，三种都被 gateway_launcher_ui 检出，第一种由新增的本地运行断言发现 | 关闭 |
| R3 | `session_detail` 由 hub 计算，会话开始后始终带实际的 world_state，有待回复 request 时后接等待的角色；网页只渲染这段文字。浏览器中实测：以 world_state=true 开始，等待中显示「world_state=true · 等待回复：「character」」。外部程序的 start(world_state=false) 被吸收、没有回复，显示不变，hub 的 world_state 仍为 true。人工回答后，下一条 request 显示同样的 world_state；运行结束后恢复「—」；不勾选 world_state 开始时显示「world_state=false · 等待回复…」。变异核对：「等待文字取代 world_state」和「被吸收的 start 改写 world_state」都被 pytest 检出 | 关闭 |
| R4 | 保留「关闭写方向即断开」，并已写入 sim_protocol「外部程序与面板」和 python_sim。措辞按宿主区分：end 读到 ended，close 读到 EOF，再关闭连接。这比返工计划的建议更准确，因为命令行宿主在 end 之后保留链路。新增的 pytest 固定了这一行为：close 照常送到内核，外部程序读到 EOF，ended 记为「未转发」。变异核对：把半关闭改成「等仿真断开才结束」后，单独运行这个新测试也会失败 | 关闭 |

| AC | 复审后的结论 |
| --- | --- |
| AC1 | 满足（阶段 1 已核对；返工没有改动链路和端口） |
| AC2 | 满足。原先未满足的 R2 已关闭；返工后重跑整套真实操作，自动启动、接入、拒绝与断开全部照旧 |
| AC3 | 满足 |
| AC4 | 满足。D8 的显示要求（R3）已关闭 |
| AC5 | 满足 |
| AC6 | 满足 |
| AC7 | 满足。从 f939384 到 5e44017，Session、内核、观测、导出、schema 与 rl 的差异为空；两类对拍重跑一致 |
| AC8 | 满足。R1、R4 已关闭；`./tools/verify.sh --native` 与 `git diff --check` 通过，返工改动的 Markdown 共 274 处本地链接有效 |

## 验收证据

- **全套验证：** `./tools/verify.sh --native`（head 5e44017）退出 0，没有失败套件，数字与返工汇报一致。
  - headless：63 个套件，共 9,303 项；native：39 个套件，共 2,090 项；pytest 640 项（255 秒）。
  - gateway_launcher_ui 在 headless 与 native 下都是 54 项。
- **对拍：** 重跑结果与阶段 1 相同。
  - 内部链路：120 个随机 + 35 个定点会话，310 回合，13,970 条消息，matched、complete。
  - 经面板：Godot / pysim 各 20 + 35 个会话，各 110 回合、4,150 条消息，matched、complete。
- **返工专项真实操作：** `rework/rework_flow.gd`，25 项，0 失败。编辑器真实点击，面板网页在无界面 Chrome 中真实点击，使用真实 uv 面板和默认端口；截图 `r3-absorbed.png`、`r3-false.png`。
  - 第一次运行有 2 项失败，原因在审查脚本：开头点「监控面板」时按设计会打开一次浏览器，脚本却要求打开记录为空。改为「此后没有新增打开」后重跑全部通过。
- **阶段 1 整套真实操作重跑：** 87 项，0 失败。这次打开浏览器的调用只记录，不弹出系统浏览器。退出编辑器后没有残留进程，三个默认端口空闲。
- **变异测试：** 针对返工注入 6 种错误（R2 三种、R3 两种、R4 一种），全部被检出；R4 的变异还单独用新测试确认过。
- **R1：** `rework/benchmark-rework.log` 与阶段 1 的 `benchmark-base.log` 轨迹哈希相同。
- **脚本与日志：** `.godot/review-gateway-hub/rework/` 与 `.godot/review-gateway-hub/real_flow_regression.txt`，不纳入 Git。

## 非阻塞说明

沿用阶段 1 返工计划的四条，本轮按约定没有处理，留给以后的整理任务：

1. 服务端拒绝重复启动 pysim 的检查没有测试（P21）。
2. 面板退出时结束尚未接入的 pysim，这一分支没有覆盖（P13）。
3. pysim 校验失败时，状态行把文件名写了两遍。
4. 等价变异 G5，不需要处理。

## 交接

- **阶段 1：** 验收通过。
- **阶段 2：** 手动转发（D10）、预检标注（H2）、在面板中设置并保存外部程序端口（D13）。要等用户另行下达指令，仍由执行会话执行，按计划 AC9–AC12 验收。
- **推送：** f939384、f30140d、5da68ef、5e44017 与本验收单都还没有推送；推送由用户决定，走 SSH。
