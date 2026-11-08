# gateway-hub：阶段 1 返工汇报（R1–R4）

- 任务 ID：gateway-hub
- 日期：2026-11-08（Asia/Singapore）
- 内容作者：Claude Code（执行会话）
- 当前角色：执行者（用户 2026-11-08 指定由 Claude Code 代替 Codex 执行；本轮按返工指令只修 R1–R4）
- 状态：R1–R4 修复与验证完成，待 Claude Code 审查会话复审；阶段 2 未开始
- 依据：用户的阶段 1 返工指令；[阶段 1 返工计划](003-gateway-hub-phase-1-rework-plan.md)（返工计划提交 5da68ef）、[计划](001-gateway-hub-plan.md)（f939384）末尾「执行者须知」与返工计划「交接」一节、[阶段 1 执行汇报](002-gateway-hub-phase-1-execution.md)（执行提交 f30140d）。计划与返工计划都未修改。
- Git 基线：5da68ef8e8914dbfe190a36856b2111a1184ca5d（返工计划提交；相对阶段 1 执行提交 f30140d2fd297157a33a2e7dfe52fc5772e18915 只增加了返工计划与索引，代码相同）
- 审查目标：代码、测试、正式文档、代理索引与本汇报同一提交；实际 head 由本文件的引入提交解析（`git log -1 --format=%H -- docs/agent/2026-11-08/004-gateway-hub-phase-1-rework.md`），复审范围为 5da68ef 到该提交。
- 下一接手者：Claude Code 审查会话，按返工计划「交接 · 复审」只看 R1–R4 及受影响的部分。

## 完成与证据

| R | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1 | [benchmark.py](../../../pysim/examples/benchmark.py) 的 GodotPeer 改为扮演面板，做法与 test_parity 的 Peer 相同：在 127.0.0.1 的空闲端口监听，以 `run_sim.gd -- <项目> <uid> --connect <端口>` 启动运行器，接受连接，从链路读 hello，回复面板自身的 `LINK_ACCEPTED` 字节（从 `pysim.gateway.hub` 导入），再要求 stdout 就绪行等于 `{"type":"ready","host":"127.0.0.1","port":<端口>,"scene":<uid>}`。之后交换、比较 Godot 与 Python 字节、close 时核对回复 / EOF / 退出码 0 的逻辑都不变。新的 `release()` 在正常关闭和初始化失败时都关闭链路、监听与管道，运行器仍在时结束它。[python_sim](../../python_sim.md) 的基准说明补了「基准扮演面板，运行器以 `--connect` 接入」，并把「服务端字节」改为「仿真发出的全部字节」；性能数字不变 | ① 返工计划中的命令（小计数）以 0 退出，输出见「验证与偏差」；另跑默认计数（`--devices cpu`）也以 0 退出，Godot TCP 中位数 120.78 批次/s，与文档的 120.8 一致。② `git grep -n "run_sim" -- ':!docs/agent'`：调用 run_sim.gd 的地方（benchmark、test_parity、test_gateway_parity、文档命令）都用 `--connect`；唯一带 `--port` 的是 [verify_sim_runner.gd:80](../../../tests/verify_sim_runner.gd)，它断言 `--port` 被拒并显示用法，不是调用方。两次运行后 `pgrep -fl "pysim.gateway\|pysim connect\|run_sim.gd"` 为空 | 已完成 |
| R2 | 「编辑器启动的面板仍在另一个仿真端口」的拒绝改为只针对会接入面板的运行：[SimulationSession](../../../editor/state/simulation_session.gd) 新增静态 `uses_panel(scene)`（原 `_init` 中的 formatInput 判断，`_init` 改为调用它）；[EditorContext](../../../editor/state/editor_context.gd).start_simulation 增加可选参数 `panel_refusal`，在应用草稿、检查诊断并导出之后，若参数非空且场景 `uses_panel`，就以该原因拒绝运行并返回，此时还没有会话和链路，也不发起连接；没有 formatInput 的场景忽略它，照常在本地运行。[GatewayController](../../../editor/controllers/gateway_controller.gd).run_simulation 只在自己启动的面板活跃且端口不一致时传入原因；暂停后继续运行不受影响（start_simulation 先处理继续）。README、sim_protocol、architecture、development 的相应描述已改为「只拒绝 formatInput 运行，没有 formatInput 的地图照常本地运行」 | [verify_gateway_launcher_ui](../../../tests/verify_gateway_launcher_ui.gd) 的 `_run_flow` 在同一状态下补测（编辑器启动的面板就绪于原端口，设置已改为新端口）：新建一张没有 formatInput 的地图，点「运行」在本地运行（`simulation.link == null`），Output 没有拒绝原因，面板状态不变且没有再次启动；结束后切回 formatInput 地图（并删除临时地图，后续步骤不受影响），点「运行」被拒，状态栏与 Output 都给出「请先停止监控面板」。变异核对：去掉 `uses_panel` 条件后套件在这条新断言处失败（「Suite aborted after 29 checks: assertion failed: …a map without formatInput still runs locally without a link」） | 已完成，待审查者真实点击 |
| R3 | 会话卡片第二行改由 hub 计算：[Hub](../../../pysim/src/pysim/gateway/hub.py).status() 新增 `session_detail`，会话开始后始终含会话实际使用的 `world_state=true / false`，有待回复 request 时其后接「等待回复：「角色」」（已回复时再接「 · 已回复，等待内核推进」），未开始或仿真断开后为「—」。[panel.js](../../../pysim/src/pysim/gateway/static/panel.js) 只渲染这段文字，元素 id 由 `waiting` 改为 `session-detail`（[index.html](../../../pysim/src/pysim/gateway/static/index.html)）。被吸收的 start 不改 hub 的 world_state，这一点原本就成立，问题只在显示。python_sim「控制与人工输入」改为写明这条规则 | ① [test_gateway](../../../pysim/tests/test_gateway.py) 新增 hub 单测：外部程序模式下 start(true) 转发、request 待回复、start(false) 被吸收后，`session_detail` 为「world_state=true · 等待回复：「角色」」，并覆盖开始前、已回复、回合结束、reset 后新 request 与断开；网络测试 `test_external_mode_forwards_batches_and_absorbs_repeated_start` 在吸收后另取 `/api/state`（网页渲染的同一份状态），核对同一文字。变异核对：按旧逻辑让等待文字取代 world_state，两个测试都失败。② 真实浏览器：真实 `pysim.gateway`（空闲端口）+ 手动驱动的仿真链路，面板以 world_state=true 开始，request 待回复，切到外部程序模式后外部程序发 start(false) 被吸收；headless Chrome 渲染出的 DOM 为 `<small id="session-detail">world_state=true · 等待回复：「红方队员」</small>`，截图 `.godot/gateway-hub-rework/r3-absorbed.png`（不入库） | 已完成，待审查者浏览器核对 |
| R4 | 按审查建议保留行为（[server.py](../../../pysim/src/pysim/gateway/server.py) 未改）：外部程序关闭写方向即视为断开。[sim_protocol](../../sim_protocol.md)「外部程序与面板」写明：只关闭写方向同样算断开，面板读到 EOF 就记录外部程序断开并关闭这条连接，之后到达的内核输出不再转发，因此不能指望收到刚发出的 close / end 的 ended 回复；需要这些回复的程序应保持连接继续读，end 读到 ended，close 一直读到 EOF，再关闭连接。[python_sim](../../python_sim.md) 在外部程序连接规则处写明同一规则并链接到协议 | [test_gateway](../../../pysim/tests/test_gateway.py) 新增 `test_half_closing_the_external_program_is_a_disconnect`：外部程序模式下，外部程序的 start 转发、request 转发后，外部程序发 close 并 `shutdown(SHUT_WR)`；close 照常送到内核，外部程序随即读到 EOF、收不到任何行；面板记录 close 为「已转发」，其后是「外部程序断开」事件；随后内核的 ended 记录为「未转发」 | 已完成 |

## 验证与偏差

- **R1 命令（返工计划原样，小计数）：**
  `uv run --project pysim --extra torch --locked python pysim/examples/benchmark.py --steps 5 --repeats 1 --warmup 1 --devices cpu --output .godot/gateway-hub-rework/benchmark.json` 以 0 退出，stdout：
  `{"platform": "macOS-26.5-arm64-arm-64bit", "torch": "2.14.1", "godot": "4.7.2.stable.official.ed1daf0bf", "steps": 5, "repeats": 1, "warmup": 1, "scene": "fps 5x5, one formatInput + one behaviorTree", "world_state": true, "trace_sha256": "fb72ef601e22b795fa97035a01aa38b0e9873715e0c2372843cdb8d25f70f04b", "trace_decisions": 100, "python_json_lines_decisions_per_second": 2007.4951868826322, "godot_tcp_decisions_per_second": 119.89952234646631, …}`。
  stderr 只有 torch 的「Failed to initialize NumPy」提示（本机未装 numpy，与本任务无关）。默认计数（`--devices cpu --output .godot/gateway-hub-rework/full/benchmark.json`）同样以 0 退出：trace_sha256 相同，Godot TCP 样本 120.78 / 120.81 / 120.76 批次/s，Python JSON 行 5,180.2 批次/s。文档中的 4,192.5 来自 python-sim 阶段 3 的测量，本轮没有改数字。
- **全套验证：** `./tools/verify.sh --native` 以 0 退出（日志 `.godot/gateway-hub-rework/verify-native.log`），0 个失败套件：headless 63 个套件 9,303 项检查，native 39 个套件 2,090 项检查（各比阶段 1 多 1 项，即 R2 新增的断言）；pysim pytest 640 项通过（比阶段 1 多 R3、R4 的 2 项）。对拍：内部链路 120 个随机 + 35 个定点会话、13,970 条消息，matched；经面板对拍 Godot 运行器与 `pysim connect` 各 20 + 35 个会话、4,150 条消息，matched、complete。局部也单独跑过 `./tools/verify.sh gateway_launcher_ui`（54 项检查）与 test_gateway 的相关用例。
- **`git diff --check`：** 通过。
- **残留进程：** 每次真实进程测试后 `pgrep -fl "pysim.gateway|pysim connect|run_sim.gd"` 为空；浏览器探针结束后没有残留的 headless Chrome。
- **Python 仿真同步：** 本轮不改导出格式、schema、仿真语义、观测、世界事件或 v5 协议；`session_detail` 只是面板网页接口的新字段。内核、Session、pysim.rl 未改动，对拍照常通过（见全套验证）。
- **R2 的实现取舍：** 没有采用「先建会话、再按需拒绝」：SimulationLink 在创建时就发起连接，被拒的运行仍会连到新端口上可能正在监听的面板，在那里留下一次接入与意外断开的记录，还会先输出 tick 0 日志。改为在 start_simulation 内、应用草稿并导出之后判断，判断条件与 SimulationSession 共用同一个 `uses_panel`，草稿改了角色控制方式时也按应用后的场景决定。
- **R4 的措辞：** 返工计划建议写「读到 EOF 后再关闭连接」。命令行宿主的 end 回复 ended 后保留链路，不会出现 EOF，因此文档分开写：end 读到 ended，close 读到 EOF。仓库示例客户端本来就在 close 之后读到 EOF 再退出，无需修改。
- **未解决 / 未处理：** 返工计划的非阻塞说明（P21、P13、pysim 校验状态行重复的文件名、G5）按惯例留给以后的整理任务，本轮未改。没有未运行的检查。

## 交接

- **Git 范围：** 基线 5da68ef；本汇报与代码、测试、正式文档、`docs/agent/README.md` 同一提交，不预填自身 SHA。未推送。
- **改动文件：** pysim/examples/benchmark.py；editor/controllers/gateway_controller.gd、editor/state/editor_context.gd、editor/state/simulation_session.gd；pysim/src/pysim/gateway/hub.py、static/panel.js、static/index.html；tests/verify_gateway_launcher_ui.gd、pysim/tests/test_gateway.py；README.md、docs/sim_protocol.md、docs/python_sim.md、docs/architecture.md、docs/development.md；本汇报与代理索引。
- **复审：** 按返工计划只看 R1–R4 及受影响的部分：R1 运行性能对比脚本；R2 跑 UI 套件并真实点击（编辑器启动面板后改仿真端口，分别对没有 formatInput 与有 formatInput 的地图点「运行」）；R3 跑 pytest 并在浏览器核对会话卡片；R4 核对文档与 pytest。
- **阶段 2：** 未开始，等阶段 1 复审通过、用户另行下达指令。
