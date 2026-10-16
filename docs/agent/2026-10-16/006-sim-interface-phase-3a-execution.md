# sim-interface：阶段 3a 执行汇报

- 任务 ID：sim-interface
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 3a 已实现并完成验证，待 Claude Code 验收
- 依据：用户授权执行[sim-interface 计划](005-sim-interface-plan.md)阶段 3a，交接提交 `8ed06c5a339d5726b14ac8a66a694272ac664056`；承接[simulation 阶段 2 验收](004-simulation-phase-2-review.md)
- Git 基线：`8ed06c5a339d5726b14ac8a66a694272ac664056`
- 审查目标：代码、测试、正式文档、本汇报和索引同一提交；实际 head 由本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC3a.1 | 纯 SimulationObservation 投影当前 time、自身状态、排序的可见格、视野内其他角色 / 物品 / camera、可见地形变化、动作与稳定失败代码。角色事件只含自己的 action / enter / exit，noticeCli 只进入世界事件；查询不移动游标 | sim_observation 覆盖显隐不限制观测、自己 / 视野外 / 移除对象过滤、初始已开门不算变化、视野外地形仅进入完整世界、四种失败原因；sim_protocol 用已有未消耗事件重复 observe，验证非 formatInput 的游标保留 | 已完成 |
| AC3a.2 | SimulationProtocol 托管 formatInput，独立于 UI / 网络；支持全部消息，按 Priority 合并到期角色，带精确 time / elapsed / episode、角色事件与全部世界事件，按协商附 world.state | GDScript TCP 客户端覆盖握手、完整消息、独立 Quota 5 / 2 请求时间、所有世界事件种类、Priority 与文档顺序不同、world_state 两种选择及角色查询 | 已完成 |
| AC3a.3 | 严格 JSON / 字段边界校验；全部动作合法才调度任何意图；错误不消耗时间、事件或部分提交；第二个连接收到 busy 后关闭 | 端到端触发全部 11 个 error.code；检查 unknown_character / invalid_action 的相关字段；逆序字典、一个合法加一个非法动作、漏项、重复键、非法 UTF-8、分片、多行、第二客户端关闭与原连接保留 | 已完成 |
| AC3a.4 | 同时抢格属于运行结果，按 Priority 决定；失败仍转向、耗满时间，下一次观测有 blocked / by | TCP 场景中两角色同刻移入一格，较小 Priority 成功；另一个在 time=60 的下一请求报告 blocked / by，未回复协议 error；另测 Priority 与文档顺序相反 | 已完成 |
| AC3a.5 | end 保留连接并结束当前回合；之后只接受 reset / close；reset 重建初始世界与全部游标、episode 加 1；close 活跃回合先发 ended 再退出 | 协议端到端与真实 CLI 子进程覆盖 start 前 close、end 后四类已知命令拒绝、reset、活跃回合 close 和已结束后 close；连接断开也使 CLI 退出 | 已完成 |
| AC3a.6 | 服务端按固定键顺序输出；同一输入与动作序列产生逐字节相同消息；reset 后只改变 episode 编号 | 两次真实 TCP 会话完整消息记录逐字节相等；每次会话重放两个回合，归一化唯一变化的 episode 后逐字节相等；JSON 完整文档示例也作字节回归 | 已完成 |
| AC3a.7 | run_sim.gd 复用 ProjectStorage 选 uid / 唯一名称并校验，只监听 127.0.0.1；就绪输出单行 JSON；无超时、不按墙钟限速，其他控制方式 wait 并各提示一次；close / 断连退出，不写项目 | sim_runner 启动真实 Godot 子进程验证参数 / 目录 / 场景 / 无受控角色 / 端口占用错误；macOS socket 表核对绑定；10 次长 wait 推进 200 tick 在 5 秒内完成；退出码和项目指纹验证。手工 Python 示例与空闲 CPU 采样见下方 | 已完成 |
| AC3a.8 | 新增 sim_protocol.md 完整协议与可执行消息示例；README、文档导航、architecture、development 同步；scene_format 固定 Quota 1–5、每 tick 最多 10 个不均匀行动时刻；标准库 Python 客户端演示 end / reset / close | 文档完整交换示例逐字节验证；Python 实际连接 CLI，两回合各 20 次决策，reset 后均在 tick 17/5 结束；本地链接检查见下方 | 已完成 |
| AC3a.9 | sim_observation、sim_protocol、sim_runner 登记 verify.sh；保留现有 UI / native 套件 | 最终 `./tools/verify.sh --native`：67 套件、9245 检查、0 失败；资源导入成功 | 已完成 |

## 实现与边界

- [Simulation](../../../editor/core/sim/simulation.gd) 增加可选输入控制方式（编辑器默认 directInput、命令行 formatInput）、初始地形格快照、全部世界事件与稳定失败字段。中文 UI 日志和角色结果继续保留；通过 events(id, since) 与 event_count 读取增量，避免每次请求复制完整历史。
- [SimulationObservation](../../../editor/core/sim/simulation_observation.gd) 只读投影；[SimulationProtocol](../../../editor/core/sim/simulation_protocol.gd) 持有回合、待回复批次、世界 / 每角色游标和上次请求时间。receive 处理消息，advance 由宿主驱动，网络与墙钟不进入协议状态机。
- [SimulationServer](../../../editor/core/sim/simulation_server.gd) 负责 loopback TCP、单客户端、UTF-8 / LF 缓冲与部分写入队列；无效 UTF-8 在进入 Godot 解码前拒绝。协议测试包含超过 1 MB 的初始场景传输，确认后续消息仍可读取。
- [run_sim.gd](../../../tools/run_sim.gd) 只读磁盘项目；按 uid 优先、否则唯一名称选场景，不执行用户脚本。等待网络时每轮让出 5 ms，仿真直接推进到下一次决策。没有接入 EditorContext、端口 UI、混合输入或画布图标。

## 验证

局部验证已通过：sim_observation **16**、sim_protocol **73**、sim_runner **30**，以及 simulation **188**、simulation_phase_2 **106**。日志为 `.godot/sim-interface-3a/targeted-core.log`（协议当时 71 项，随后加入大消息两项）、`.godot/sim-interface-3a/protocol-large.log`（协议最终 73 项）。

最终完整命令：

```sh
./tools/verify.sh --native
```

Godot 4.7.2，**42 个 headless、25 个 native 套件，共 9245 检查、0 失败**；资源导入成功，逐套件日志没有 SCRIPT ERROR / ERROR。最终全量一次通过。聚合日志位于 `.godot/sim-interface-3a/full-native.log`，逐套件日志保存在 `.godot/sim-interface-3a/verification-final/`，汇总为 `.godot/sim-interface-3a/verification-summary.json`。

`git diff --check` 与本次修改 Markdown 的本地链接检查通过；新增 GDScript 的 `.gd.uid` 已由资源导入生成并随本次提交交付。

Python 示例使用 `PYTHONPYCACHEPREFIX=.godot/sim-interface-3a/pycache python3 -m py_compile tools/sim_client_example.py` 检查语法；Python 不进入 verify。自动测试使用 GDScript TCP 客户端和真实 Godot 子进程，临时项目由 VerifySuite 清理；日志、探针和手工示例项目仅放在 `.godot/sim-interface-3a/`。

局部开发曾发现并修正 typed Array 在条件表达式中丢失类型、测试客户端在断开后读取 socket、无变化的测试事务返回空提交等问题。loopback 验证使用 macOS 实际 socket 表，避免依赖本机其他地址的路由行为。以上均已完成受影响回归；最终全量结果以上方为准。

## Python 示例实际运行

在 `.godot/sim-interface-3a/manual-project` 建立有效 v6 项目，含两个 formatInput 角色（Quota 5 / 2）、camera、拾取物、门 / passEvent、signalEvent、timer 和 jump，使用 uid `4869ad3b-5f7f-43e5-88bc-14f619cc2769`：

```sh
godot --headless --no-header --path /Users/zungya/Project/godotProject/sim-front -s res://tools/run_sim.gd -- /Users/zungya/Project/godotProject/sim-front/.godot/sim-interface-3a/manual-project 4869ad3b-5f7f-43e5-88bc-14f619cc2769 --port 52756
python3 tools/sim_client_example.py --port 52756 --steps 20 --seed 7
```

实际客户端输出：

```text
connected: Interface, controlled=character,character_2
episode 1: 20 decisions, tick 17/5, reason=client
episode 2: 20 decisions, tick 17/5, reason=client
closed
```

客户端与服务端退出码均为 0，项目全部文件的内容指纹未变；lsof 确认仅监听 127.0.0.1:52756。等待连接的 1.514 秒采样内，进程 CPU 时间增加 0.020 秒，未空转占满 CPU。日志与原始证据：`manual-python-client.log`、`manual-runner.stdout.log`、`manual-runner.stderr.log`、`manual-listen.log`、`manual-summary.json`，均在 `.godot/sim-interface-3a/`。

## 范围与交接

阶段 3a 已按计划实现；协议版本为 1，节点 / 项目 / 导出仍为 6 / 6 / 5。Quota 固定 1–5 的决定已写入正式文档，时间单位继续每 tick 60 份。阶段 3b 的编辑器监听、断连暂停 / 重连、人机混合、端口设置与图标摆放尚未执行；未修改窗口控制或显示设置，未运行 `--display`。没有新增需用户决定的范围变更。

请 Claude Code 以 `8ed06c5a339d5726b14ac8a66a694272ac664056` 到本汇报引入提交的真实范围，独立验收 AC3a.1–AC3a.9，重点复核观测 / 世界事件边界、游标、原子批次、错误和状态转换、固定序列化顺序、TCP 关闭 / 部分收发及 CLI 的只读项目边界。本次交付为实现与验证完成后的待验收，阶段 3b 等待验收及用户后续指令。
