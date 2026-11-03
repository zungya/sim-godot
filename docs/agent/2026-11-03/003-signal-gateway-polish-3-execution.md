# signal-gateway-polish-3：突发合批端到端测试执行汇报

- 任务 ID：signal-gateway-polish-3
- 日期：2026-11-03（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现与验证完成，待 Claude Code 独立验收
- 依据：用户指令执行[计划](002-signal-gateway-polish-3-plan.md)；计划交接提交 b4f440c7326a72ff42f1b669bbc9a0acca6397c4，承接[前序验收的非阻塞说明](001-signal-gateway-polish-2-review.md#非阻塞说明)。
- Git 基线：b4f440c7326a72ff42f1b669bbc9a0acca6397c4（计划中的实现基线为 27fcf5e3a33ef3bc27a2286bb2dba646fa917a14，二者之间只有本任务计划与索引）。
- 审查目标：代码、文档与本汇报同提交；实际 head 由本文件的引入提交解析，真实审查范围为上述基线到该提交。
- 下一接手者：Claude Code，独立验收 AC1–AC3。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | 默认收集的 `test_gateway_updates.py` 新增 `test_http_bursts_batch_from_each_previous_publication`。真实 Host、Journal、HTTP `/api/events` 与 EventStream 连续处理三轮突发，再处理一轮少量更新 | 三轮分别发布 16 / 32 / 24 条，距上次推送已过 0.25 / 0.5 / 0.375 秒，长等待分别为 0.75 / 0.5 / 0.625 秒；随后 2 条更新只调用 0.1 秒短聚合等待。每轮核对完整游标和记录序号 | 已完成，待独立验收 |
| AC2 | 生产代码完全未改；三种变异均只在 `.godot/` 内独立副本中注入，并只运行本次新增测试 | 不更新推送时间：第二轮得到 `[0.1]`，缺少 0.5 秒长等待；每次等满 1 秒：首轮得到 `[0.1, 1]`；从不合批：首轮得到 `[0.1]`。均失败在等待列表的数值断言，非超时或导入错误 | 已完成，待独立验收 |
| AC3 | development.md 同步测试方式；完整默认验证、差异及文档链接检查通过 | 61 个 Godot headless 套件、9,157 项检查；671 项 Python 测试（335.26 秒）；真实内核及两种网关来源对拍字节一致；144 处本地文档链接有效，`git diff --check` 通过 | 已完成，待独立验收 |

## 测试方法与范围

- 只将 `pysim.gateway.server.time` 替换为包含 `monotonic` / `sleep` 的测试对象，没有修改共享 `time` 模块，也没有替换 `monitor_delay`、Journal、事件循环或 HTTP 处理函数。
- 受控时钟从 100 秒开始，只在模拟等待时前进。短聚合等待用事件握手阻塞，主线程将整批记录写入并 `flush` 后释放；通过虚拟空闲时间构造不同的剩余等待。时钟在推送编码和 flush 期间不前进，下一轮不会与上轮更新时间产生竞态。
- 5 秒事件 / socket 超时只用于避免测试卡住；验收断言针对传给等待函数的虚拟秒数，不测真实耗时。启动后的 ready 记录先 flush，确保初始游标固定在新批次之前。
- 没有生产代码、页面、增量、gzip、转发路径、仿真语义、导出、schema、协议或 RL 输入变更。版本保持节点 / 项目 / 导出 / 协议 9 / 9 / 8 / 5，记录格式仍为 `sim-gateway-record/1`；未触发 P1 的交回条件。

## 验证与偏差

- 局部测试：`uv run --project pysim --locked pytest pysim/tests/test_gateway_updates.py -q`，11 项通过（3.60 秒）。之后增加 ready 记录的启动同步，由完整验证覆盖最终版本。
- 变异验证：`uv run --project pysim --locked python .godot/signal-gateway-polish-3/check_mutations.py`，三种均被新增测试检出。脚本预先检查加载的 server 确实来自对应副本，生产工作区未作错误注入。
- 完整验证：`./tools/verify.sh`，退出 0，61 个 Godot headless 套件、9,157 项检查及 671 项 Python 测试全部通过（Python 335.26 秒），包含最终版本的新增测试。
- 真实对拍：内核 120 个随机 + 35 个定点会话，310 回合、13,970 条消息；网关 Godot / Python 来源各 20 个随机 + 35 个定点会话，各 110 回合、4,150 条消息。全部完整且字节一致。
- 差异核对：生产代码目录无差异；`git diff --check` 通过；变更 Markdown 的 144 处本地链接与锚点有效。
- 未运行 native / display / torch 或浏览器吞吐探针：本任务仅补测试及说明，计划要求默认验证，没有相应界面、渲染或仿真输入改动。
- 范围无偏差，没有未完成项。日志与变异副本位于 `.godot/signal-gateway-polish-3/`，不纳入 Git：`full.log`、`verification-summary.json`、`kernel-parity.json`、`gateway-parity.json`、`mutations.log`、`mutations/summary.json` 及各变异的 `pytest.log`。

## 交接

本次仅提交 `pysim/tests/test_gateway_updates.py`、`docs/development.md`、代理索引与本汇报。请 Claude Code 以实际提交为目标审查 AC1–AC3，独立注入三种变异，并核对生产代码保持不变；本汇报不替代独立验收。
