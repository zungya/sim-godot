# signal-gateway：阶段 2 R1–R2 返工汇报

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：R1–R2 修复与验证完成，待 Claude Code 复审
- 依据：用户授权「按 docs/agent/2026-10-29/006-signal-gateway-phase-2-rework-plan.md（提交 2b64aad）修复 signal-gateway 阶段 2 的 R1–R2」；[返工计划](006-signal-gateway-phase-2-rework-plan.md)交接提交 `2b64aade6cead70d1b1082272554a28e78f6b397`，承接[阶段 2 执行汇报](005-signal-gateway-phase-2-execution.md)。
- Git 基线：`2b64aade6cead70d1b1082272554a28e78f6b397`。
- 审查目标：代码、测试、文档与本汇报同提交；真实范围为上述基线至本汇报引入提交，由该提交解析 head。
- 范围：仅 R1–R2；返工单非阻塞说明 1–6 及阶段 1 遗留说明均未扩展处理。仿真内核、观测 / RL 输入、登记 / schema 与版本 9 / 9 / 8 / 5 不变。
- 下一接手者：Claude Code（按 R1–R2 复审）。

## 修复与证据

| 问题 | 结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1 | Godot 转发区分客户端写方向 EOF 与连接重置。EOF 通过 write_eof 传给上游，继续等待 Godot→客户端方向排空，收到 Godot EOF 后清理；Godot 先关闭时仍清理两端。完整关闭 / RST 导致的 ConnectionError 按连接关闭处理，不产生 CONNECTION_IO。同步 python_sim 的半关闭说明 | 假后端读到 EOF 后才发送 超过 150,000 字节的回复（含 CRLF / 无效 UTF-8），收到与记录重组字节完全一致；完整 FIN / RST 清理不报 IO；真实 run_sim.gd 上 close / end / observe 半关闭与独立直连逐字节一致，另查 close 后完全关闭的退出 / 日志 | 已修复，待复审 |
| R2 | 仅修改测试，recording / Projection 实现不变。字段改为 z、a、中文，三个值明确区分，断言声明列与值顺序；补 busy / 无法解析 JSON / 无效 UTF-8 / 协议 error 的级别，后端与场景文件错误的级别，以及 close / ended / busy 后正常断开与意外断开的分类 | 未变异网关本地 43 项通过；指定 5 种独立源码变异全部在对应展示断言失败，见下表；变异只在 .godot 的副本中运行 | 已修复，待复审 |

## 验证

- 先在未修改 server 的基线上运行新半关闭测试，复现 `b''`（应收到完整后端回复）；日志 `.godot/signal-gateway-phase-2-rework/r1-before.log`。修复后该测试与既有网关检查全部通过。
- `uv run --project pysim --locked pytest pysim/tests/test_gateway.py -x`：43 项通过，8.84 秒；日志 `gateway-local.log`。只使用公开接口与真实 socket / Journal，假后端在 EOF 之前不发送回复。
- `uv run --project pysim --locked pytest pysim/tests/test_gateway_parity.py -k 'half_close or full_close_after_close' -x -v`：4 项通过、110 项未选择，10.53 秒；日志 `lifecycle-local.log`。close / end / observe 三条真实半关闭轨迹有非空 ended / observation 回复，与直连完全一致；两个运行器均退出 0。完整 close 轨迹的上游退出 0，记录为 info，未出现 io_error。
- R2 变异使用独立 pysim 源码副本，通过 PYTHONPATH 指向副本并检查实际模块路径，再运行 test_gateway 中的字段 / 高亮 / 正常断开断言；每个变异预期 pytest 退出 1，均由明确断言检出，没有用导入或脚本错误代替语义失败。脚本 `check-mutations.py`，结果 `mutations/summary.json`，各副本旁保留 pytest.log。

| 变异 | 检出的断言 |
| --- | --- |
| 声明列按键名排序 | test_record_projection_replay_and_bounded_download_prefix 的 fields 顺序 |
| 信号值按键名排序 | 同一测试的 values 顺序 |
| busy 改为 info，不再高亮 | test_projection_line_highlight_classes[busy] |
| 无法解析的行改为 info，不再高亮 | test_projection_line_highlight_classes[invalid-json] |
| 客户端 close 后仍算意外断开 | test_projection_expected_disconnect_is_not_warning[close] |

- 最终 `./tools/verify.sh`：退出 0，资源导入与 61 个 Godot headless 套件、9,150 项检查通过；Python 640 项通过，326.81 秒。日志 `.godot/signal-gateway-phase-2-rework/full.log`；逐套件数与汇总 `verification-summary.json`。
- 默认内核对拍：120 随机 + 35 定点会话、310 回合、13,970 条服务端消息，matched / complete 均为 true；副本 `kernel-parity-summary.json`。
- 默认网关对拍：Godot 与 Python 来源各 20 随机 + 35 定点、各 110 回合 / 4,150 条主会话服务端消息，matched / complete 均为 true；副本 `gateway-parity-summary.json`。新增 4 项真实生命周期测试单列，不并入上述 110 个主网关会话。
- 本次变更 Markdown 的 95 处本地链接 / 锚点有效（`links.json`），git diff --check 与暂存差异检查通过。计划与前序交接保持冻结；未改 Godot、网页或 Projection 的展示行为，不重复 GUI / 浏览器或 torch 验证。

## 交接

请 Claude Code 以本汇报引入提交为 head，仅复审 R1–R2 与受影响对拍：复跑半关闭 / 完整关闭生命周期、Godot 来源的真实对拍、R2 的 5 种变异和默认 verify。实现与测试通过不代替独立验收，未扩大到返工单的非阻塞事项。
