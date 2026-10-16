# sim-interface：阶段 3a 验收

- 任务 ID：sim-interface
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 3a）
- 依据：[计划](005-sim-interface-plan.md)（交接时的提交 8ed06c5）；[Codex 阶段 3a 执行汇报](006-sim-interface-phase-3a-execution.md)
- Git 基线：8ed06c5a339d5726b14ac8a66a694272ac664056
- 审查目标：b788bcf（sim-interface 阶段 3a 执行提交）
- 下一接手者：用户（决定是否下达阶段 3b 执行指令）

## 审查范围

8ed06c5..b788bcf 的 29 个文件：

- core：`simulation_observation.gd`（按角色观测、世界事件与世界状态的投影）、`simulation_protocol.gd`（消息校验、回合、批量请求、游标、错误）、`simulation_server.gd`（127.0.0.1 单客户端 TCP、按行缓冲、UTF-8 校验、部分写入）；Simulation 增加可配置的外部输入控制方式、初始地形快照、世界事件与稳定的失败代码。
- 命令行：`tools/run_sim.gd`；示例客户端 `tools/sim_client_example.py`。
- 文档：新增 `docs/sim_protocol.md`；README、docs/README、architecture、development、scene_format。
- 测试：sim_observation、sim_protocol、sim_runner 三个新套件及两个测试辅助脚本；verify.sh 登记。

逐行阅读新增模块与内核改动，对照计划的协议 v1、D1–D10、P1–P16 与 AC3a.1–AC3a.9。另做一项黑盒核对：只依据 `docs/sim_protocol.md` 和格式文档，用 Python 写客户端与协议参考模型，真实启动命令行运行器跑会话，逐字节比对服务端发出的每条请求和观测回复。

## 结论

通过。AC3a.1–AC3a.9 全部满足。阶段 3b 尚未开始。

| AC | 核对结果 |
| --- | --- |
| AC3a.1 | 观测是只读投影：time、self、visible_cells、seen、actions、events 的内容和顺序与文档一致；只报告视野内的对象，不含自己；地形只报告与初始场景不同的格子，初始就开着的门不算；角色 events 只含 action、enter、exit；observe 使用请求方的游标但不前移。黑盒会话中 observe 的回复与参考模型逐字节一致，随后的请求仍包含这些事件 |
| AC3a.2 | 协议消息、字段顺序与文档一致；同一时刻到期的 formatInput 角色按 Priority 合并为一条请求；elapsed、episode、time 正确；世界事件覆盖全部种类并按执行顺序排列；world_state 两种选择都已覆盖。黑盒共 3,280 条请求，其中 960 条同时含多个角色 |
| AC3a.3 | 黑盒探测得到全部 10 种错误代码：not_started、malformed_json（非法 JSON、重复键、无效 UTF-8）、unknown_type、invalid_message（缺字段、多字段）、unknown_character、invalid_action（not_listed 与 unavailable，附 character / action / reason）、missing_actions、not_waiting、episode_ended、busy（第二个连接收到 busy 后被关闭）。每次出错后重发合法动作，后续请求与参考模型仍逐字节一致，说明错误没有造成部分提交或其他副作用 |
| AC3a.4 | 同一时刻的冲突按动作失败处理，不回复 error：黑盒中出现 364 次 blocked（附 by），另有 out_of_grid 426 次、destination_blocked 4 次、target_missing 2 次，都出现在世界事件和对应角色的观测中 |
| AC3a.5 | end 返回 ended 且保留连接；之后 actions、observe 都得到 episode_ended；reset 开始 episode 2，time 与 elapsed 归零；回合进行中 close 先返回 ended 再断开，运行器以 0 退出 |
| AC3a.6 | 服务端按固定键顺序输出。参考模型用相同的键顺序序列化后与服务端逐字节相等，含中文与带引号的 noticeCli 文字。另有 3 个项目各重跑一次完整会话，服务端消息记录逐字节相同；每个会话的第 2 回合用同一随机种子重放，与第 1 回合一致 |
| AC3a.7 | 运行器按 uid 优先、名称唯一选图，校验后只监听 127.0.0.1，就绪行与文档一致（type、host、port、scene）；各类启动错误以非零码退出（sim_runner）；会话结束后 40 个项目目录中没有任何文件被修改，也没有遗留临时文件 |
| AC3a.8 | `docs/sim_protocol.md` 完整写明连接、时间与游标、全部消息、观测、世界事件与状态、错误代码、命令行和完整交互示例；我的黑盒客户端只依据这份文档编写，所有比对都通过，说明文档足以独立实现客户端；scene_format 写明 Quota 固定 1–5；Python 示例客户端的实际运行记录见执行汇报 |
| AC3a.9 | 三个新套件已登记 verify.sh |

### 黑盒核对：只按协议文档编写客户端

- 场景：`.godot/sim-interface-review/3a/make_projects.gd` 用固定种子生成 40 个磁盘项目，每个一张地图，网格 5–9 格见方。内容包括：
  - 2–4 个角色，Quota、阵营、视野参数随机；第一个必为 formatInput，其余有三成概率是 directInput、patrolNpc 或 Algorithm。
  - camera、detection、物品、墙、绑定 passEvent 的门、草地、jump、timer、eventTrigger，以及带中文和引号文字的 noticeCli。
- 客户端：`.godot/sim-interface-review/3a/client_session.py` 为每个项目启动 `tools/run_sim.gd`，等待就绪行后连接，跑两个回合：每回合 40 次决策，从可用动作中随机选择，第 2 回合 reset 后用同一种子重放。前 6 个项目附加全部错误探测和 observe 查询；偶数项目要求 world_state，奇数项目不要求。
- 参考模型：`.godot/sim-interface-review/3a/protocol_model.py` 依据协议文档、格式文档中的仿真与视野规则编写，不参考内核代码；它由 hello 中的场景和客户端发出的动作，独立算出每条请求和观测回复。
- 结果：40 个会话全部通过，3,212 条请求与观测回复逐字节一致。
  - 世界事件包括 action 6,166 次、event 1,480 次、notice 730 次、eventTrigger 640 次、enter 428 次、exit 406 次、timer 244 次、open 30 次。
  - 观测中出现视野内角色 2,950 次、物品 1,910 次、camera 1,544 次、被摧毁的地形格 2,882 次、打开的门 740 次，携带物品非空 220 次，enter / exit 事件 792 次，不可用动作 8,992 次。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head b788bcf）：67 个套件共 9245 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录只有引擎目录和 workspace_preview_v6。总数与汇报一致。日志在 `.godot/sim-interface-review/3a/full-native.log`。
- 黑盒核对的脚本、40 个项目与全部消息记录在 `.godot/sim-interface-review/3a/`（不纳入 Git）。
- 往返耗时：对同一项目连续 400 次决策，从发出动作到收到下一条请求，中位数 15.6 毫秒、p90 为 16.4 毫秒，约每秒 64 次。
- `git diff --check 8ed06c5..b788bcf` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 命令行运行器每个进程每秒约 64 次决策。原因是收到动作后算出的下一条请求要等下一轮主循环才发出，而每轮固定休眠 5 毫秒。我在 `.godot` 里试了一个实验版本：算出请求后立即发送、空闲时只休眠 1 毫秒，往返中位数降到 6.85 毫秒，约每秒 146 次。大规模训练按计划会改用 Python 实现的仿真（D9），这一点不急；如果以后需要用命令行运行器直接训练，可以按这个方向优化。
