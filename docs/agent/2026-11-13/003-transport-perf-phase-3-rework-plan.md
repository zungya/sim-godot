# transport-perf：阶段 3 返工计划

- 任务 ID：transport-perf
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：返工（阶段 3）。AC10、AC11、D9 的解析边界和 README 符合要求；N4 的收尾不可靠（R5），修复后复审
- 依据：
  - [计划](../2026-11-12/001-transport-perf-plan.md)（交接提交 720c87e，用户确认 D1–D9）；
  - [阶段 3 执行汇报](002-transport-perf-phase-3-execution.md)（Codex，sim-front 4d042c5）；
  - [阶段 2 验收单](001-transport-perf-phase-2-review.md)（6886a40）；
  - N4 原文见 [rl-keydoor 阶段 2 验收单](../2026-11-11/006-rl-keydoor-phase-2-review.md)。
- Git 基线：sim-front 6886a4048580f8bc839d335d035eaf49477babf8；sim-rl 2208971018e8930793ea19db746cc7a2eb7558e9
- 审查目标：
  - sim-rl 726930ebbe99d874a4d036b3a9493106edaf4fa6（代码）；
  - sim-front 4d042c5600b0601c8c27f16b21a36507e140d0a4（汇报与索引）。
- 下一接手者：Codex。按本单只修 R5：代码在 sim-rl 以 `[Codex][rework]` 提交，返工汇报与索引在 sim-front 提交

## 审查范围

逐行阅读了 sim-rl 2208971..726930e 的全部 7 个文件：`client.py`、`panel_env.py`、`cli.py`、`tests/test_client.py`、`tests/test_editor_stop.py`、`README.md`、`uv.lock`。另外阅读了 sim-front 4d042c5 的执行汇报与索引。

另做五项独立核对：

1. **默认测试：** sim-rl 默认 pytest。
2. **训练复跑：** 在空闲机器（94% idle）上串行复跑 6 次，与 rl-keydoor 命令和 seed 相同：BatchEnv 1 次、面板 4 套 2 次、面板 1 套 3 次。
3. **结果比对：** 把我的 6 次和 Codex 的 8 次训练，与原始训练逐项比较除计时外的全部指标；6 个检查点逐张量比较。
4. **交叉评估：** 我训练出的 3 个检查点 × 3 条路径各 3 回合。Godot 项目由 CLI 自行生成，不复用执行者的项目。
5. **N4 端到端：** 真实面板（`pysim.gateway --mode external`）接一个假编辑器。假编辑器按 SimulationLink 握手，用 pysim Session 应答；到指定时机写出不带 world 的 ended(editor) 并关闭链路，与 `SimulationSession.stop()` → `link.shutdown(protocol.finish())` 相同。在三种停止时机下运行进程内客户端和真实的 `sim-rl play`，并做一个确定性复现。

## 结论

**返工。**

- **已经达标：**
  - 默认 pytest 44 项通过，测试后没有残留进程；
  - D9 的标准库解析与四项边界检查（完整行、顶层对象、已知 type、error 抛出）、hello 检查和 README 更新都符合要求；
  - AC10、AC11 的复跑结果见下文，均通过。
- **未达标：** N4 要求「给出可读提示并正常收尾」。真实面板上，编辑器结束后客户端收尾会间歇性地以 traceback、退出码 1 结束，见 R5。

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R5 | **编辑器结束后，客户端收尾会以 traceback 退出。**<br>**位置：** sim-rl `src/sim_rl/client.py` 的 `Client.close()` 与 `dispose()`。<br>**机制：** 编辑器结束时写出 ended(editor) 后立即关闭链路，面板随之关闭外部连接（`pysim/gateway/server.py` 中 `_sim_client` 收尾时的 `_close_writer(external)`）。此后连接可能被重置，有两种情况：客户端又写入了数据（停止发生在请求待回复时，客户端的 actions 晚到；或者 close 本身），或者面板关闭时客户端的 close 还没被读取。重置后：<br>① `close()` 排空回复时，`readline` 抛出 `ConnectionResetError [Errno 54]`；<br>② 接着 `dispose()` 里的 `stream.close()` 冲刷未写出的 close 消息，又抛出 `BrokenPipeError [Errno 32]`，并因此跳过了 `socket.close()`。<br>CLI 此时已打印「编辑器已结束」并写好 evaluation.json（含 stopped），但随后以 traceback、退出码 1 结束。<br>**实测：**<br>- 真实 `sim-rl play` 120 次：请求待回复时停止 27/40 失败；回复 start 前停止 0/40；收到动作后停止 0/40（另一轮 4 次中有 1 次失败）。<br>- 进程内 Client + PanelEnv，每种时机 100 次：回复 start 前、请求待回复时、收到动作后停止，分别有 26、62、40 次在 `close()` 抛出。<br>- **确定性复现：** 假服务端发出 ended(editor) 后，在客户端的 close 已到达、但未读取时关闭 socket，内核发出 RST；`close()` 5 次全部抛出。<br>- 现有的 `test_cli_editor_stop_is_readable_and_exits_normally[actions-True]` 连跑 30 次全部通过，覆盖不到这一条件。<br>- 正常 play 不受影响：编辑器在 ended(client) 后同帧关闭链路，40 次都正常退出 0 | **收尾：** 编辑器结束后，连接已被关闭或重置时，Client 的收尾不得抛出，并且总会关闭 socket。play / evaluate 打印提示、写入 stopped、退出 0，没有 traceback。<br>**不放宽：** 回合进行中的意外断开和协议 error 仍按原逻辑报错，不能因此被吞掉。<br>**回归测试：** 默认 pytest 增加不依赖时序的回归，例如上面「带未读数据关闭、引发 RST」的条件，覆盖 Client / PanelEnv 收尾和 CLI 退出码。<br>**验收：** 审查者用 `.godot/review-transport-perf/phase3/` 的探针重跑：<br>- 真实面板三种时机，各 100 次进程内、各 40 次 CLI，全部正常；<br>- 正常 play 40 次仍全部正常；<br>- 确定性复现不再抛出 | Codex | 待修复 |

R5 只涉及收尾路径，不影响训练与评估结果，返工后不需要重跑训练和交叉评估。

## 已核实、不需修改的部分

**AC9 / D9：**

- 默认 pytest 44 passed（5.56 秒），唯一的 warning 是原有的 torch 缺 NumPy 提示；
- 新增解析用例覆盖无效 UTF-8、BOM、缺 LF、尾随内容、非对象、未知或非字符串 type、hello 用布尔冒充整数，以及多字节字符分片和未来服务端字段；
- uv.lock 只同步了 pysim 测试依赖的元数据。

**AC10：** 复跑结果如下。

| 路径 | Codex（秒） | 审查复跑（秒） | 计划门槛 |
| --- | --- | --- | --- |
| BatchEnv ×16 | 45.56 | 45.23 | 结果不变即可（原 45.01 / 46.06） |
| 面板 ×4 | 60.18、59.14、58.41 | 58.76、57.65 | ≤ 61.33（92 秒的 2/3） |
| 面板 ×1 | 60.00、59.33、59.06、57.16 | 59.21、58.19、58.62 | ≤ 59.33（89 秒的 2/3） |

- **结果比对：** 全部 14 次训练与原始训练逐项相同，包括配置、汇总、每次更新的曲线条目和贪心回合的动作序列，计时字段除外；我的 6 个检查点与原始检查点逐张量相同。
- **计时：**
  - 面板 4 套 5 次全部达标，中位数 58.76 秒，提速 1.56 倍。
  - 单套 7 次中 6 次达标，中位数 59.06 秒，提速 1.51 倍。唯一超出的是 Codex 第一次的 60.00 秒，超出 0.67 秒，在前后两批测量都出现过的约 ±1.5 秒波动之内。我的 3 次复跑全部达标，因此判定通过。
- **更正：** 计划的门槛是 2/3（59.33 秒）。我在阶段 3 执行提示里取整写成「59 秒」，比计划更严，执行汇报因此把 59.33 秒那次也算作超出。按计划原文判定。

**AC11：**

- 我的 3 个检查点在 BatchEnv、面板 + pysim、面板 + Godot 上的 27 个回合全部 21 步成功，time=1260，正常终止，没有截断。
- 每个检查点的 pysim 与 Godot 评估 JSON 逐字节相同，BatchEnv 回合与面板回合相同。
- 9 份评估文件与执行者的对应文件逐字节相同。

**非阻塞，记为后续整理项，本次不处理：**

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N10 | **单套面板训练用时贴近门槛。** 中位数比门槛只低约 0.3 秒。剩下的时间主要在训练循环本身：同样的决策数和更新次数，BatchEnv 也要 45 秒。所以传输已不是主要开销，机器负载的正常波动就可能让单次运行超出 | 以后若需要更快，应从训练循环入手（例如批量化策略前向、多进程驱动），不再从传输入手 |

此前的 N1–N9 仍作为后续整理项，本次未处理。

## 验收证据与交接

脚本在 sim-front 的 `.godot/review-transport-perf/phase3/`，产物在 sim-rl 的 `runs/review-transport-perf-phase-3/`，都不入库：

| 核对 | 脚本 | 产物 / 日志 |
| --- | --- | --- |
| 训练复跑 | `train_runs.py` | `0-batch` … `5-panel-1-long`、`timings.json`、`../review-transport-perf-phase-3.log` |
| 指标与检查点比对 | `compare_metrics.py`、`compare_checkpoints.py` | 会话内输出（结论见上） |
| 交叉评估 | `cross_eval.sh` | `eval-*`、`eval-and-probe.log` |
| N4 端到端 | `editor_stop_probe.py`、`editor_stop_cli_trace.py`、`editor_end_probe.py`、`editor_stop_reset_repro.py` | `editor-stop/report.json`、`cli-trace.log`、`cli-per-mode.log`、`normal-end.log` |

- **测试环境：** 测试与探针使用空闲端口和临时 `--config`，子进程保留 HOME 等环境；没有打开浏览器，也没有读写真实面板配置。
- **卫生检查：** 真实 settings.cfg 仍为 38 字节，修改时间未变；`~/.config/sim-front/` 与 sim-front 根 `Godot/` 都不存在；结束后没有残留进程，sim-rl 工作区干净。

**交接：** 由 Codex 只修 R5：

- **sim-rl：** 代码与回归测试以 `[Codex][rework]` 提交；
- **sim-front：** 返工汇报与索引在 sim-front 提交，写明 sim-rl 的提交号；
- **验证：** 完成后运行 sim-rl 的 `uv sync --locked`、`uv run --locked pytest` 和 `git diff --check`。

复审只看 R5 及受影响的收尾路径。两个仓库都没有推送。
