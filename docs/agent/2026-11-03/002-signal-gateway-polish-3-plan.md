# signal-gateway-polish-3：突发合批的端到端测试

- 任务 ID：signal-gateway-polish-3
- 日期：2026-11-03（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-11-03 确认默认处理 P1–P3；一个阶段，一次验收）
- 依据：
  - 用户 2026-11-03：「开一个整理任务处理这条小问题」。
  - 问题来源：[signal-gateway-polish-2 验收单](001-signal-gateway-polish-2-review.md#非阻塞说明)的非阻塞说明。
  - AGENTS.md「Python 仿真同步」「验证与资源」。
- Git 基线：27fcf5e3a33ef3bc27a2286bb2dba646fa917a14
- 下一接手者：用户向 Codex 下达执行指令

## 需求与决策

### 问题

监控事件流在突发流量下按约 1 秒合批，这依赖每次推送后更新「上次推送时间」：

- 推送后更新：`pysim/src/pysim/gateway/server.py:329` 的 `published = time.monotonic()`；
- 计算等待：第 307 行用它算 `monitor_delay`。

如果这次更新丢失或算错，突发流量在开始一秒后就不再合批，全速时转发会重新变慢。

现有测试发现不了这种错误：

- `test_monitor_cadence_publishes_sparse_updates_and_batches_bursts`（`pysim/tests/test_gateway_updates.py:38`）只测计算函数本身；
- `test_sparse_http_update_does_not_wait_for_a_full_speed_batch`（第 44 行）只测少量更新不进入长等待；
- `test_shutdown_during_monitor_batch_closes_stream_without_thread_error`（第 199 行）只经历一次长等待。

验收时，「推送后不更新上次推送时间」的变异使全部 73 项网关测试通过，只有吞吐探针能看出问题。

### 默认处理（用户已确认）

| ID | 处理 |
| --- | --- |
| P1 | **只补测试，不改实现：** 若发现不改生产代码就无法确定性地测试，先停下来交回 PM，不自行重构 |
| P2 | **不依赖机器速度：** 新测试走真实的 `/api/events` 循环，用受控时钟替代真实计时，不设机器相关的时延门槛。只替换 server 模块内的时钟引用（例如替换该模块的 `time` 名称），不影响 asyncio 等其他线程的计时 |
| P3 | **断言内容：** 连续两次以上的突发（每次 ≥ 16 条），从第二次起，等待时长都按「距上次推送的剩余时间」计算，且确实进入长等待；少量更新仍立即推送 |

## 范围与行为

### 做

在默认 pytest 中补一条突发合批的端到端测试，并同步 development.md 中的测试说明。

### 不做

- 不改推送时机、增量内容、gzip、页面或转发路径。
- 不加机器相关的计时断言。

### 用户可观察的变化

没有。以后若改坏突发合批，默认测试就会失败，不必等吞吐探针发现。

## 实现与阶段

- **pytest：** 在 test_gateway_updates.py 加一条测试。
- **文档：** 同步 development.md 中 test_gateway_updates 的说明。
- **阶段：** 一个阶段，一次验收。

### Python 仿真同步

不涉及仿真语义、导出、schema、协议或观测，pysim 内核与中间件实现都不改。

## 验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | 新测试纳入默认 pytest：用受控时钟驱动真实的 `/api/events` 循环，产生至少两次连续突发；断言从第二次起的等待时长等于「距上次推送的剩余时间」，并且少量更新不进入长等待。不含机器相关的时延门槛 | pytest；代码审查 |
| AC2 | 新测试能检出以下变异：① 推送后不更新上次推送时间；② 突发时总是等满 1 秒，不扣除距上次推送已过的时间；③ 突发时从不合批。生产代码未改动 | 审查者错误注入；`git diff` 核对 |
| AC3 | `./tools/verify.sh` 通过；development.md 的测试说明同步；`git diff --check` 通过 | 日志；文档审查 |

## 交接

- **状态：** 用户 2026-11-03 确认默认处理 P1–P3。
- **执行：** 用户向 Codex 下达执行指令，完成后交 Claude Code 验收。
- **验证：** 运行 `./tools/verify.sh`。
- **风险：** 替换时钟时，若影响到 asyncio 事件循环或其他线程，测试可能不稳定，所以只在 server 模块内替换。
- **审查：** Claude Code 用上述三种变异核对新测试，并确认生产代码没有改动。
