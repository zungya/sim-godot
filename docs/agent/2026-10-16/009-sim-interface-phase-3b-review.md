# sim-interface：阶段 3b 验收

- 任务 ID：sim-interface
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 3b；本计划的两个阶段全部完成）
- 依据：[计划](005-sim-interface-plan.md)（交接时的提交 8ed06c5）；[阶段 3a 验收单](007-sim-interface-phase-3a-review.md)；[Codex 阶段 3b 执行汇报](008-sim-interface-phase-3b-execution.md)
- Git 基线：37258d0b8dcb068d5aff144671905b602546c883
- 审查目标：7ff08ca（sim-interface 阶段 3b 执行提交）
- 下一接手者：用户

## 审查范围

37258d0..7ff08ca 的 38 个文件：

- core：SimulationProtocol 增加编辑器模式（内核同时托管 directInput 与 formatInput，只把 formatInput 写入外部请求；断线后按新连接的 start 重发待回复请求；编辑器结束时发送 reason=editor 的 ended）；SimulationServer 增加关闭排空与接受重连；新增 SimulationPreferences 保存本机端口。
- state：SimulationSession 负责编辑器中的混合输入等待、暂停、reset、断线暂停与重连恢复；EditorContext 负责端口设置、启动失败提示、结束后排空服务端。
- UI：Run 菜单的端口设置对话框；「运行」页签的连接状态；新增 CellMarkerLayout，统一同格图标的绘制、预览、点选与移动命中。
- 测试：新增 sim_interface_ui 与 marker_layout，调整 5 个现有套件和 UIFixture；verify.sh 登记。
- 文档：sim_protocol「编辑器宿主」一节、README、architecture、development、scene_format；Python 示例增加 --editor。

逐行阅读协议的编辑器模式、会话状态切换与图标布局，对照计划 P14、P15 与 AC3b.1–AC3b.5。另做两项独立核对：用阶段 3a 写的协议参考模型去比对真实编辑器宿主发出的消息，包括断线重连后的重发；在原生窗口截图并点击，检查同格图标的摆放与命中。

## 结论

通过。AC3b.1–AC3b.5 全部满足。sim-interface 计划的两个阶段都已验收，任务完成。

| AC | 核对结果 |
| --- | --- |
| AC3b.1 | 场景中有 formatInput 角色时，运行开始即在 127.0.0.1 上监听，端口取自 Run 菜单的设置（默认 5577，严格要求 1–65535 的整数，保存在本机 `user://simulation.cfg`，运行期间不能修改）；端口被占用时拒绝运行并说明原因；没有 formatInput 角色时不监听。「运行」页签显示端口与连接状态。编辑器宿主发出的 hello 与请求格式和命令行一致（见下方黑盒核对） |
| AC3b.2 | directInput 与 formatInput 同一时刻到期时，界面逐个请求本地输入，外部按 Priority 合并为一条请求；任一方未提交时时间冻结，全部提交后才按每秒 4 tick 推进；连接建立并 start 之前时间也冻结 |
| AC3b.3 | 外部 end 与 close 都结束编辑器运行并断开（end 后同一批收到的 reset 不会重新开始）；reset 重建初始世界、解除暂停；编辑器中点结束、切换地图、关闭项目时先发 reason=editor 的 ended，再排空后断开。意外断开时运行暂停并提示；新连接 start 后收到原样重发的待回复请求，world.state 按新选项增减，不消耗游标；因断线自动暂停的运行在 start 后继续 |
| AC3b.4 | CellMarkerLayout 按「角色、camera、物品、jump 标记」和文档顺序分配格内位置：两个占左上和右下，三、四个依次占左上、右下、右上、左下，超过四个时第四个位置显示剩余数量；只有一个时居中、尺寸不变；绘制顺序让角色在最上层；点选与 jump 端点拖动按小图标的命中区域判断；编辑、运行和放置预览共用 |
| AC3b.5 | 协议文档新增「编辑器宿主」一节，写明监听条件、端口设置、混合输入、暂停、结束、断线与重连；README 与开发文档同步；两个新套件已登记 |

### 黑盒核对：编辑器宿主

- 宿主：`.godot/sim-interface-review/3b/editor_host.gd` 启动真实的编辑器工作区，打开阶段 3a 审查时生成的磁盘项目，用系统分配的端口开始运行。轮到 directInput 角色时，通过编辑器自己的提交动作选 wait，使其效果等同于命令行中非外部角色的自动等待，从而可以直接复用阶段 3a 的协议参考模型。
- 客户端：`.godot/sim-interface-review/3b/editor_session.py` 对 4 个项目各跑两个回合，每回合 24 次决策。流程如下：
  1. 第 1 回合第 10 次请求待回复时，直接断开连接后重连，并在 start 时切换 world_state 选项。
  2. 检查重连后的 hello 与原来逐字节相同，重发的请求与原请求一致（world.state 按新选项增减）；之后的请求按新选项继续比对。
  3. reset 进入第 2 回合；第 2 回合结束时发 end，检查 ended 内容、编辑器主动断开，以及编辑器中的运行确实结束。
- 结果：4 个会话全部通过，204 条消息与参考模型逐字节一致。

### 图标摆放核对

原生截图 `.godot/sim-interface-review/3b/markers.png`，布局数据与点击结果：

| 格内内容 | 摆放 | 点击 |
| --- | --- | --- |
| 角色 + 物品 | 角色左上、物品右下 | 点右下选中物品，点左上选中角色 |
| 角色 + camera + 物品 | 角色左上、camera 右下、物品右上 | 点右上选中物品，点右下选中 camera |
| 同一个 jump 的 S 与 E | S 左上、E 右下 | — |
| 五个物品 | 三个物品分占左上、右下、右上，左下显示「+2」 | — |
| 单个物品 | 居中，半径保持 16 像素 | — |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 7ff08ca）：71 个套件共 9448 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录只有引擎目录和 workspace_preview_v6。总数与汇报一致。日志在 `.godot/sim-interface-review/3b/full-native.log`。
- 编辑器宿主探针、客户端脚本、图标探针与截图在 `.godot/sim-interface-review/3b/`（不纳入 Git）。
- `git diff --check 37258d0..7ff08ca` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 阶段 3a 验收单提到的命令行运行器吞吐（每个进程每秒约 64 次决策）本阶段没有改动，仍按原说明作为以后的优化方向。
