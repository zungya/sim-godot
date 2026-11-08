# gateway-hub：阶段 1 验收与返工计划

- 任务 ID：gateway-hub
- 日期：2026-11-08（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行会话）
- 当前角色：审查者
- 状态：返工（R1–R4 交执行会话修复）。AC1、AC3、AC5–AC7 满足；AC2、AC4、AC8 各有未满足项
- 依据：[计划](001-gateway-hub-plan.md)（交接提交 f939384）阶段 1 的 D1–D9、D11–D16、H1、H3–H11、AC1–AC8 与「交接 · 审查」；[阶段 1 执行汇报](002-gateway-hub-phase-1-execution.md)
- Git 基线：f93938464042e320ddc9143561ebb88354f06c1a
- 审查目标：f30140d2fd297157a33a2e7dfe52fc5772e18915（阶段 1 执行提交）
- 下一接手者：Claude Code 执行会话。用户下达返工指令后修复 R1–R4，以 `[Claude][rework]` 提交

## 审查范围

f939384..f30140d 共 56 个文件。逐行阅读了以下内容：

- **面板：** hub、server、recording、`__main__` 与网页三个文件；`pysim connect`（link.py）与 pysim 命令行。
- **Godot：** SimulationLink、SimulationProtocol、SimulationSession、EditorContext、GatewayController、SimulationPanel、LocalSettings、Workspace 与 run_sim.gd。
- **测试：** 两个新夹具，12 个 Godot 套件的改动；pysim 的 test_gateway、test_link、test_gateway_updates 与两类对拍。
- **文档：** sim_protocol、python_sim、architecture、development、README、roadmap 与 pysim README。

另做五项独立核对：

1. **全套验证：** 重跑 `./tools/verify.sh --native`。
2. **真实操作：** 按计划「交接 · 审查」走五个用户流程。
   - 编辑器在桌面窗口里用真实点击；面板网页在无界面 Chrome 中用真实鼠标点击和文件选择。
   - 使用默认端口 5577 / 5578 / 8765、真实 uv 面板，以及真实的外部程序、命令行运行器和 pysim 进程。
3. **变异测试：** 在仓库副本中注入 43 种错误。
4. **全仓调用方：** 搜索仍按旧方式调用运行器的代码，并实际运行。
5. **其他：** D12 边界、半关闭，以及批量训练路径。

## 结论

返工。核心结构已按计划实现，验证扎实：枢纽、内部链路、两种模式、吸收、人工表单、pysim 启动和记录 v2，在真实操作中都表现正确。四个问题如下：

- **R1：** 文档列出的性能对比脚本仍按旧的监听式运行器调用 `--port`，现在直接失败。
- **R2：** 编辑器启动的面板还在旧仿真端口时，没有 formatInput 的地图也被拒绝运行，违反 D12。
- **R3：** D8 要求「面板显示会话实际使用的设置」。但有待回复 request 时，状态区不显示 world_state，而吸收重复 start 恰好发生在这种时候。
- **R4：** 旧文档写明的半关闭用法已经失效，新文档没有写新规则。

范围都清楚，复审只看 R1–R4 及受影响的部分。

| AC | 核对结果 |
| --- | --- |
| AC1 | 满足。真实操作中，lsof 显示只有面板的 Python 进程监听 5577 / 5578 / 8765。编辑器宿主、run_sim.gd 和面板启动的 pysim 各只有一条连到 127.0.0.1:5577 的 ESTABLISHED 连接，没有 LISTEN。多余的接入都被拒绝：第二个运行器以 1 退出，stdout 为空，stderr「面板已有仿真接入。」；编辑器「运行」显示「无法运行：面板已有仿真接入。」；第二个外部程序收到 busy 错误后被关闭 |
| AC2 | 一处不满足（R2），其余满足。真实操作中： ① 没有面板时点「运行」：只带 `--sim-port 5577` 启动真实 uv 面板，就绪后打开一次浏览器并接入。 ② 停在 tick 0，显示「已接入面板 · 等待开始」和面板地址提示。 ③ 不点「开始」，内核不发 request；「开始」后显示「等待回复：「红方队员」」。 ④ 拒绝运行的三种情况都说明原因：面板端口被占导致启动失败、uv 未设置（同时打开运行设置）、busy。 ⑤ 运行中停止面板，运行结束并显示「运行已结束：面板连接已断开。」。 ⑥ 面板已在运行时直接接入，不再打开浏览器；改了仿真端口后，formatInput 地图被拒绝。设置项已改名「仿真端口」 |
| AC3 | 满足。浏览器中：「开始 / 结束 / 重置 / 关闭」与 world_state 选项按会话状态启用，pysim 回合结束后只剩「重置 / 关闭」。表单列出可用动作，不可用的带原因（pick「不可用：no_target」）。提交后编辑器按每秒 4 tick 推进（1 tick 用时 617 ms）。编辑器暂停时，内核回 not_waiting，表单显示「内核拒绝：not_waiting · 编辑器已暂停…」后重新开放。人工输入模式下，外部程序的 observe 只记录为「未转发」 |
| AC4 | 满足，D8 的显示要求见 R3。 ① 外部程序连上即收到 hello。 ② 切换到外部程序模式后，只转发切换之后的内核输出。 ③ 重复 start 不转发也不回复，记录为「已吸收」；随后的 actions 原样转给内核，下一条 request 自动转发。 ④ 外部程序断开后，编辑器继续等待；新连上的程序只收到 hello。 ⑤ 切回人工输入后，已转发但未回复的 request 可以人工回答。 ⑥ 仿真断开后面板关闭外部连接：人工输入模式下外部程序直接读到 EOF，外部程序模式下先收到 ended。 ⑦ 仓库示例客户端（`--editor`，只改了默认端口）与演示剧本都跑完了编辑器回合，演示剧本收到信号「警报」 |
| AC5 | 满足。网页文件选择框选中损坏的文件和没有 formatInput 的文件时，分别显示 JSON_SYNTAX、NO_CONTROLLED 的代码、路径和原因，不启动进程。选中有效导出后，用面板自身的 Python 运行 `pysim connect <临时副本> --port 5577` 并接入；「开始 / 结束 / 重置 / 关闭」后进程以 0 退出，页面显示退出码。再次启动后停止面板：进程结束，临时目录删除，端口全部释放 |
| AC6 | 满足。导出的记录全部为 v2：四种来源、四种转发状态，以及接入、拒绝、断开、外部程序进出、hello、模式切换、pysim 启动 / 退出 / 拒绝事件齐全。网页「打开记录」离线显示 108 条；v1 记录被拒，显示「第 1 行：只支持 sim-gateway-record 版本 2 的记录」 |
| AC7 | 满足。protocol.py、kernel.py、observation.py、scene.py、schema、rl/、editor/core/scene/、simulation.gd、simulation_observation.gd 对 f939384 的差异为空。两类对拍都与汇报一致（数字见下文「验收证据」）。批量训练路径不启动面板：BatchEnv 16 个环境 × 200 步正常运行 |
| AC8 | 不满足（R1、R4）。各文档已按计划同步，verify.sh 不需要增删套件，`./tools/verify.sh --native` 与 `git diff --check` 通过，276 处本地链接有效。但 python_sim 列出的性能对比命令已失效（R1），半关闭规则也没有写清（R4）。R3 涉及的「状态区显示 world_state」也与 python_sim 的描述不符 |

### 对执行汇报中八项差异的意见

1. **判断「已开始」：** 接受。只有形状正确的 start 才算开始，变异 P17（任意 start 都算开始）被测试检出。
2. **外部程序半关闭：** 见 R4。实测外部程序发 close 或 end 后关闭写方向，读到 EOF 前什么都收不到。旧文档（f939384 的 `docs/python_sim.md:51`）写明支持这种用法，这是 signal-gateway 阶段 2 返工 R1 修好、用户确认过的行为。新结构下外部程序不再拥有会话，「关闭写方向就算断开」与 D11 一致，我建议接受，但必须写进文档（R4）。
3. **人工表单的「已回复」只是展示判断：** 接受。结果仍由内核裁决，内核拒绝后表单重新开放已实测。
4. **「运行」页签的面板地址：** 接受。link 行没有地址字段，接入别人启动的面板时只提示到面板查看。
5. **面板自动启动途中取消运行：** 接受。面板是代用户启动的，留着可用；关闭项目或退出编辑器时会停止。
6. **busy 的关闭方式：** 接受。先写 busy 行再读完对方数据，避免连接被重置；去掉读取的变异 P22 没有被测试检出，但这类时序在测试中难以稳定复现，代码审查确认处理正确。
7. **测试结构：** 接受。经面板对拍以 Session 为基准，内部链路对拍已证明两种仿真进程都与 Session 一致。
8. **本机残留的旧面板：** 审查开始时，PID 5273 / 5274 已不存在，5577 / 5578 / 8765 无人监听，来源无法再核实。gateway-launcher 验收在三种退出方式后都核对过进程为空；本次真实操作在 Command+Q 退出后也没有留下进程。

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R1 | **位置：** `pysim/examples/benchmark.py:45-63` 的 GodotPeer 仍以 `run_sim.gd … --port <端口>` 启动运行器并去连它。`docs/python_sim.md:178` 把它列为可用命令。**复现：** `uv run --project pysim --extra torch --locked python pysim/examples/benchmark.py --steps 5 --repeats 1 --warmup 1 --devices cpu --output .godot/…/benchmark.json`。在 f30140d 上，运行器报「用法：run_sim.gd -- <绝对项目目录> <地图 uid 或唯一名称> [--connect 5577]」，脚本以 JSONDecodeError 退出 1；同一命令在 f939384 上以 0 退出并给出结果。**违反：** 计划「命令行运行器改为 `--connect`」「不保留监听式运行器」，以及 AGENTS.md「Python 仿真同步」；AC8 | **预期：** GodotPeer 改为扮演面板，与 test_parity 的 Peer 相同：监听空闲端口，以 `--connect` 启动运行器，接受连接，读 hello，回 link accepted，再读就绪行。比较 Godot 与 Python 字节的逻辑不变。**验收：** ① 执行汇报附上述命令（小计数即可）以 0 退出的输出；② `git grep` 中没有其他仍以 `--port` 调用 run_sim.gd 的地方 | 执行会话 | 待修复 |
| R2 | **位置：** `editor/controllers/gateway_controller.gd:52-59` 的 run_simulation。「编辑器启动的面板仍在另一个仿真端口」的检查不看地图有没有 formatInput 角色。**复现：** 面板由编辑器启动后，把仿真端口改为 5599，再对没有 formatInput 的地图点「运行」，状态栏显示「无法运行：编辑器启动的监控面板仍在仿真端口 5577 等待接入…」（探针脚本见下文「验收证据」）。**违反：** D12「没有 formatInput 的场景照旧在本地运行，不接入面板」；AC2 | **预期：** 这项拒绝只针对需要接入面板的 formatInput 运行；没有 formatInput 的地图照常在本地运行，不受面板端口影响。**验收：** UI 套件补测，在同一状态下：没有 formatInput 的地图在本地运行（没有链路），formatInput 地图仍被拒绝 | 执行会话 | 待修复 |
| R3 | **位置：** `pysim/src/pysim/gateway/static/panel.js:29`，「会话」卡片第二行在有待回复 request 时显示等待的角色，只在没有 request 时才显示 world_state。被吸收的 start 在时间线上显示为「已吸收的重复 start · start · world_state=false」。**复现：** 人工输入模式下以 world_state=true 开始，切到外部程序模式，外部程序发 `{"type":"start","world_state":false}` 被吸收。此时状态区只显示「等待回复：「红方队员」」，看不到会话实际使用的 true（截图 `05-absorbed.png`）。**违反：** D8「它带的 world_state 不生效，面板显示会话实际使用的设置」；`docs/python_sim.md:54` 写的是「状态区显示…会话（回合、tick、world_state）」 | **预期：** 会话开始后，状态区始终显示会话实际使用的 world_state，有待回复 request 时也显示。与「状态由 Python 计算」一致，显示内容由 hub 给出，网页只渲染。**验收：** ① pytest：先吸收一个 world_state 不同的 start，此时有待回复 request，hub 给出的状态仍是会话实际使用的值；② 审查者在浏览器中核对 | 执行会话 | 待修复 |
| R4 | **位置：** `pysim/src/pysim/gateway/server.py:203-205`：外部程序读到 EOF 就按断开处理。`docs/sim_protocol.md:55` 与 `docs/python_sim.md` 都没写明这条规则；f939384 的 `docs/python_sim.md:51` 原本写着「客户端只关闭写方向时……继续转发回复」。**复现：** 外部程序模式下，真实面板接入 pysim。外部程序发 start 后发 close（或 end），立即 `shutdown(SHUT_WR)` 再读到 EOF：两种情况读到的都是 0 行，ended 被记录为「未转发」。**违反：** AC8 文档同步；用户确认过的旧行为被删除，却没有写出新规则 | **预期（按审查建议）：** 保留「关闭写方向即视为外部程序断开」的行为，写进 `docs/sim_protocol.md` 的「外部程序与面板」和 `docs/python_sim.md`：之后的内核输出不再转发；需要收到 close / end 回复的程序，应读到 EOF 后再关闭连接。如果用户在下达返工指令前改为要求继续支持半关闭，本项改为实现半关闭，审查会话届时修订本返工单。**验收：** ① 文档写明规则；② pytest 固定这一行为：外部程序发 close 后半关闭，面板记录外部程序断开，内核的 ended 记录为「未转发」 | 执行会话 | 待修复 |

## 非阻塞说明

按惯例留给以后的整理任务，本轮不需要返工：

1. **服务端拒绝重复启动 pysim 的检查没有测试（变异 P21 存活）：** 已有仿真接入时，网页会禁用「启动 pysim」，所以这条检查只能绕过页面直接调接口才触发；去掉后测试仍然通过。
2. **面板退出时结束 pysim 的分支没有覆盖（变异 P13 存活）：** 已接入的 pysim 在链路关闭时会自己以 0 退出，所以去掉 terminate 测试仍然通过。尚未接入的 pysim 走的正是这条分支。
3. **文件名重复：** pysim 校验失败时，状态行把文件名写了两遍，例如「broken.simscene.json · JSON_SYNTAX · broken.simscene.json · version · …」。
4. **等价变异（G5）：** 去掉「开始前不推进」的判断后，sim_interface_ui 仍然通过。开始前 formatInput 角色本来就在内核的等待列表中，时间不会推进，不需要处理。

## 验收证据

- **全套验证：** `./tools/verify.sh --native`（Godot 4.7.2，head f30140d）退出 0，没有失败套件，数字与汇报一致。
  - headless：63 个套件，共 9,302 项；native：39 个套件，共 2,089 项；pytest 638 项（258 秒）。
  - 改写的套件：sim_protocol 82 项、sim_runner 58、interaction_protocol 37、sim_interface_ui 33、gateway_launcher_ui 53、settings_ui 47；后三个的 native 变体也通过。
- **对拍：** 与汇报一致。
  - 内部链路：120 个随机 + 35 个定点会话，310 回合，13,970 条消息，matched、complete。
  - 经面板：Godot / pysim 各 20 个随机 + 35 个定点，各 110 回合、4,150 条消息，matched、complete。
- **真实操作：** `real_flow.gd`，87 项检查，0 失败。
  - 截图 10 张，含已接入、人工表单、内核拒绝、外部程序模式、吸收与交接、pysim 拒绝与运行、离线回放。
  - 第一次运行有 5 项失败，查明都是审查脚本自身的问题：Godot 的 OS.execute 经 shell 展开了 awk 的 `$2`，导致 lsof 结果为空；GDScript lambda 按值捕获字符串；读回文件框时与页面清空竞争。修正脚本后重跑，全部通过。
  - 只有第一次「打开浏览器」调用系统浏览器，之后只记录。设置写入临时文件。
  - 退出编辑器后，没有面板、pysim 或运行器进程，三个默认端口空闲。
- **变异测试：** 在副本中注入 43 种错误，39 种被检出，没有留下进程。
  - **Python 侧（25 种，检出 22 种）：**
    - 不吸收重复 start；人工模式转发内核输出或外部消息；不发 hello，或仿真后接入时不补发；仿真断开后不关外部连接；
    - 回合结束后不能重置；人工提交不查覆盖或不可用动作；内核拒绝后表单不重开；回放接受 v1；
    - 上传不校验；不删临时副本；pysim connect 忽略接入结果，或接入后关闭以 1 退出；任意 start 都算开始；
    - 接受第二个仿真或第二个外部程序；不记录模式切换；同次读取拆成多次写；面板「开始」不标记已开始；外部程序断开时关闭仿真。
  - **Godot 侧（18 种，检出 17 种）：**
    - 任意首行都当 accepted；跳过握手；busy 当作接受；链路关闭不结束运行；等待开始的文字；
    - 面板就绪后不重试；不拒绝旧端口；启动中直接拒绝；自动启动后不开浏览器；断开说成拒绝；
    - 运行器在接受前打印就绪行，或接受后关闭以 1 退出；编辑器多传 `--listen`；结束时不发 ended(editor)；第二个 start 重开回合；被拒后不启动面板；面板起不来时不拒绝。
  - **存活：** P13、P21、P22、G5，见上文。
- **其他：**
  - benchmark 在 f30140d 与 f939384 上的对照（R1）。
  - D12 探针（R2）。
  - 半关闭实测（R4）。
  - 批量训练：BatchEnv 冒烟运行，没有面板进程。
  - 改动的 Markdown 共 276 处本地链接与锚点有效；`git diff --check` 通过。
- **脚本与日志：** `.godot/review-gateway-hub/`，不纳入 Git。包括 real_flow.gd、cdp.mjs、ext.py、probe_local_run.gd、benchmark-head.log、benchmark-base.log、mutate_hub.log 与截图。

## 交接

- **返工：** 执行会话只修 R1–R4。
  - 写 `docs/agent/<当日>/NNN-gateway-hub-phase-1-rework.md`，逐项对应 R 编号，写明改动、验证和未解决事项；
  - 以 `[Claude][rework] gateway-hub: 阶段 1 …` 提交，结尾加 Co-Authored-By，同提交更新 `docs/agent/README.md`；
  - 不改计划和本返工单，不推送；
  - 完成后运行 `./tools/verify.sh --native` 与 `git diff --check`。
- **复审：** 审查会话只看 R1–R4 及受影响的部分。
  - R1：运行性能对比脚本；
  - R2：UI 套件与真实点击；
  - R3：pytest 与浏览器；
  - R4：文档与 pytest。
- **阶段 2：** 阶段 1 复审通过、用户另行下达指令后才开始。
- **推送：** f939384、f30140d 和本返工单都还没有推送；推送由用户决定，走 SSH。
