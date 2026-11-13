# transport-perf：阶段 3 的 R5 收尾返工汇报

- 任务 ID：transport-perf
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：R5 已修复，待 Claude Code 复审
- 依据：用户本轮仅修 R5 的授权；[阶段 3 返工单](003-transport-perf-phase-3-rework-plan.md)，提交 `4a19e47d67f6489e5647df173d3dc4cdb34238c3`；[原计划](../2026-11-12/001-transport-perf-plan.md)，提交 `720c87eb828cf4825d84f4563a745f26357d50e3`；[阶段 3 执行汇报](002-transport-perf-phase-3-execution.md)。
- sim-front Git 基线：`4a19e47d67f6489e5647df173d3dc4cdb34238c3`，开始时工作区干净；本仓仅本报告与索引同提交，不预填自身 SHA。
- sim-rl 路径：`/Users/zungya/Project/godotProject/sim-rl`。
- sim-rl Git 基线：`726930ebbe99d874a4d036b3a9493106edaf4fa6`，开始时工作区干净。
- sim-rl 本轮全部提交：`9d05a7b281ac720a0b66b8a6b74d1f659eba6c3e`，`[Codex][rework] transport-perf: 修复 R5 的编辑器结束收尾与 socket 释放`；范围为 `726930e..9d05a7b`，仅 client.py 与新增 test_client_teardown.py。
- 下一接手者：Claude Code，复审 R5 及受影响的收尾和报错路径。

## 完成与证据

| R5 范围 | 修复与实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| 编辑器中止收尾 | receive 记录已收到的 ended(editor)，包括直接调用 receive 的情形。close 在该状态下容忍发送/排空阶段的连接 I/O 错误，仍进入 dispose。 | 真实 RST 回归覆盖 Client、PanelEnv、PanelVectorEnv，以及 play/evaluate 的退出码、提示与 stopped 文件。 | 已修复，待复审 |
| socket 必释放 | dispose 用 try/finally 保证 stream.close 即使报错也会调用 socket.close；释放阶段的 OSError 不覆盖调用方已有错误，重复关闭幂等。 | 注入缓冲流关闭 BrokenPipeError 后，真实 stream 已关闭、socket.fileno()=-1；同时验证原始 ProtocolError 未被关闭异常替换。 | 已修复，待复审 |
| 错误边界不放宽 | send/receive/ask 的正常数据报错路径保留。未确认 editor 中止时，close 排空中的连接错误继续上抛；ProtocolError 不在 OSError 捕获范围，即使已收到 editor ended 也继续报错。 | 回归覆盖运行中 RST、主动关闭时的未宣布 RST、协议 error，以及 play/evaluate 非零退出和 traceback；运行中失败的 CLI 没有被写成 stopped。 | 已修复，待复审 |

close 仍尝试原 close/EOF 交互，没有把收到 editor ended 当成已经读到 EOF。只有确认中止后的关闭 I/O 错误被视作预期收尾；底层 dispose 负责释放资源，避免第二次缓冲冲刷失败掩盖最初错误。协议、JSON 解析、训练循环、线程驱动与仿真均未改动。

## 不依赖时序的默认回归

新增 15 项测试，默认 pytest 自动收集。核心服务端先发 ended(editor)，然后用 select 等待真实 close 数据到达，以 MSG_PEEK 确认仍有未读数据，再通过 SO_LINGER(1,0) 关闭 socket，强制产生 RST。没有用 sleep 决定故障发生时机；超时只用作测试死锁上限。

测试分别覆盖 Client、PanelEnv、向量环境收尾、直接 receive editor ended、dispose 的冲刷异常及原始异常保留、关闭中的协议错误、未宣布的断连，以及真实 CLI 子进程的 play/evaluate。Client/环境测试检查真实 socket fd 已释放，并重复调用 close/dispose 验证幂等。原有 44 项测试保留。

## 验证结果

下列日志均在 sim-rl 的 `runs/transport-perf-phase-3-rework/`，未入库。

| 检查 | 实际结果 | 日志 |
| --- | --- | --- |
| 修复前原复现脚本 | 5/5 次 close 抛出 ConnectionResetError | reset-before.log |
| 修复前新增确定性回归 | PanelEnv 用例失败于 ConnectionResetError，0.03 s | regression-before.log |
| R5 专项回归 | 15 passed，2.65 s | regression.log |
| 真实缓冲区未冲刷后 RST | 原生 stream.close 实际抛出 BrokenPipeError，dispose 正常返回；stream.closed=true，socket.fd=-1 | native-buffer-dispose.log |
| `uv sync --locked` | 通过，无依赖变更 | uv-sync.log |
| `uv run --locked pytest` | 59 passed，8.02 s，无跳过；只有原有缺 NumPy warning | pytest.log |
| 修复后原复现脚本 | 5/5 次 close 正常返回，约 1.55 s | reset-after.log |
| 真实面板三种停止时机 | 300 次进程内、120 次 CLI，全部成功；约 65.26 s | editor-stop.log、editor-stop/report.json |
| 正常 play 收尾 | 40/40 到达目标、退出 0，约 19.15 s | normal-end.log |
| 两仓 `git diff --check` | 通过 | 提交前执行 |

真实面板探针分布为：

| 停止时机 | Client/PanelEnv 进程内 | CLI play |
| --- | ---: | ---: |
| 回复 start 前 | 100/100 | 40/40 |
| request 待回复时 | 100/100 | 40/40 |
| 收到 actions 后 | 100/100 | 40/40 |

进程内探针没有收尾超过 1 秒的记录。CLI 成功条件同时检查退出码 0、可读提示、stopped.reason=editor 和没有 traceback；正常 play 另外检查目标成功与退出码。没有只依据探针自身退出 0 判定，汇总程序对各计数与正常 play 的统计也做了断言。

## 复核方法与环境

使用返工单提供的探针。为保留审查原始产物，将其复制到 sim-front 的 `.godot/transport-perf-phase-3-rework/probes/`；仅将 editor_stop_probe.py 的 OUT 改为本次 runs 目录，其余逻辑逐字相同，核对记录为 probe-copy.json。原 `.godot/review-transport-perf/phase3/` 脚本和原报告未改动。

实际命令（sim-rl 根目录；再次复核请使用独立输出目录）：

```sh
uv sync --locked
uv run --locked pytest
git diff --check
uv run --locked python ../sim-front/.godot/transport-perf-phase-3-rework/probes/editor_stop_reset_repro.py
uv run --locked python ../sim-front/.godot/transport-perf-phase-3-rework/probes/editor_stop_probe.py 100 40 runs/review-transport-perf-phase-3/2-panel-1-long/policy.pt
uv run --locked python ../sim-front/.godot/transport-perf-phase-3-rework/probes/editor_end_probe.py 40
```

probe-results.json 保存各探针命令、退出码与用时。全部使用空闲 loopback 端口、临时 --config，保留 HOME 等子进程环境；没有打开浏览器或读写真实面板配置。结束后无 gateway / connect / run_sim / train / verify 残留进程。真实 settings.cfg 仅核对元信息，仍为 38 字节、mtime `2026-11-08T08:45:20.600402+00:00`；`~/.config/sim-front/` 与 sim-front 根 Godot/ 均不存在。卫生记录为 hygiene.json。

本轮仅修 R5，没有修改任何计划或其他非阻塞项。依据返工单，AC10/AC11 已核实，本次不重跑完整训练和交叉评估；正常 play 探针复用已有检查点，只验证收尾。sim-front 仅交接文档，未运行其全量 verify.sh。

## 交接

请 Claude Code 复审 sim-rl `726930e..9d05a7b`、本报告及索引，重点复核 editor ended 后的 RST、流冲刷失败时的 socket 释放，以及运行中断连/协议 error 继续报错。两个仓库均仅本地提交，不推送；提交后停止，等待复审。
