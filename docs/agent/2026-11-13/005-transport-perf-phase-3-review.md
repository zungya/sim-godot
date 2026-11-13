# transport-perf：阶段 3 复审与验收

- 任务 ID：transport-perf
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 3）。R5 关闭，AC9–AC11 通过；transport-perf 三个阶段全部验收，任务完成
- 依据：
  - [计划](../2026-11-12/001-transport-perf-plan.md)（交接提交 720c87e，用户确认 D1–D9）；
  - [阶段 3 执行汇报](002-transport-perf-phase-3-execution.md)（4d042c5）；
  - [阶段 3 返工计划](003-transport-perf-phase-3-rework-plan.md)（4a19e47）；
  - [阶段 3 返工汇报](004-transport-perf-phase-3-rework.md)（Codex，5192478）。
- Git 基线：sim-front 4a19e47d67f6489e5647df173d3dc4cdb34238c3（返工计划提交）；sim-rl 726930ebbe99d874a4d036b3a9493106edaf4fa6
- 审查目标：
  - sim-rl 9d05a7b281ac720a0b66b8a6b74d1f659eba6c3e（代码与回归测试）；
  - sim-front 51924787eb95abdcdec0d197529969a74c9e42b1（返工汇报与索引）。
  - 阶段 3 在 sim-rl 的全部改动为 2208971..9d05a7b。
- 下一接手者：用户。任务已完成，是否推送、何时整理 N1–N10 由用户决定

## 审查范围

逐行阅读了 sim-rl 726930e..9d05a7b 的两个文件：`client.py` 的改动，以及新增的 `tests/test_client_teardown.py`（15 项）。对照阅读了未改动的收尾路径：`panel_env.py` 的 PanelEnv 与 PanelVectorEnv、`cli.py` 的 play / evaluate，以及面板在仿真断开后的处理（`pysim/gateway/server.py`、`hub.py`）。另外阅读了 sim-front 5192478 的返工汇报与索引。

另做六项独立核对：

1. **默认测试：** sim-rl 的 `uv sync --locked`、`uv run --locked pytest` 和 `git diff --check`。
2. **新测试能否发现 R5：** 把新测试放到修复前的代码（726930e）上运行。
3. **确定性复现：** 除了原来的复现，再加一个「close 发出前连接已被重置」的变体，专门触发 dispose 的冲刷失败。新旧代码各运行一遍。
4. **真实面板端到端：** 用原探针的副本，换了新的随机种子。
   - 三种停止时机之外，加了两种必须仍然报错的时机：编辑器崩溃、内核拒绝。
   - 每次收尾后检查 socket 是否释放，并记录收尾时实际遇到的连接错误。
5. **正常 play：** 跑 40 次。
6. **稳定性：** 新测试连跑 30 轮，再 4 路并发加压。

## 结论

**通过。** R5 已修复，阶段 3 的 AC9–AC11 全部通过。transport-perf 三个阶段全部验收，任务完成。

- **收尾：** 编辑器结束后，即使连接已被关闭或重置，Client 收尾也不再抛出，并且总会释放 socket。play / evaluate 打印提示、写入 stopped、退出 0。
- **不放宽：** 回合进行中的断开和协议 error 仍然报错。关闭时排空回复遇到连接错误，只要此前没有收到编辑器结束，照样抛出。
- **回归测试：** 新增的默认测试用真实 socket 制造 RST，不依赖时序。在修复前的代码上，其中 8 项每次都失败。

## 问题与处置

| ID | 修复与复核证据 | 状态 |
| --- | --- | --- |
| R5 | **修复：**<br>① `receive()` 读到 ended(editor) 时记下 `editor_stopped`，直接调用 receive 时也会记下；<br>② `close()` 只在已经记下编辑器结束时，才容忍发送和排空阶段的 OSError，其余情况照旧上抛；ProtocolError 不属于 OSError，任何时候都会上抛；<br>③ `dispose()` 用 try/finally 保证 `stream.close()` 失败时仍会调用 `socket.close()`，并忽略释放阶段的 OSError，不覆盖调用方已有的异常。<br>**面板侧核对：** 仿真断开后，`hub.external_decision` 对外部程序的消息只做 UNFORWARDED，面板自己不会回 error。因此编辑器结束后，客户端收尾只会遇到 EOF 或连接错误；保留 ProtocolError 上抛不会产生新的失败路径。<br>**实测：**<br>- 两种确定性复现在旧代码上 10/10 失败，其中一种还泄漏 fd；新代码 10/10 正常收尾；<br>- 真实面板上，三种停止时机进程内 300/300、CLI 120/120 正常，其中 136 次收尾确实遇到了重置；<br>- 崩溃与拒绝两种时机仍然报错；<br>- 正常 play 40/40。<br>详见下文 | 关闭 |

## 独立实测

**默认测试：**

- `uv sync --locked` 通过；
- `uv run --locked pytest` 59 passed（8.00 秒），即原有 44 项加 R5 回归 15 项。唯一的 warning 是原有的 torch 缺 NumPy 提示，测试后没有残留进程；
- `git diff --check 726930e 9d05a7b` 通过。

**新测试能否发现 R5：** 把 9d05a7b 的 `test_client_teardown.py` 放到 726930e 的代码上，连跑 3 次，结果相同。

- **8 项失败：**
  - Client、PanelEnv、向量环境收尾和直接 receive 共 4 项：都是 `ConnectionResetError [Errno 54]`，向量环境的包在 ExceptionGroup 里；
  - dispose 的 2 项：BrokenPipeError 覆盖了原来的异常，或使 socket 没有关闭；
  - CLI play / evaluate 共 2 项：已写入 stopped，但退出码为 1。
- **7 项通过：** 这些测试检查原有的报错行为，旧代码本来就满足，作用是防止修复放宽报错。包括：
  - 关闭时收到协议 error；
  - 关闭时遇到未宣布的重置；
  - 回合中途被重置；
  - CLI 在运行中遇到故障时非零退出（4 种组合）。

**确定性复现：** 两种变体，新旧代码各跑 5 次。

| 变体 | 726930e | 9d05a7b |
| --- | --- | --- |
| close 未读时被重置（原复现） | 5/5 抛出 ConnectionResetError | 5/5 正常返回，socket 已释放 |
| close 发出前已被重置（新增） | 5/5 在处理 ConnectionResetError 时又抛出 BrokenPipeError，fd 未释放 | 5/5 正常返回，socket 已释放 |

新增变体的做法：
1. 对端发出 ended(editor) 后，立即以 SO_LINGER 0 重置连接；
2. 客户端用 select 等到重置到达后再收尾，close 消息因此只能留在缓冲区。

它用真实缓冲区复现了 R5 的后半段：冲刷失败导致跳过 `socket.close()`。默认测试用注入的假流覆盖同一分支，两者结论一致。

**真实面板端到端：**

- **做法：** 用原探针的副本，随机种子换成 20261113，与首审和 Codex 的运行都不同。每次收尾后检查 `socket.fileno() == -1`，并确认流已关闭。
- **为何可信：** 下表记录了收尾时实际遇到重置的次数。比例与修复前的失败数（26 / 62 / 40）相当，说明探针仍在触发这一竞态。修复后全部正常收尾，最长收尾 0.4 毫秒。
- **CLI 判定：** 同时要求退出 0、有可读提示、`stopped.reason` 为 editor、没有 traceback。

| 停止时机 | 进程内 | 其中收尾遇到重置 | CLI play |
| --- | --- | --- | --- |
| 回复 start 前 | 100/100 | 18 | 40/40 |
| request 待回复时 | 100/100 | 70（含 1 次发送 close 时就 BrokenPipe） | 40/40 |
| 收到 actions 后 | 100/100 | 48 | 40/40 |

**仍然报错：** 新增了两种时机，验证修复没有放宽报错。

- **编辑器崩溃：** 第 k 个 request 之后，编辑器不发 ended(editor) 就直接断开。
  - 进程内 30/30 抛出 ConnectionError（面板随之关闭了连接），没有被当成编辑器结束，socket 已释放；
  - CLI 10/10 退出 1 并打印 traceback，没有编辑器结束提示，也没有写 evaluation.json。
- **内核拒绝：** 第 k 个 actions 换成未知角色，内核回 unknown_character error。
  - 进程内 30/30 抛出 ProtocolError，收尾正常；
  - CLI 10/10 退出 1，traceback 以 ProtocolError 结尾，也没有写 evaluation.json。

**正常 play：** 经仿编辑器宿主运行 40 次，全部到达目标并退出 0。

**稳定性：**

- `test_client_teardown.py` 与 `test_editor_stop.py` 共 21 项，连跑 30 轮全部通过；
- `test_client_teardown.py` 4 路并发各跑 5 轮，20/20 通过。

## 已核实、不需修改的部分

**返工汇报：** 汇报所述的提交范围、测试数和结果与实际相符。Codex 复制的探针只改了输出目录。我原来的探针修改时间都早于 4a19e47，没有被改动。

**阶段 3 验收标准：**

| ID | 结论 |
| --- | --- |
| AC9 | 通过：默认 pytest 59 项通过，含解析、N4 与 R5 用例，测试后没有残留进程 |
| AC10 | 通过：返工计划已核实；R5 只改收尾路径，不影响训练，按返工计划不重跑 |
| AC11 | 通过：同上 |

**索引：** 返工汇报那次提交把任务行里的「阶段 3 执行汇报」链接替换掉了，本次更新索引时补回。

**非阻塞：** 本次没有新增。N1–N10 仍作为后续整理项。

## 验收证据与交接

脚本在 sim-front 的 `.godot/review-transport-perf/phase3-r5/`，产物在 sim-rl 的 `runs/review-transport-perf-phase-3-r5/`，都不入库：

| 核对 | 脚本 | 产物 / 日志 |
| --- | --- | --- |
| 新测试放到旧代码上运行 | 会话内：取 726930e 的源码副本，再放入新测试 | `old-code-teardown-tests.log` |
| 确定性复现 | `editor_stop_reset_repro.py`（旧代码用 PYTHONPATH 指向同一份副本） | `reset-repro.log` |
| 真实面板端到端 | `editor_stop_probe.py 100 40 <检查点> 30 10` | `editor-stop.log`、`editor-stop/report.json` |
| 正常 play | `editor_end_probe.py 40` | `normal-end.log` |
| 稳定性 | 会话内循环 | `teardown-loop.log`、`stress.log` |

- **检查点：** 用的是我在阶段 3 复跑训练得到的 `runs/review-transport-perf-phase-3/2-panel-1-long/policy.pt`。
- **测试环境：** 测试与探针使用空闲端口和临时 `--config`，子进程保留 HOME 等环境；没有打开浏览器，也没有读写真实面板配置。
- **卫生检查：**
  - 真实 settings.cfg 仍为 38 字节，修改时间未变；
  - `~/.config/sim-front/` 与 sim-front 根 `Godot/` 都不存在；
  - 结束后没有残留进程，用户的 Godot 编辑器仍在运行；
  - 两个仓库的工作区都干净。

**交接：** transport-perf 三个阶段全部验收，任务完成。sim-front 没有推送，sim-rl 没有配置远程仓库。是否推送、何时整理 N1–N10，由用户决定。
