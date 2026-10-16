# sim-interface：阶段 3b 执行汇报

- 任务 ID：sim-interface
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 3b 已实现并完成验证，待 Claude Code 验收
- 依据：用户授权执行[sim-interface 计划](005-sim-interface-plan.md)阶段 3b，计划交接提交 `8ed06c5a339d5726b14ac8a66a694272ac664056`；承接[阶段 3a 验收](007-sim-interface-phase-3a-review.md)及[执行汇报](006-sim-interface-phase-3a-execution.md)
- Git 基线：`37258d0b8dcb068d5aff144671905b602546c883`（阶段 3a 验收提交；3a 实现为 `b788bcf674d4fcc778462a4c9d672b5806f57f79`）
- 审查目标：代码、测试、正式文档、本汇报和索引同一提交；实际 head 由本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC3b.1 | 有 formatInput 时 Run 启动 loopback TCP；Run 菜单静态端口对话框默认 5577，严格接受 1–65535 整数，保存到本机配置；运行页签显示端口 / 连接 / 待决策角色。无外部角色时保持原运行方式，端口占用拒绝启动 | sim_interface_ui 用真实菜单、表单和 TCP 客户端验证默认值、非法拒绝、跨 context 恢复、运行时设置锁、端口占用、hello / request 与协议一致；手工 lsof 确认 EditorContext 宿主只监听 127.0.0.1 | 已完成 |
| AC3b.2 | 同一内核同时等待 directInput 与 formatInput；本地逐个输入，外部按 Priority 合并批次，任一方未答时冻结；双方提交后按每秒 4 tick 推进 | 真实按钮与客户端覆盖本地先提交、外部先提交、缺失批次拒绝、两次共享时间线、暂停输入拒绝；纯外部角色两 tick 用约半秒完成。既有 simulation / simulation_ui 继续覆盖普通运行与节奏 | 已完成 |
| AC3b.3 | 外部 end / close 结束编辑器运行并断开；reset 从初始世界开始新回合并解除暂停；编辑器结束 / 切地图 / 关闭项目先发 ended。断线暂停并提示，重连 start 续跑 | 覆盖暂停时 observe / reset、end 后同包 reset 不重启、外部 close、真实结束按钮、地图页签切换、项目关闭、端口释放。分别在待回复请求、外部已提交而本地未答、动作执行途中断线重连；检查相同请求重发、内核身份、已提交意图、episode / elapsed / 事件游标保留；模型 / 历史 / 保存点 / 文件指纹不变 | 已完成 |
| AC3b.4 | 新 CellMarkerLayout 共用编辑、运行、放置和移动预览的分格布局与命中区域；按角色 / camera / 物品 / jump、同类型文档顺序分角，角色在最上层；溢出显示余数；同格 S / E 分别命中与拖动 | marker_layout 覆盖一至六个图标、四角顺序、+2 / +3、单个尺寸不变、每种图标真实点选与自身高亮、native 角色 / camera / 物品及空格中心像素、放置 / 移动预览不改模型、运行拾取重排和结束恢复。现有 object / camera / character / jump 套件通过 | 已完成 |
| AC3b.5 | README、协议、architecture、development、scene_format 补充编辑器接入与图标规则；Python 示例增加 --editor；新增套件登记 headless / native | 完整 `./tools/verify.sh --native`：71 套件、9448 检查、0 失败，资源导入成功；本地 Markdown 链接与 git diff --check 通过；Python 示例两种宿主实跑成功 | 已完成 |

## 实现与边界

- [SimulationProtocol](../../../editor/core/sim/simulation_protocol.gd) 在编辑器模式让内核同时托管两种输入，只将 formatInput 写入外部请求；request_due 由编辑器按节奏驱动，CLI 的 advance 仍不限速。重连缓存待答请求，不重复推进世界 / 角色事件游标；已经接受的外部意图不再请求。默认构造仍保持 3a 的命令行回合语义。
- [SimulationSession](../../../editor/state/simulation_session.gd) 持有网络和编辑器运行生命周期；reset 后通过统一 kernel 属性提供新世界。暂停时外部 actions 使用已有 not_waiting 错误并说明暂停原因，保留请求，继续后可重发；没有新增协议字段、代码或版本。
- [SimulationServer](../../../editor/core/sim/simulation_server.gd) 的 shutdown 先关闭监听，再排空 ended 队列后断开；[EditorContext](../../../editor/state/editor_context.gd) 清除运行会话后继续轮询待关闭服务端。断线通知排在状态刷新之后，状态栏保留原因，Output 也记录提示。
- [SimulationPreferences](../../../editor/core/sim/simulation_preferences.gd) 负责本机设置 IO，路径为 user://simulation.cfg；[端口对话框](../../../editor/ui/workspace/simulation_port_dialog.tscn) 静态组装，经 EditorActions 分派，不写项目。测试使用临时配置路径。
- [CellMarkerLayout](../../../editor/ui/canvas/cell_marker_layout.gd) 产生中心、尺寸、命中区域与选择高亮；MapScene 合并预览并保留文档顺序，SelectTool / 多端点 CellMoveTool 使用同一布局。数量标记不代表单个对象，未显示的对象从树选择，此细节已写入正式文档。布局不增加模型属性或持久化数据。
- 原先验证 formatInput 自动 wait 的编辑器测试改用 algorithm；core 的默认控制方式测试仍保留，外部输入另由新套件验证。旧同格点击与 jump E 拖动测试改为点击对应小图标，断言仍检查真实选择与事务。

## 验证

最终完整命令：

```sh
./tools/verify.sh --native
```

Godot **4.7.2**，**44 个 headless、27 个 native 套件，共 9448 检查、0 失败**；资源导入成功，所有逐套件日志没有 SCRIPT ERROR / ERROR。聚合日志为 `.godot/sim-interface-3b/full-native.log`，逐套件日志保存到 `.godot/sim-interface-3b/verification-final/`，汇总为 `.godot/sim-interface-3b/verification-summary.json`。

新增 sim_interface_ui：headless / native 各 **49** 项；marker_layout：headless **23** 项、native **27** 项。受影响的既有 simulation **189** 项、sim_protocol **73** 项、sim_runner **30** 项，以及所有既有 UI / native 套件通过。局部回归命令及日志：

```sh
./tools/verify.sh --native sim_interface_ui marker_layout character
./tools/verify.sh --native sim_interface_ui
```

开发期首轮发现旧测试仍点击同格中心、断线提示被同帧刷新覆盖，以及测试客户端未 poll 就检查断开状态，已分别改用精确图标输入、调整通知顺序、补客户端 poll；额外修正编辑器 end 后同一收包内 reset 可再次启动的问题。首轮失败日志为 `.godot/sim-interface-3b/native-first.log`，局部修复后通过的外部接入日志为 `interface-second.log`；最终全量一次通过。

`git diff --check` 与本次修改 Markdown 的本地链接检查通过；新增 `.gd.uid` 由资源导入生成并随提交交付。未改窗口控制 / 显示设置，未运行 --display。自动测试使用 GDScript TCP 客户端和 UIFixture 的公开 API / 真实输入，临时项目由夹具清理，没有输出截图或写仓库 fixture。

### Python 示例实跑

[Python 示例](../../../tools/sim_client_example.py) 仍仅使用标准库；默认 CLI 流程保留两个回合的 end / reset / close，新增 --editor 在首回合 end 后等待断开，避免向已结束的编辑器会话发送 reset。

用 `.godot/sim-interface-3b/manual_editor.gd` 启动真实 EditorContext（headless，无控件），创建一名 formatInput、Quota=5、仅 wait 的有效场景，监听系统分配端口，再运行：

```sh
python3 tools/sim_client_example.py --editor --port <实际端口> --steps 4 --seed 7
```

实际输出：

```text
connected: Interface, controlled=character
episode 1: 4 decisions, tick 4/5, reason=client
closed
```

客户端与宿主退出码均为 0；宿主确认运行已结束、初始 SceneExport 结果与历史状态未变。lsof 只显示 127.0.0.1 监听。证据为 `.godot/sim-interface-3b/manual-editor-{client,host,listen}.log`。

另从阶段 3a 的手工有效项目启动未修改的 CLI 运行器，使用默认 Python 流程、steps=4、seed=7；两个回合均在 tick 3/5 以 reason=client 结束，之后 closed，双方退出码 0，项目全部文件内容指纹不变。证据为同目录 `manual-cli-{client,host}.log`。Python 语法检查通过，pycache 放在同目录内，不进入 verify。

## 范围与交接

阶段 3b 已按计划实现，交付状态为待独立验收。协议仍为 v1，节点 / 项目 / 导出仍为 6 / 6 / 5。阶段 3a 验收的非阻塞 CLI 吞吐建议继续保留为后续：本次没有优化 CLI 主循环，也没有开展 Python 仿真环境、patrolNpc / algorithm、奖励或胜负逻辑。没有新增需用户决定的范围变更。

请 Claude Code 以 `37258d0b8dcb068d5aff144671905b602546c883` 到本汇报引入提交的真实范围，独立验收 AC3b.1–AC3b.5，重点复核混合输入等待、暂停 / reset、断线三种位置的意图与游标保留、结束通知排空，以及图标分角绘制 / 精确命中 / 预览和运行重排。计划和前序交接文件未修改。
