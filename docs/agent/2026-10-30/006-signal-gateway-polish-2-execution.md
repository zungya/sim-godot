# signal-gateway-polish-2：U1–U3 执行汇报

- 任务 ID：signal-gateway-polish-2
- 日期：2026-10-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：U1–U3 实现与验证完成，待 Claude Code 独立验收
- 依据：用户授权执行[计划](005-signal-gateway-polish-2-plan.md)（交接提交 `58d5d4a42866f73ae826616170bb7ccabd2b89cf`）的 U1–U3、D1=A、P1–P3；承接[上一任务阶段 2 验收单](004-signal-gateway-polish-phase-2-review.md)（`258a7be`）。
- Git 基线：`58d5d4a42866f73ae826616170bb7ccabd2b89cf`，即包含计划的执行起点；计划自身的代码基线为 `258a7beaec27d8d155cf1fafb72160e68577b47a`。
- 审查目标：实现、测试、正式文档与本汇报同提交，真实范围为上述执行基线至本汇报引入提交，由该提交解析 head。
- 范围：一个阶段完成 U1–U3、AC1–AC4。节点 / 项目 / 导出 / 协议保持 9 / 9 / 8 / 5，记录格式保持 sim-gateway-record / 1；仿真内核、schema、观测与 RL 输入不变。
- 下一接手者：Claude Code（一次独立验收）。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 / U1 | 先聚合 100 ms，再按新增发布记录数区分流量：不足 16 条直接推送，达到突发门槛则等待到上次发布后约 1 秒。Journal.wait 返回当前发布游标供廉价计数，monitor_delay 计算剩余等待。增量内容、gzip、完整状态、页面合并与转发路径均保持 | 60 次、每 250 ms 一次动作，收到回复到页面游标到达记录的 p90 为 121.91 ms，最大 128.48 ms；三次全速比值为 1.0749 / 1.0875 / 1.0880，记录追平均为 0.37 秒；两种窗口各 25 个会话比较全一致 | 已完成，待验收 |
| AC2 / U2 | set_signal_fields 用 overwrite=true 合并该组同步结果，仅覆盖对应 payload 键。测试在事务候选加入 other 键，检查字段改名后旧动作值保留、其他组完整、文档身份和历史不变；候选不提交，不增加登记类型或放宽完整校验 | signal_gateway 50 项、signal_gateway_ui 36 项通过；旧版整 payload 替换变异被新增断言检出，没有脚本错误 | 已完成，待验收 |
| AC3 / U3 | 新测试用真实 SO_LINGER RST，在客户端持续上传时关闭 Godot 端。读端检测到重置后等待写端故障信号，确保向 Godot 写失败先完成；断言实际发生写失败，最终为 warning「意外断开 · Godot 后端断开」，没有 io_error | 正常用例通过；「写端连接错误直接抛出」「写失败归因改为读端」两种独立源码副本变异均由目标归因断言检出 | 已完成，待验收 |
| AC4 | python_sim、development 同步推送时机与测试说明；新增 pytest 自动纳入默认收集，不新增 Godot 套件 | 完整默认验证通过：61 个 Godot 套件 / 9,157 项检查，670 项 Python 测试；内核 / 网关对拍一致，156 处本地链接及 git diff --check 通过 | 已完成，待验收 |

## U1 测量方法与结果

- 日志与脚本均在 `.godot/signal-gateway-polish-2/`；汇总 `evidence-summary.json`。
- 延迟探针 `latency_probe.mjs` 启动真实 Chrome 和当前 Gateway，以固定时间表每 250 ms 发一次动作，共 60 次，不等待页面刷新后才发下一次。每次以客户端收到回复的单调时钟为起点，用 episode / time 匹配页面中的对应记录，并等待 live.cursor 到达其 seq；测量包含页面合并与渲染。p90 按排序后第 54 个样本计算。场景沿用验收的 p42，60 次 wait 都保持同一回合、无额外 reset。日志 `latency-final.log`，逐条数据 `merge-run/latency.json`。
- 吞吐复用上一任务验收的原 `throughput_probe.py`，只将输出目录改到本任务，并保持原场景绝对路径；随机种子 3、world_state=true、3,000 次交互与测量步骤不变。计时期间没有运行验证或其他探针。SSE 内容及 gzip 不改，本任务不重新定义上一任务的字节验收口径。

| 样本 | 无面板（秒） | Chrome（秒） | Chrome / 无面板 | 记录追平（秒） |
| --- | --- | --- | --- | --- |
| 1 | 3.74 | 4.02 | 1.0749 | 0.37 |
| 2 | 3.77 | 4.10 | 1.0875 | 0.37 |
| 3 | 3.75 | 4.08 | 1.0880 | 0.37 |

- 对应 `throughput-final-1/2/3.json`。三次均满足比值 ≤1.1、记录追平 ≤1 秒。
- 浏览器一致性复用验收的 `live_merge_probe.mjs` 与 `gateway_host.py`，仅调整产物目录；窗口 2,000 条和 150 条分别跑 25 个随机会话。对应窗口尾部记录、会话内容与顺序、status 全部一致，compared=25 / mismatches=0；日志 `merge-final-2000.log`、`merge-final-150.log`。页面 JS 没有改动。

## 测试与错误注入

- Godot 局部：`./tools/verify.sh signal_gateway signal_gateway_ui`，50 / 36 项通过（`godot-local.log`）。原有增删 / 改名 / 排序 / 默认值 / 撤销与 Script 拒绝断言保留。
- pytest 局部：U3 新用例加 test_gateway_updates 共 11 项通过，3.32 秒（`python-local-fixed.log`）；完整默认验证另覆盖全部既有套件。
- U1 默认测试检查稀疏 / 突发 / 空闲的等待决策，并通过真实 HTTP 事件流捕获请求的等待时长，证明稀疏更新不进入长等待；没有用紧的机器相关计时门槛替代真实浏览器探针。既有合批期间关闭测试改为填入突发记录，并在实际长等待处暂停，原关闭语义不变。
- U2 在当前工作区短暂注入旧的整 payload 替换，运行 signal_gateway 后在 finally 恢复自己的修改。新候选断言明确失败，未出现 SCRIPT ERROR；结果 `payload-mutation.json`、日志 `payload-mutation.log`。
- U3 在独立包副本中注入两种错误，运行前先验证实际导入路径来自副本。两次都以对应 AssertionError 失败，实际错误归因为「客户端断开」，证明测试检出 P3 的两个缺口；脚本 `check_attribution_mutations.py`，结果 `mutations/summary.json`，各副本 `pytest.log`。
- 转发函数 _relay 未改，U3 只补测试。原 IO 故障、客户端先重置、Godot 发送中客户端重置与半关闭测试保留。

## 验证与偏差

- U3 首轮测试把客户端读取限定为 EOF；因网关关闭尚有上传数据的 socket，操作系统也可能返回 RST。夹具改为接受 EOF 或 ConnectionError，仍强制断言实际写失败、Godot 归因、高亮及没有 io_error；生产转发路径未变。
- U1 首轮用 30 ms 聚合：延迟 p90 53.20 ms，但一次吞吐比值为 1.1016，未达目标。改为 100 ms 后重新完整测量，两项指标与两种窗口的一致性检查均通过；旧日志保留，没有把未达标样本作为最终结果。
- `./tools/verify.sh` 退出码 0，0 个失败套件。61 个 Godot headless 套件 / 9,157 项检查通过；670 项 Python 测试通过，333.36 秒。日志 `full.log`，逐套件汇总 `verification-summary.json`。
- 内核真实对拍：120 个随机 + 35 个定点会话、310 局、13,970 条服务端消息，matched / complete 均为 true（`kernel-parity.json`）。网关两种来源各 20 个随机 + 35 个定点会话、110 局、4,150 条服务端消息，matched / complete 均为 true（`gateway-parity.json`）；合计 110 个会话、220 局、8,300 条消息。
- 变更 Markdown 的 156 处本地链接 / 锚点有效（`check_links.py`、`links.json`）；`git diff --check` 通过。日志与探针留在上述 `.godot/` 目录，不纳入 Git。
- 按计划运行默认验证；U2 只涉及编辑器核心，UI 控件及布局未改，U1 的真实浏览器检查单独完成。不另跑 native / display / torch。
- 计划、前序执行汇报与验收单保持冻结。本次没有新增产品决策、格式变更、兼容分支或未批准的实现范围。

## 交接

请 Claude Code 以本汇报引入提交为 head，独立验收 AC1–AC4：复跑 60 次延迟、原吞吐脚本、两种窗口各 25 个会话比较、U2 整 payload 替换与 U3 两种归因变异，并复核完整默认验证与真实对拍。实现完成与测试通过不等同于独立验收通过。
