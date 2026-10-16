# run-polish：验收

- 任务 ID：run-polish
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：[计划](010-run-polish-plan.md)（交接时的提交 c3710b5）；[Codex 执行汇报](011-run-polish-execution.md)
- Git 基线：c3710b5e3df34bbf42d301eda5a116dd4a755195
- 审查目标：c68fbf1（run-polish 执行提交）
- 下一接手者：用户

## 审查范围

c3710b5..c68fbf1 的 16 个文件：

- EditorContext.start_simulation 只对当前地图应用草稿。
- SimulationServer.send 立即尝试发送，poll 返回本轮是否收到数据或新连接；run_sim.gd 只在没有收到数据且输出队列已排空时休眠 1 毫秒。
- MapScene 的人形朝向三角：长度为图标半径的 0.7 倍、宽度 0.9 倍，带深色描边，画在选中圆环之后，尺寸受格宽限制。
- 测试：新增 character_indicator，修改 character、sim_protocol、simulation_ui；verify.sh 登记。
- 文档：README、scene_format、architecture、development。

逐行阅读差异并对照 D1、P1–P5 与 AC1–AC4。另做四项独立核对：草稿范围探针；用改动前的版本建临时工作树，与改动后交替测量往返耗时；重跑阶段 3a 的 40 个黑盒会话；默认缩放下截图核对朝向指示。

## 结论

通过。AC1–AC4 全部满足。

| AC | 核对结果 |
| --- | --- |
| AC1 | 探针 `.godot/run-polish-review/probe_drafts.gd`：地图 B 有一份格式错误的草稿时，在地图 A 点运行可以正常开始，A 的合法草稿已应用（运行中的角色名为草稿中的新名字）；B 的草稿在运行前后都保留，文本与修改标记不变；A 自己的草稿有错时仍拒绝运行，并提示「无法运行：对象键必须使用双引号」 |
| AC2 | 同一项目、同一客户端、同一随机动作序列，改动前后交替各测两轮，每轮 400 次决策：改动前往返中位数 13.79 / 13.86 毫秒，改动后 6.86 / 6.86 毫秒，平均快 2.01 倍，中位数缩短 50.4%，达到「至少缩短一半」的目标；两个版本的消息记录哈希相同。空闲采样：等待连接时占单核 1.0%，等待动作时 1.5%，没有空转 |
| AC3 | 截图 `.godot/run-polish-review/indicator_default_*.png`（格子在屏幕上 16.8 像素）：单独一格的角色四个方向的三角都带深色描边，不选中也能看清朝向；选中时三角画在粉色高亮圈之上，没有被遮挡；三角不超出所在格子。同格时角色缩小，三角随之等比缩小，与计划一致 |
| AC4 | 文档写明运行只应用当前地图的草稿、运行器的收发方式与朝向指示的画法；新套件已登记 |

### 协议回归

重跑阶段 3a 验收时写的黑盒客户端（`.godot/sim-interface-review/3a/client_session.py`）：40 个项目全部通过，3,212 条消息与参考模型逐字节一致，3 次重跑记录相同。另外，这 40 份消息记录与阶段 3a 验收时录下的逐字节相同，说明这次改动没有改变任何协议输出。整轮会话耗时从 69 秒降到 39 秒。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head c68fbf1）：73 个套件共 9481 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录只有引擎目录和 workspace_preview_v6。总数与汇报一致。日志在 `.godot/run-polish-review/full-native.log`。
- 探针、截图与测量脚本在 `.godot/run-polish-review/` 和 `.godot/sim-interface-review/3a/`（不纳入 Git）；改动前版本的临时工作树已删除。
- `git diff --check c3710b5..c68fbf1` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 改动后剩下的约 6.9 毫秒往返，来自 Godot 主循环两次 `_process` 之间的固有开销，不是协议代码本身。我在 `.godot` 里试了一个版本：每次 `_process` 内部连续轮询，空闲时只休眠 0.1 毫秒，往返中位数降到 0.36 毫秒（约每秒 2,800 次），消息记录不变。如果以后要直接用命令行运行器做大规模训练，这是更大的提升空间；空闲 CPU 需要另行测量。
2. 输出队列没有排空时运行器不会休眠。如果客户端连接后长时间不读数据，并且待发数据超过系统的发送缓冲区（只有很大的场景才可能），运行器会空转。现在的场景都远小于这个量级，所以暂不处理。
