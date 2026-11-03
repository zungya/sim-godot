# signal-gateway-polish-3：验收

- 任务 ID：signal-gateway-polish-3
- 日期：2026-11-03（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过，任务完成
- 依据：[计划](002-signal-gateway-polish-3-plan.md)（交接提交 b4f440c，用户确认 P1–P3）的 AC1–AC3；[Codex 执行汇报](003-signal-gateway-polish-3-execution.md)
- Git 基线：b4f440c7326a72ff42f1b669bbc9a0acca6397c4
- 审查目标：7c13619723af57d0d66ec9b38eccf88da3a34e55（signal-gateway-polish-3 执行提交）
- 下一接手者：用户（任务完成）

## 审查范围

b4f440c..7c13619 的 4 个文件：执行汇报、交接索引、`docs/development.md`、`pysim/tests/test_gateway_updates.py`。

`pysim/src`、`editor`、`tools`、`tests` 下差异为 0 行，生产代码没有改动。

逐行阅读新测试 `test_http_bursts_batch_from_each_previous_publication`，对照 P1–P3 与 AC1–AC3。另做四项独立核对：

1. **错误注入：** 在源码副本中注入计划列出的三种错误，只跑这条新测试，并查看失败时的断言值。
2. **稳定性：** 空闲时重复运行 40 次，4 个满载 CPU 进程干扰下再跑 15 次。
3. 重跑 `./tools/verify.sh`。
4. 文档链接与 `git diff --check`。

## 结论

通过。AC1–AC3 全部满足。

| AC | 核对结果 |
| --- | --- |
| AC1 | 满足。测试只替换 server 模块里的 `time` 引用，换成受控时钟，不碰共享的 time 模块、asyncio 事件循环和其他线程。时钟只在推送线程自己的等待里前进；主线程每轮都等推送完成才进入下一轮，没有竞态。测试在真实的 `/api/events` 循环里连续发三批突发（16、32、24 条），每批开始时距上次推送分别已过 0.25、0.5、0.375 秒，断言长等待正好是 0.75、0.5、0.625 秒；随后 2 条少量更新只经过 0.1 秒的短聚合。每轮还核对游标与记录序号。没有机器相关的时延门槛，5 秒超时只防止卡死 |
| AC2 | 满足。三种变异都由这条新测试检出，失败在等待时长的断言上：① 推送后不更新时间——第二轮（32 条）得到 `[0.1]`，缺少 0.5 秒的长等待；② 突发时总是等满 1 秒——第一轮得到 `[0.1, 1]`，而不是 0.75 秒；③ 突发时从不合批——第一轮得到 `[0.1]`。未变异时同一测试 0.52 秒通过。生产代码差异为 0 行 |
| AC3 | 满足。`./tools/verify.sh` 全部通过；development.md 已写明这条测试的做法；`git diff --check` 通过 |

## 验收证据

- **默认验证：** `./tools/verify.sh`（Godot 4.7.2，head 7c13619）。61 个 Godot headless 套件共 9,157 项检查通过；pytest 671 项通过（324.5 秒）。与汇报一致。
- **本次默认对拍：**
  - 内核：120 个随机、35 个定点会话，310 回合、13,970 条消息全部一致。
  - 网关：两种来源各 20 个随机、35 个定点会话，各 110 回合、4,150 条消息全部一致。
- **稳定性：** 空闲时 40/40 通过；满载干扰下 15/15 通过。用来制造负载的进程已清理。
- **其他：** 变更 Markdown 的 144 处本地链接有效。
- **脚本与日志：** 在 `.godot/signal-gateway-polish-3-review/`，不纳入 Git。

## 非阻塞说明

无。

## 交接

signal-gateway-polish-3 验收通过，任务完成。signal-gateway 系列（signal-gateway 与三轮整理）审查中记下的非阻塞问题，均已处理，或经用户决定关闭：事件流字节按压缩后计，见 [signal-gateway-polish 阶段 2 验收单](../2026-10-30/004-signal-gateway-polish-phase-2-review.md)。
